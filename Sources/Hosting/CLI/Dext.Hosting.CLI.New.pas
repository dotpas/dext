{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-12-12                                                      }
{                                                                           }
{  S79 — Project scaffolder for `dext new` (ai-agent / web / console).      }
{                                                                           }
{***************************************************************************}
unit Dext.Hosting.CLI.New;

interface

uses
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  System.Generics.Collections;

type
  /// <summary>Expands <c>@Name</c> placeholders used by Templates/Projects.</summary>
  TDextAtTemplate = class
  public
    class function Expand(const AText: string;
      const AVars: TDictionary<string, string>): string; static;
  end;

  /// <summary>Creates a project from Templates/Projects/{kind}.</summary>
  TDextNewProjectGenerator = class
  public
    class function FindTemplatesRoot(const AHintPath: string = ''): string; static;
    class function ExpandGuid: string; static;
    class procedure Generate(const AKind, AProjectName, AOutputDir,
      ATemplatesRoot: string; const AExtraVars: TDictionary<string, string> = nil); static;
    class procedure GenerateAiAgent(const AProjectName, AOutputDir,
      ATemplatesRoot: string; const AProviderString: string = 'ollama:llama3.2'); static;
    class procedure GenerateCloud(const AProjectName, AOutputDir,
      ATemplatesRoot: string; const AProfile: string = 'memory'); static;
    class procedure GenerateLambda(const AProjectName, AOutputDir,
      ATemplatesRoot: string); static;
    class procedure GenerateMongoApi(const AProjectName, AOutputDir,
      ATemplatesRoot: string; const AConnectionString: string = 'mongodb://localhost:27017/app'); static;
    class procedure GenerateAzureFunction(const AProjectName, AOutputDir,
      ATemplatesRoot: string); static;
    class procedure GenerateAppHost(const AProjectName, AOutputDir,
      ATemplatesRoot: string); static;
  end;

implementation

{ TDextAtTemplate }

class function TDextAtTemplate.Expand(const AText: string;
  const AVars: TDictionary<string, string>): string;
var
  Pair: TPair<string, string>;
begin
  Result := AText;
  if AVars = nil then
    Exit;
  for Pair in AVars do
    Result := Result.Replace('@' + Pair.Key, Pair.Value, [rfReplaceAll]);
end;

{ TDextNewProjectGenerator }

class function TDextNewProjectGenerator.ExpandGuid: string;
begin
  Result := '{' + TGUID.NewGuid.ToString.Trim(['{', '}']).ToUpper + '}';
end;

class function TDextNewProjectGenerator.FindTemplatesRoot(const AHintPath: string): string;
var
  Candidate: string;
  Dir: string;
  Env: string;

  function HasProjects(const ARoot: string): Boolean;
  begin
    Result := TDirectory.Exists(TPath.Combine(ARoot, 'Projects'));
  end;

begin
  if AHintPath <> '' then
  begin
    Candidate := ExpandFileName(AHintPath);
    if HasProjects(Candidate) then
      Exit(Candidate);
    Candidate := TPath.Combine(Candidate, 'Templates');
    if HasProjects(Candidate) then
      Exit(Candidate);
  end;

  Env := GetEnvironmentVariable('DEXT');
  if Env <> '' then
  begin
    Candidate := TPath.Combine(Env, 'Templates');
    if HasProjects(Candidate) then
      Exit(Candidate);
  end;

  Dir := ExtractFilePath(ParamStr(0));
  while (Dir <> '') and (DirectoryExists(Dir)) do
  begin
    Candidate := TPath.Combine(Dir, 'Templates');
    if HasProjects(Candidate) then
      Exit(Candidate);
    if SameText(TPath.GetPathRoot(Dir), Dir) then
      Break;
    Dir := TPath.GetDirectoryName(ExcludeTrailingPathDelimiter(Dir));
  end;

  Dir := GetCurrentDir;
  while (Dir <> '') and DirectoryExists(Dir) do
  begin
    Candidate := TPath.Combine(Dir, 'Templates');
    if HasProjects(Candidate) then
      Exit(Candidate);
    if SameText(TPath.GetPathRoot(Dir), Dir) then
      Break;
    Dir := TPath.GetDirectoryName(ExcludeTrailingPathDelimiter(Dir));
  end;

  raise Exception.Create(
    'Templates folder not found. Set DEXT to the Dext root or run from the repo.');
end;

class procedure TDextNewProjectGenerator.Generate(const AKind, AProjectName,
  AOutputDir, ATemplatesRoot: string; const AExtraVars: TDictionary<string, string>);
var
  KindRoot, TargetRoot, Rel, Dest, Content: string;
  Files: TArray<string>;
  FilePath: string;
  Vars: TDictionary<string, string>;
  OwnVars: Boolean;
  DestName: string;
begin
  if Trim(AProjectName) = '' then
    raise EArgumentException.Create('Project name is required');
  if Trim(AKind) = '' then
    raise EArgumentException.Create('Template kind is required');

  KindRoot := TPath.Combine(ATemplatesRoot, 'Projects');
  KindRoot := TPath.Combine(KindRoot, AKind.ToLower);
  if not TDirectory.Exists(KindRoot) then
    raise Exception.CreateFmt('Unknown project template "%s" (looked in %s)',
      [AKind, KindRoot]);

  TargetRoot := AOutputDir;
  if TargetRoot = '' then
    TargetRoot := TPath.Combine(GetCurrentDir, AProjectName)
  else
  begin
    TargetRoot := ExpandFileName(TargetRoot);
    if not SameText(TPath.GetFileName(ExcludeTrailingPathDelimiter(TargetRoot)), AProjectName) then
      TargetRoot := TPath.Combine(TargetRoot, AProjectName);
  end;
  TargetRoot := ExpandFileName(TargetRoot);

  if TDirectory.Exists(TargetRoot) and (Length(TDirectory.GetFiles(TargetRoot, '*',
    TSearchOption.soAllDirectories)) > 0) then
    raise Exception.CreateFmt('Output directory is not empty: %s', [TargetRoot]);

  TDirectory.CreateDirectory(TargetRoot);

  OwnVars := AExtraVars = nil;
  if OwnVars then
    Vars := TDictionary<string, string>.Create
  else
    Vars := AExtraVars;
  try
    Vars.AddOrSetValue('ProjectName', AProjectName);
    Vars.AddOrSetValue('ProjectGUID', ExpandGuid);
    if not Vars.ContainsKey('ProviderString') then
      Vars.AddOrSetValue('ProviderString', 'ollama:llama3.2');

    Files := TDirectory.GetFiles(KindRoot, '*', TSearchOption.soAllDirectories);
    for FilePath in Files do
    begin
      Rel := FilePath.Substring(Length(IncludeTrailingPathDelimiter(KindRoot)));
      DestName := Rel;
      if DestName.EndsWith('.template', True) then
        DestName := DestName.Substring(0, Length(DestName) - Length('.template'));
      DestName := TDextAtTemplate.Expand(DestName, Vars);
      // Templates ship as Project.dpr / Project.dproj — rename to the app name.
      if SameText(TPath.GetFileNameWithoutExtension(DestName), 'Project') then
        DestName := TPath.Combine(TPath.GetDirectoryName(DestName),
          AProjectName + TPath.GetExtension(DestName));
      Dest := TPath.Combine(TargetRoot, DestName);
      TDirectory.CreateDirectory(TPath.GetDirectoryName(Dest));
      Content := TFile.ReadAllText(FilePath, TEncoding.UTF8);
      Content := TDextAtTemplate.Expand(Content, Vars);
      TFile.WriteAllText(Dest, Content, TEncoding.UTF8);
    end;
  finally
    if OwnVars then
      Vars.Free;
  end;
end;

class procedure TDextNewProjectGenerator.GenerateAiAgent(const AProjectName,
  AOutputDir, ATemplatesRoot, AProviderString: string);
var
  Vars: TDictionary<string, string>;
  Provider: string;
begin
  Provider := AProviderString;
  if Provider = '' then
    Provider := 'ollama:llama3.2';
  Vars := TDictionary<string, string>.Create;
  try
    Vars.Add('ProviderString', Provider);
    Generate('ai-agent', AProjectName, AOutputDir, ATemplatesRoot, Vars);
  finally
    Vars.Free;
  end;
end;

class procedure TDextNewProjectGenerator.GenerateCloud(const AProjectName,
  AOutputDir, ATemplatesRoot, AProfile: string);
var
  Vars: TDictionary<string, string>;
  Profile: string;
begin
  Profile := AProfile;
  if Profile = '' then
    Profile := 'memory';
  Vars := TDictionary<string, string>.Create;
  try
    Vars.Add('CloudProfile', Profile);
    Generate('cloud', AProjectName, AOutputDir, ATemplatesRoot, Vars);
  finally
    Vars.Free;
  end;
end;

class procedure TDextNewProjectGenerator.GenerateLambda(const AProjectName,
  AOutputDir, ATemplatesRoot: string);
begin
  Generate('lambda', AProjectName, AOutputDir, ATemplatesRoot);
end;

class procedure TDextNewProjectGenerator.GenerateMongoApi(const AProjectName,
  AOutputDir, ATemplatesRoot, AConnectionString: string);
var
  Vars: TDictionary<string, string>;
  Conn: string;
begin
  Conn := AConnectionString;
  if Conn = '' then
    Conn := 'mongodb://localhost:27017/app';
  Vars := TDictionary<string, string>.Create;
  try
    Vars.Add('MongoConnectionString', Conn);
    Generate('mongo-api', AProjectName, AOutputDir, ATemplatesRoot, Vars);
  finally
    Vars.Free;
  end;
end;

class procedure TDextNewProjectGenerator.GenerateAzureFunction(const AProjectName,
  AOutputDir, ATemplatesRoot: string);
begin
  Generate('azure-function', AProjectName, AOutputDir, ATemplatesRoot);
end;

class procedure TDextNewProjectGenerator.GenerateAppHost(const AProjectName,
  AOutputDir, ATemplatesRoot: string);
begin
  Generate('apphost', AProjectName, AOutputDir, ATemplatesRoot);
end;

end.
