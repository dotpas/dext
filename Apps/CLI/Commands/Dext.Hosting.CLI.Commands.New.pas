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
{  S79 — `dext new ai-agent|web|console <Name>`                             }
{                                                                           }
{***************************************************************************}
unit Dext.Hosting.CLI.Commands.New;

interface

uses
  System.SysUtils,
  System.IOUtils,
  Dext.Hosting.CLI.Args,
  Dext.Hosting.CLI.New,
  Dext.Utils;

type
  TNewCommand = class(TInterfacedObject, IConsoleCommand)
  private
    procedure ShowUsage;
  public
    function GetName: string;
    function GetDescription: string;
    procedure Execute(const Args: TCommandLineArgs);
  end;

implementation

{ TNewCommand }

function TNewCommand.GetName: string;
begin
  Result := 'new';
end;

function TNewCommand.GetDescription: string;
begin
  Result := 'Scaffolds a project. Usage: new ai-agent|cloud|lambda|azure-function|apphost|mongo-api|web|console <Name> [options]';
end;

procedure TNewCommand.ShowUsage;
begin
  SafeWriteLn('');
  SafeWriteLn('Dext New — Project templates');
  SafeWriteLn('============================');
  SafeWriteLn('');
  SafeWriteLn('Usage: dext new <template> <ProjectName> [options]');
  SafeWriteLn('');
  SafeWriteLn('Templates:');
  SafeWriteLn('  ai-agent   Minimal AI chat host (AddDextAI + MapAIChat + SSE stream)');
  SafeWriteLn('  cloud      Cloud host (AddDextCloud + /cloud/ping)');
  SafeWriteLn('  lambda          AWS Lambda bootstrap (provided.al2023)');
  SafeWriteLn('  azure-function  Azure Functions custom-handler scaffold');
  SafeWriteLn('  apphost         Aspire-style AppHost topology scaffold');
  SafeWriteLn('  mongo-api       Mongo document API host (AddMongo memory)');
  SafeWriteLn('  web             Web app with controllers / Swagger');
  SafeWriteLn('  console         Console host with DI');
  SafeWriteLn('');
  SafeWriteLn('Options:');
  SafeWriteLn('  --provider, -p   AI provider:model (ai-agent only; default ollama:llama3.2)');
  SafeWriteLn('  --profile        Cloud profile (cloud only; memory|minio|aws|azure; default memory)');
  SafeWriteLn('  --connection, -c Mongo connection string (mongo-api; default mongodb://localhost:27017/app)');
  SafeWriteLn('  --output, -o     Output directory (default: ./<ProjectName>)');
  SafeWriteLn('  --templates      Override Templates root folder');
  SafeWriteLn('');
  SafeWriteLn('Examples:');
  SafeWriteLn('  dext new ai-agent MyAgent');
  SafeWriteLn('  dext new cloud MyCloud --profile memory');
  SafeWriteLn('  dext new lambda MyFunc');
  SafeWriteLn('  dext new azure-function MyAzFn');
  SafeWriteLn('  dext new apphost MyTopo');
  SafeWriteLn('  dext new mongo-api MyApi');
  SafeWriteLn('  dext new web MySite');
  SafeWriteLn('');
end;

procedure TNewCommand.Execute(const Args: TCommandLineArgs);
var
  Kind, ProjectName, OutputDir, TemplatesRoot, Provider, Profile, Conn: string;
begin
  if (Args.Values.Count < 2) or Args.HasOption('help') or Args.HasOption('h') then
  begin
    ShowUsage;
    if Args.Values.Count < 2 then
      System.ExitCode := 1;
    Exit;
  end;

  Kind := Args.Values[0];
  ProjectName := Args.Values[1];
  OutputDir := Args.GetOption('output', Args.GetOption('o', ''));
  TemplatesRoot := Args.GetOption('templates', '');
  Provider := Args.GetOption('provider', Args.GetOption('p', 'ollama:llama3.2'));
  Profile := Args.GetOption('profile', 'memory');
  Conn := Args.GetOption('connection', Args.GetOption('c', 'mongodb://localhost:27017/app'));

  try
    TemplatesRoot := TDextNewProjectGenerator.FindTemplatesRoot(TemplatesRoot);
    if SameText(Kind, 'ai-agent') or SameText(Kind, 'aiagent') then
      TDextNewProjectGenerator.GenerateAiAgent(ProjectName, OutputDir, TemplatesRoot, Provider)
    else if SameText(Kind, 'cloud') then
      TDextNewProjectGenerator.GenerateCloud(ProjectName, OutputDir, TemplatesRoot, Profile)
    else if SameText(Kind, 'lambda') then
      TDextNewProjectGenerator.GenerateLambda(ProjectName, OutputDir, TemplatesRoot)
    else if SameText(Kind, 'azure-function') or SameText(Kind, 'azurefunction')
      or SameText(Kind, 'az-function') then
      TDextNewProjectGenerator.GenerateAzureFunction(ProjectName, OutputDir, TemplatesRoot)
    else if SameText(Kind, 'apphost') or SameText(Kind, 'aspire') then
      TDextNewProjectGenerator.GenerateAppHost(ProjectName, OutputDir, TemplatesRoot)
    else if SameText(Kind, 'mongo-api') or SameText(Kind, 'mongoapi') then
      TDextNewProjectGenerator.GenerateMongoApi(ProjectName, OutputDir, TemplatesRoot, Conn)
    else
      TDextNewProjectGenerator.Generate(Kind, ProjectName, OutputDir, TemplatesRoot);

    if OutputDir = '' then
      OutputDir := TPath.Combine(GetCurrentDir, ProjectName)
    else
    begin
      OutputDir := ExpandFileName(OutputDir);
      if not SameText(TPath.GetFileName(ExcludeTrailingPathDelimiter(OutputDir)), ProjectName) then
        OutputDir := TPath.Combine(OutputDir, ProjectName);
    end;

    SafeWriteLn(Format('Created %s project at %s', [Kind, OutputDir]));
    if SameText(Kind, 'ai-agent') or SameText(Kind, 'aiagent') then
    begin
      SafeWriteLn('  POST /ai/chat         JSON {"message":"..."}');
      SafeWriteLn('  POST /ai/chat/stream  SSE token + done events');
      SafeWriteLn('  Provider: ' + Provider);
    end
    else if SameText(Kind, 'cloud') then
    begin
      SafeWriteLn('  GET  /cloud/ping');
      SafeWriteLn('  Profile: ' + Profile);
    end
    else if SameText(Kind, 'lambda') then
    begin
      SafeWriteLn('  Build Linux64 bootstrap, then: dext publish lambda -b <bootstrap> --dry-run');
    end
    else if SameText(Kind, 'azure-function') or SameText(Kind, 'azurefunction')
      or SameText(Kind, 'az-function') then
    begin
      SafeWriteLn('  Custom handler scaffold; pair with host.json (FUNCTIONS_CUSTOMHANDLER_PORT)');
    end
    else if SameText(Kind, 'apphost') or SameText(Kind, 'aspire') then
    begin
      SafeWriteLn('  AppHost topology: AddRedis / AddProject / WithReference (scaffold Run)');
    end
    else if SameText(Kind, 'mongo-api') or SameText(Kind, 'mongoapi') then
    begin
      SafeWriteLn('  GET  /mongo/ping');
      SafeWriteLn('  Connection: ' + Conn);
    end;
  except
    on E: Exception do
    begin
      SafeWriteLn('Error: ' + E.Message);
      System.ExitCode := 1;
    end;
  end;
end;

end.
