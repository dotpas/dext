{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
unit Dext.CLI.LambdaMongo.Tests;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  System.Zip,
  Dext.Assertions,
  Dext.Testing,
  Dext.Testing.Attributes,
  Dext.Hosting.CLI.Publish,
  Dext.Hosting.CLI.New;

type
  [TestFixture('Dext CLI Lambda / Mongo templates')]
  TDextCLILambdaMongoTests = class
  private
    function FindRepoRoot: string;
  public
    [Test]
    procedure LambdaTemplate_OnDiskHasBootstrap;
    [Test]
    procedure MongoApiTemplate_OnDiskHasAddMongo;
    [Test]
    procedure PackageBootstrap_CreatesZipWithBootstrapEntry;
    [Test]
    procedure Publish_DeployWithoutDryRun_Raises;
    [Test]
    procedure GenerateLambda_WritesBootstrapFiles;
    [Test]
    procedure GenerateMongoApi_WritesStartup;
  end;

implementation

function TDextCLILambdaMongoTests.FindRepoRoot: string;
var
  Dir: string;
begin
  Dir := GetCurrentDir;
  Result := '';
  while (Dir <> '') and DirectoryExists(Dir) do
  begin
    if TDirectory.Exists(TPath.Combine(Dir, 'Templates\Projects')) then
      Exit(Dir);
    if SameText(TPath.GetPathRoot(Dir), Dir) then
      Break;
    Dir := TPath.GetDirectoryName(ExcludeTrailingPathDelimiter(Dir));
  end;
  Dir := ExpandFileName(TPath.Combine(ExtractFilePath(ParamStr(0)), '..\..'));
  if TDirectory.Exists(TPath.Combine(Dir, 'Templates\Projects')) then
    Result := Dir;
end;

procedure TDextCLILambdaMongoTests.LambdaTemplate_OnDiskHasBootstrap;
var
  Root, Path, Text: string;
begin
  Root := FindRepoRoot;
  Dext.Assertions.Should(Root <> '').BeTrue;
  Path := TPath.Combine(Root, 'Templates\Projects\lambda\bootstrap.dpr.template');
  Text := TFile.ReadAllText(Path, TEncoding.UTF8);
  Dext.Assertions.Should(Text.Contains('TLambdaRuntime.Run')).BeTrue;
  Dext.Assertions.Should(Text.Contains('@ProjectName')).BeTrue;
end;

procedure TDextCLILambdaMongoTests.MongoApiTemplate_OnDiskHasAddMongo;
var
  Root, Path, Text: string;
begin
  Root := FindRepoRoot;
  Dext.Assertions.Should(Root <> '').BeTrue;
  Path := TPath.Combine(Root, 'Templates\Projects\mongo-api\Startup.pas.template');
  Text := TFile.ReadAllText(Path, TEncoding.UTF8);
  Dext.Assertions.Should(Text.Contains('AddMongo')).BeTrue;
  Dext.Assertions.Should(Text.Contains('@MongoConnectionString')).BeTrue;
  Dext.Assertions.Should(Text.Contains('/mongo/ping')).BeTrue;
end;

procedure TDextCLILambdaMongoTests.PackageBootstrap_CreatesZipWithBootstrapEntry;
var
  TempDir, Bootstrap, ZipPath: string;
  Zip: TZipFile;
  I: Integer;
  Found: Boolean;
begin
  TempDir := TPath.Combine(TPath.GetTempPath, 'dext-lambda-' + TGUID.NewGuid.ToString.Trim(['{', '}']));
  TDirectory.CreateDirectory(TempDir);
  try
    Bootstrap := TPath.Combine(TempDir, 'fake-bootstrap.bin');
    TFile.WriteAllText(Bootstrap, 'ELF-fake', TEncoding.UTF8);
    ZipPath := TPath.Combine(TempDir, 'fn.zip');
    ZipPath := TDextLambdaPublisher.PackageBootstrap(Bootstrap, ZipPath);
    Dext.Assertions.Should(TFile.Exists(ZipPath)).BeTrue;

    Found := False;
    Zip := TZipFile.Create;
    try
      Zip.Open(ZipPath, zmRead);
      for I := 0 to Zip.FileCount - 1 do
        if SameText(ExtractFileName(Zip.FileNames[I]), 'bootstrap') then
          Found := True;
    finally
      Zip.Free;
    end;
    Dext.Assertions.Should(Found).BeTrue;
  finally
    TDirectory.Delete(TempDir, True);
  end;
end;

procedure TDextCLILambdaMongoTests.Publish_DeployWithoutDryRun_Raises;
var
  TempDir, Bootstrap: string;
  Raised: Boolean;
begin
  TempDir := TPath.Combine(TPath.GetTempPath, 'dext-lambda-pub-' + TGUID.NewGuid.ToString.Trim(['{', '}']));
  TDirectory.CreateDirectory(TempDir);
  try
    Bootstrap := TPath.Combine(TempDir, 'bootstrap');
    TFile.WriteAllText(Bootstrap, 'x', TEncoding.UTF8);
    Raised := False;
    try
      TDextLambdaPublisher.Publish(Bootstrap, TPath.Combine(TempDir, 'o2.zip'), 'f', False);
    except
      on E: Exception do
        Raised := E.Message.Contains('operator-gated');
    end;
    Dext.Assertions.Should(Raised).BeTrue;
  finally
    TDirectory.Delete(TempDir, True);
  end;
end;

procedure TDextCLILambdaMongoTests.GenerateLambda_WritesBootstrapFiles;
var
  Root, OutDir: string;
begin
  Root := FindRepoRoot;
  Dext.Assertions.Should(Root <> '').BeTrue;
  OutDir := TPath.Combine(TPath.GetTempPath, 'dext-new-lambda-' + TGUID.NewGuid.ToString.Trim(['{', '}']));
  try
    TDextNewProjectGenerator.GenerateLambda('HelloFn', OutDir,
      TPath.Combine(Root, 'Templates'));
    Dext.Assertions.Should(TFile.Exists(TPath.Combine(OutDir, 'HelloFn\bootstrap.dpr'))).BeTrue;
    Dext.Assertions.Should(TFile.Exists(TPath.Combine(OutDir, 'HelloFn\bootstrap.dproj'))).BeTrue;
  finally
    if TDirectory.Exists(OutDir) then
      TDirectory.Delete(OutDir, True);
  end;
end;

procedure TDextCLILambdaMongoTests.GenerateMongoApi_WritesStartup;
var
  Root, OutDir, Startup: string;
begin
  Root := FindRepoRoot;
  Dext.Assertions.Should(Root <> '').BeTrue;
  OutDir := TPath.Combine(TPath.GetTempPath, 'dext-new-mongo-' + TGUID.NewGuid.ToString.Trim(['{', '}']));
  try
    TDextNewProjectGenerator.GenerateMongoApi('ShopApi', OutDir,
      TPath.Combine(Root, 'Templates'), 'mongodb://localhost:27017/shop');
    Startup := TFile.ReadAllText(TPath.Combine(OutDir, 'ShopApi\Startup.pas'), TEncoding.UTF8);
    Dext.Assertions.Should(Startup.Contains('AddMongo')).BeTrue;
    Dext.Assertions.Should(Startup.Contains('mongodb://localhost:27017/shop')).BeTrue;
  finally
    if TDirectory.Exists(OutDir) then
      TDirectory.Delete(OutDir, True);
  end;
end;

end.
