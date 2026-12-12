{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{           Licensed under the Apache License, Version 2.0 (the "License"); }
{           you may not use this file except in compliance with the License.}
{           You may obtain a copy of the License at                         }
{                                                                           }
{               http://www.apache.org/licenses/LICENSE-2.0                  }
{                                                                           }
{           Unless required by applicable law or agreed to in writing,      }
{           software distributed under the License is distributed on an     }
{           "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND,    }
{           either express or implied. See the License for the specific     }
{           language governing permissions and limitations under the        }
{           License.                                                        }
{                                                                           }
{***************************************************************************}
unit Dext.Hosting.CLI.Commands.Generate;

interface

uses
  System.SysUtils,
  System.IOUtils,
  Dext.Hosting.CLI.Args,
  Dext.OpenAPI.ClientGen,
  Dext.Utils;

type
  /// <summary>
  ///   <c>dext generate client</c> — OpenAPI JSON → Delphi REST client (MVP).
  /// </summary>
  TGenerateCommand = class(TInterfacedObject, IConsoleCommand)
  private
    procedure ShowUsage;
    procedure ExecuteClient(const Args: TCommandLineArgs);
  public
    function GetName: string;
    function GetDescription: string;
    procedure Execute(const Args: TCommandLineArgs);
  end;

implementation

{ TGenerateCommand }

function TGenerateCommand.GetName: string;
begin
  Result := 'generate';
end;

function TGenerateCommand.GetDescription: string;
begin
  Result := 'Code generators. Usage: generate client --input <openapi.json> --output <Client.pas>';
end;

procedure TGenerateCommand.ShowUsage;
begin
  SafeWriteLn('');
  SafeWriteLn('Dext generate');
  SafeWriteLn('============');
  SafeWriteLn('');
  SafeWriteLn('Usage:');
  SafeWriteLn('  dext generate client --input <openapi.json> --output <Client.pas> [options]');
  SafeWriteLn('');
  SafeWriteLn('Subcommands:');
  SafeWriteLn('  client     OpenAPI 3.x JSON → Delphi REST client (Dext.Net.RestClient)');
  SafeWriteLn('');
  SafeWriteLn('Options (client):');
  SafeWriteLn('  --input, -i     OpenAPI JSON file (required)');
  SafeWriteLn('  --output, -o    Output .pas path (default: GeneratedApiClient.pas)');
  SafeWriteLn('  --unit, -u      Unit name (default: from output file)');
  SafeWriteLn('  --class, -c     Client record name (default: T + unit name)');
  SafeWriteLn('  --base-url      Override servers[0].url as default BaseUrl');
  SafeWriteLn('');
  SafeWriteLn('Example:');
  SafeWriteLn('  dext generate client -i petstore.json -o PetstoreClient.pas -u PetstoreClient');
  SafeWriteLn('');
end;

procedure TGenerateCommand.ExecuteClient(const Args: TCommandLineArgs);
var
  InputPath, OutputPath, UnitName, ClassName, BaseUrl: string;
  Options: TOpenAPIClientGenOptions;
begin
  InputPath := Args.GetOption('input');
  if InputPath = '' then
    InputPath := Args.GetOption('i');
  OutputPath := Args.GetOption('output');
  if OutputPath = '' then
    OutputPath := Args.GetOption('o');
  if OutputPath = '' then
    OutputPath := 'GeneratedApiClient.pas';

  UnitName := Args.GetOption('unit');
  if UnitName = '' then
    UnitName := Args.GetOption('u');
  if UnitName = '' then
    UnitName := TPath.GetFileNameWithoutExtension(OutputPath);

  ClassName := Args.GetOption('class');
  if ClassName = '' then
    ClassName := Args.GetOption('c');
  if ClassName = '' then
    ClassName := 'T' + UnitName;

  BaseUrl := Args.GetOption('base-url');

  if InputPath = '' then
  begin
    SafeWriteLn('Error: --input is required.');
    ShowUsage;
    System.ExitCode := 1;
    Exit;
  end;

  if not TFile.Exists(InputPath) then
  begin
    SafeWriteLn('Error: OpenAPI file not found: ' + InputPath);
    System.ExitCode := 1;
    Exit;
  end;

  Options := TOpenAPIClientGenerator.DefaultOptions;
  Options.UnitName := UnitName;
  Options.ClientClassName := ClassName;
  Options.DefaultBaseUrl := BaseUrl;

  SafeWriteLn('Generating client from ' + InputPath + ' ...');
  TOpenAPIClientGenerator.GenerateToFile(InputPath, OutputPath, Options);
  SafeWriteLn('Wrote ' + OutputPath);
end;

procedure TGenerateCommand.Execute(const Args: TCommandLineArgs);
var
  Sub: string;
begin
  if Args.HasOption('help') or Args.HasOption('h') then
  begin
    ShowUsage;
    Exit;
  end;

  if Args.Values.Count = 0 then
  begin
    ShowUsage;
    System.ExitCode := 1;
    Exit;
  end;

  Sub := Args.Values[0].ToLower;
  if Sub = 'client' then
    ExecuteClient(Args)
  else
  begin
    SafeWriteLn('Unknown generate subcommand: ' + Args.Values[0]);
    ShowUsage;
    System.ExitCode := 1;
  end;
end;

end.
