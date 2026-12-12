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
{  S80 — `dext publish lambda`                                              }
{                                                                           }
{***************************************************************************}
unit Dext.Hosting.CLI.Commands.Publish;

interface

uses
  System.SysUtils,
  System.IOUtils,
  Dext.Hosting.CLI.Args,
  Dext.Hosting.CLI.Publish,
  Dext.Utils;

type
  TPublishCommand = class(TInterfacedObject, IConsoleCommand)
  private
    procedure ShowUsage;
    procedure PublishLambda(const Args: TCommandLineArgs);
  public
    function GetName: string;
    function GetDescription: string;
    procedure Execute(const Args: TCommandLineArgs);
  end;

implementation

{ TPublishCommand }

function TPublishCommand.GetName: string;
begin
  Result := 'publish';
end;

function TPublishCommand.GetDescription: string;
begin
  Result := 'Publishes a packaged artifact. Usage: publish lambda --bootstrap <path> [--dry-run]';
end;

procedure TPublishCommand.ShowUsage;
begin
  SafeWriteLn('');
  SafeWriteLn('Dext Publish');
  SafeWriteLn('============');
  SafeWriteLn('');
  SafeWriteLn('Usage: dext publish <target> [options]');
  SafeWriteLn('');
  SafeWriteLn('Targets:');
  SafeWriteLn('  lambda   Package Linux bootstrap zip (AWS provided.al2023)');
  SafeWriteLn('');
  SafeWriteLn('Options (lambda):');
  SafeWriteLn('  --bootstrap, -b   Path to bootstrap binary (required)');
  SafeWriteLn('  --zip, -z         Output zip path');
  SafeWriteLn('  --function, -f    Function name (default dext-hello)');
  SafeWriteLn('  --dry-run         Package only; do not call AWS (default)');
  SafeWriteLn('  --deploy          Attempt live deploy (requires AWS + role; raises until gated)');
  SafeWriteLn('');
  SafeWriteLn('Examples:');
  SafeWriteLn('  dext publish lambda -b .\bootstrap --dry-run');
  SafeWriteLn('  dext publish lambda -b .\bootstrap -f my-func --dry-run');
  SafeWriteLn('');
end;

procedure TPublishCommand.PublishLambda(const Args: TCommandLineArgs);
var
  Bootstrap, Zip, FuncName: string;
  DryRun: Boolean;
  Result: TDextLambdaPublishResult;
begin
  Bootstrap := Args.GetOption('bootstrap', Args.GetOption('b', ''));
  Zip := Args.GetOption('zip', Args.GetOption('z', ''));
  FuncName := Args.GetOption('function', Args.GetOption('f', 'dext-hello'));
  DryRun := (not Args.HasOption('deploy')) or Args.HasOption('dry-run');
  if Args.HasOption('deploy') and not Args.HasOption('dry-run') then
    DryRun := False;

  if Bootstrap = '' then
  begin
    SafeWriteLn('Error: --bootstrap is required');
    ShowUsage;
    System.ExitCode := 1;
    Exit;
  end;

  try
    Result := TDextLambdaPublisher.Publish(Bootstrap, Zip, FuncName, DryRun);
    SafeWriteLn('Packaged: ' + Result.ZipPath);
    SafeWriteLn('Function: ' + Result.FunctionName);
    if Result.DryRun then
      SafeWriteLn('Dry-run: zip only (Scripts/lambda/deploy-function.ps1 for live AWS)');
  except
    on E: Exception do
    begin
      SafeWriteLn('Error: ' + E.Message);
      System.ExitCode := 1;
    end;
  end;
end;

procedure TPublishCommand.Execute(const Args: TCommandLineArgs);
var
  Target: string;
begin
  if (Args.Values.Count < 1) or Args.HasOption('help') or Args.HasOption('h') then
  begin
    ShowUsage;
    if Args.Values.Count < 1 then
      System.ExitCode := 1;
    Exit;
  end;

  Target := Args.Values[0];
  if SameText(Target, 'lambda') then
    PublishLambda(Args)
  else
  begin
    SafeWriteLn('Unknown publish target: ' + Target);
    ShowUsage;
    System.ExitCode := 1;
  end;
end;

end.
