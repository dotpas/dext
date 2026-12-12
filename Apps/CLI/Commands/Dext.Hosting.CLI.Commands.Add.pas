{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
unit Dext.Hosting.CLI.Commands.Add;

interface

uses
  System.SysUtils,
  System.IOUtils,
  System.Classes,
  Dext.Hosting.CLI.Args,
  Dext.Utils;

type
  /// <summary><c>dext add mcp-tools</c> — scaffolds MCP tool stubs into a project.</summary>
  TAddCommand = class(TInterfacedObject, IConsoleCommand)
  private
    procedure ShowUsage;
    procedure AddMcpTools(const AOutputDir: string);
  public
    function GetName: string;
    function GetDescription: string;
    procedure Execute(const Args: TCommandLineArgs);
  end;

implementation

function TAddCommand.GetName: string;
begin
  Result := 'add';
end;

function TAddCommand.GetDescription: string;
begin
  Result := 'Adds features to a project. Usage: add mcp-tools [options]';
end;

procedure TAddCommand.ShowUsage;
begin
  SafeWriteLn('');
  SafeWriteLn('Dext Add');
  SafeWriteLn('========');
  SafeWriteLn('  dext add mcp-tools [--output dir]');
  SafeWriteLn('    Writes MCP tool stub units (domain/DataAPI bridge hooks).');
  SafeWriteLn('');
end;

procedure TAddCommand.AddMcpTools(const AOutputDir: string);
var
  Dir, Path: string;
  Content: string;
begin
  Dir := AOutputDir;
  if Dir = '' then
    Dir := GetCurrentDir;
  Dir := TPath.Combine(ExpandFileName(Dir), 'Mcp');
  TDirectory.CreateDirectory(Dir);
  Path := TPath.Combine(Dir, 'McpTools.pas');
  Content :=
    'unit McpTools;' + sLineBreak +
    sLineBreak +
    'interface' + sLineBreak +
    sLineBreak +
    'uses' + sLineBreak +
    '  System.SysUtils;' + sLineBreak +
    sLineBreak +
    '/// <summary>Register domain MCP tools (scaffold from dext add mcp-tools).</summary>' + sLineBreak +
    'procedure RegisterMcpTools;' + sLineBreak +
    sLineBreak +
    'implementation' + sLineBreak +
    sLineBreak +
    'procedure RegisterMcpTools;' + sLineBreak +
    'begin' + sLineBreak +
    '  // Wire MCP bridge / DataAPI tools here (see Dext.AI MCP units).' + sLineBreak +
    'end;' + sLineBreak +
    sLineBreak +
    'end.' + sLineBreak;
  TFile.WriteAllText(Path, Content, TEncoding.UTF8);
  SafeWriteLn('Created ' + Path);
end;

procedure TAddCommand.Execute(const Args: TCommandLineArgs);
var
  Kind, OutDir: string;
begin
  if (Args.Values.Count < 1) or Args.HasOption('help') or Args.HasOption('h') then
  begin
    ShowUsage;
    if Args.Values.Count < 1 then
      System.ExitCode := 1;
    Exit;
  end;
  Kind := Args.Values[0];
  OutDir := Args.GetOption('output', Args.GetOption('o', ''));
  if SameText(Kind, 'mcp-tools') or SameText(Kind, 'mcptools') then
    AddMcpTools(OutDir)
  else
  begin
    SafeWriteLn('Unknown add target: ' + Kind);
    ShowUsage;
    System.ExitCode := 1;
  end;
end;

end.
