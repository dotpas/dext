{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
unit DextAzureAspireTests;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.IOUtils,
  Dext.Assertions,
  Dext.Testing,
  Dext.Testing.Attributes,
  Dext.AzureFunctions,
  Dext.Aspire,
  Dext.Aspire.Runtime,
  Dext.Hosting.CLI.New;

type
  [TestFixture('Azure Functions + Aspire scaffolds')]
  TDextAzureAspireTests = class
  private
    function FindRepoRoot: string;
  public
    [Test]
    procedure AzureHost_InvokeHttpTrigger_ReturnsOkEnvelope;
    [Test]
    procedure Aspire_WithReference_InjectsConnectionStrings;
    [Test]
    procedure Aspire_DockerDryRun_RecordsCommand;
    [Test]
    procedure Templates_OnDisk_HaveMarkers;
    [Test]
    procedure GenerateAzureFunction_WritesHandler;
    [Test]
    procedure GenerateAppHost_WritesBuilder;
    [Test]
    [Ignore('Requires local Docker daemon (live spawn)')]
    procedure LiveDocker_Spawn_Pending;
  end;

implementation

function TDextAzureAspireTests.FindRepoRoot: string;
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

procedure TDextAzureAspireTests.AzureHost_InvokeHttpTrigger_ReturnsOkEnvelope;
var
  Host: TInMemoryAzureFunctionsHost;
  Body: string;
  Inv: TAzureFunctionInvocation;
begin
  Host := TInMemoryAzureFunctionsHost.Create(
    function(const AInv: TAzureFunctionInvocation): string
    begin
      Result := TInMemoryAzureFunctionsHost.HttpOkJson('"{\"ok\":true}"');
    end);
  try
    Inv := TAzureHttpTriggerAdapter.FromHttp('HttpTrigger', 'GET', '/api/health', '');
    Body := Host.Invoke(Inv.FunctionName, Inv.Payload, Inv.HttpMethod, Inv.HttpPath);
    Dext.Assertions.Should(Body.Contains('"statusCode":200')).BeTrue;
    Dext.Assertions.Should(Host.Invocations.Count).Be(1);
    Dext.Assertions.Should(Host.Responses.Count).Be(1);
  finally
    Host.Free;
  end;
end;

procedure TDextAzureAspireTests.Aspire_WithReference_InjectsConnectionStrings;
var
  Builder: TDistributedApplicationBuilder;
  Redis: IAppHostResource;
  Api: IAppHostProjectResource;
  App: IDistributedApplication;
  Conn: string;
begin
  Builder := TDistributedApplicationBuilder.Create;
  try
    Redis := Builder.AddRedis('cache');
    Api := Builder.AddProject('api', 'Api.exe').WithReference(Redis);
    App := Builder.Build;
    Dext.Assertions.Should(App.Run).Be(2);
    Dext.Assertions.Should(Api.Environment.TryGetValue('ConnectionStrings__cache', Conn)).BeTrue;
    Dext.Assertions.Should(Conn.Contains('6379')).BeTrue;
    Dext.Assertions.Should(Api.Environment.ContainsKey('services__cache__redis__0')).BeTrue;
  finally
    Builder.Free;
  end;
end;

procedure TDextAzureAspireTests.Aspire_DockerDryRun_RecordsCommand;
var
  Rt: TAspireProcessRuntime;
  Spec: TAspireDockerSpec;
  Html: string;
  B: TDistributedApplicationBuilder;
  App: IDistributedApplication;
begin
  Rt := TAspireProcessRuntime.Create;
  B := TDistributedApplicationBuilder.Create;
  try
    B.AddRedis('cache');
    App := B.Build;
    Spec := TAspireDockerSpec.Create('redis:7', 'cache')
      .WithPort('6379:6379')
      .WithEnv('REDIS_PASSWORD', 'secret');
    Dext.Assertions.Should(Rt.TryStartDocker(Spec, False)).BeTrue;
    Dext.Assertions.Should(Rt.Spawned.Count).Be(1);
    Dext.Assertions.Should(Rt.Spawned[0].CommandLine).Contain('docker run');
    Dext.Assertions.Should(Rt.Spawned[0].CommandLine).Contain('redis:7');
    Dext.Assertions.Should(Rt.Spawned[0].CommandLine).Contain('-p 6379:6379');
    Dext.Assertions.Should(Rt.StopByName('cache')).BeTrue;
    Html := Rt.DashboardHtml(App);
    Dext.Assertions.Should(Html).Contain('kind=docker');
  finally
    B.Free;
    Rt.Free;
  end;
end;

procedure TDextAzureAspireTests.LiveDocker_Spawn_Pending;
var
  Rt: TAspireProcessRuntime;
begin
  Rt := TAspireProcessRuntime.Create;
  try
    Rt.TryStartDocker(TAspireDockerSpec.Create('redis:7', 'live'), True);
  finally
    Rt.Free;
  end;
end;

procedure TDextAzureAspireTests.Templates_OnDisk_HaveMarkers;
var
  Root, Text: string;
begin
  Root := FindRepoRoot;
  Dext.Assertions.Should(Root <> '').BeTrue;
  Text := TFile.ReadAllText(TPath.Combine(Root,
    'Templates\Projects\azure-function\handler.dpr.template'), TEncoding.UTF8);
  Dext.Assertions.Should(Text.Contains('TInMemoryAzureFunctionsHost')).BeTrue;
  Dext.Assertions.Should(Text.Contains('@ProjectName')).BeTrue;
  Text := TFile.ReadAllText(TPath.Combine(Root,
    'Templates\Projects\apphost\AppHost.dpr.template'), TEncoding.UTF8);
  Dext.Assertions.Should(Text.Contains('TDistributedApplicationBuilder')).BeTrue;
  Dext.Assertions.Should(Text.Contains('AddRedis')).BeTrue;
end;

procedure TDextAzureAspireTests.GenerateAzureFunction_WritesHandler;
var
  Root, OutDir, Path, Text: string;
begin
  Root := FindRepoRoot;
  Dext.Assertions.Should(Root <> '').BeTrue;
  OutDir := TPath.Combine(TPath.GetTempPath, 'dext-azf-' + TGUID.NewGuid.ToString.Trim(['{', '}']));
  try
    TDextNewProjectGenerator.GenerateAzureFunction('AzDemo', OutDir,
      TPath.Combine(Root, 'Templates'));
    Path := TPath.Combine(OutDir, 'AzDemo\handler.dpr');
    if not TFile.Exists(Path) then
      Path := TPath.Combine(OutDir, 'handler.dpr');
    Dext.Assertions.Should(TFile.Exists(Path)).BeTrue;
    Text := TFile.ReadAllText(Path, TEncoding.UTF8);
    Dext.Assertions.Should(Text.Contains('AzDemo')).BeTrue;
    Dext.Assertions.Should(Text.Contains('Dext.AzureFunctions')).BeTrue;
  finally
    if TDirectory.Exists(OutDir) then
      TDirectory.Delete(OutDir, True);
  end;
end;

procedure TDextAzureAspireTests.GenerateAppHost_WritesBuilder;
var
  Root, OutDir, Path, Text: string;
begin
  Root := FindRepoRoot;
  Dext.Assertions.Should(Root <> '').BeTrue;
  OutDir := TPath.Combine(TPath.GetTempPath, 'dext-ah-' + TGUID.NewGuid.ToString.Trim(['{', '}']));
  try
    TDextNewProjectGenerator.GenerateAppHost('Topo', OutDir,
      TPath.Combine(Root, 'Templates'));
    Path := TPath.Combine(OutDir, 'Topo\AppHost.dpr');
    if not TFile.Exists(Path) then
      Path := TPath.Combine(OutDir, 'AppHost.dpr');
    Dext.Assertions.Should(TFile.Exists(Path)).BeTrue;
    Text := TFile.ReadAllText(Path, TEncoding.UTF8);
    Dext.Assertions.Should(Text.Contains('Topo')).BeTrue;
    Dext.Assertions.Should(Text.Contains('TDistributedApplicationBuilder')).BeTrue;
  finally
    if TDirectory.Exists(OutDir) then
      TDirectory.Delete(OutDir, True);
  end;
end;

end.
