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
{  Aspire process spawn (local) + HTML dashboard MVP.                       }
{                                                                           }
{***************************************************************************}
unit Dext.Aspire.Runtime;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.Classes,
  System.IOUtils,
{$IFDEF MSWINDOWS}
  Winapi.Windows,
{$ENDIF}
  Dext.Aspire.AppHost,
  Dext.Collections,
  Dext.Collections.Dict;

type
  TSpawnedProcess = record
    Name: string;
    Pid: Cardinal;
    CommandLine: string;
  end;

  /// <summary>Spawns project executables locally (no Docker by default).</summary>
  TAspireProcessRuntime = class
  private
    FSpawned: IList<TSpawnedProcess>;
  public
    constructor Create;
    /// <summary>
    ///   Starts <paramref name="AProject"/>.Executable when the file exists.
    ///   Returns False when missing (safe unit path).
    /// </summary>
    function TryStartProject(const AProject: IAppHostProjectResource): Boolean;
    function DashboardHtml(const AApp: IDistributedApplication): string;
    property Spawned: IList<TSpawnedProcess> read FSpawned;
  end;

implementation

constructor TAspireProcessRuntime.Create;
begin
  inherited Create;
  FSpawned := TCollections.CreateList<TSpawnedProcess>;
end;

function TAspireProcessRuntime.TryStartProject(
  const AProject: IAppHostProjectResource): Boolean;
{$IFDEF MSWINDOWS}
var
  SI: TStartupInfo;
  PI: TProcessInformation;
  Cmd: string;
  Rec: TSpawnedProcess;
  Pair: TPair<string, string>;
{$ENDIF}
begin
  Result := False;
  if (AProject = nil) or (AProject.Executable = '') then
    Exit;
  if not TFile.Exists(AProject.Executable) then
    Exit;
{$IFDEF MSWINDOWS}
  FillChar(SI, SizeOf(SI), 0);
  SI.cb := SizeOf(SI);
  Cmd := '"' + AProject.Executable + '"';
  // Apply env for child — best-effort via SetEnvironmentVariable before CreateProcess
  if AProject.Environment <> nil then
  begin
    for Pair in AProject.Environment do
      SetEnvironmentVariable(PChar(Pair.Key), PChar(Pair.Value));
  end;
  if CreateProcess(nil, PChar(Cmd), nil, nil, False, 0, nil, nil, SI, PI) then
  begin
    Rec.Name := AProject.Name;
    Rec.Pid := PI.dwProcessId;
    Rec.CommandLine := Cmd;
    FSpawned.Add(Rec);
    CloseHandle(PI.hThread);
    CloseHandle(PI.hProcess);
    Result := True;
  end;
{$ENDIF}
end;

function TAspireProcessRuntime.DashboardHtml(
  const AApp: IDistributedApplication): string;
var
  SB: TStringBuilder;
  R: IAppHostResource;
  S: TSpawnedProcess;
begin
  SB := TStringBuilder.Create;
  try
    SB.AppendLine('<!DOCTYPE html><html><head><title>Dext Aspire Dashboard</title></head><body>');
    SB.AppendLine('<h1>Dext Aspire Dashboard (MVP)</h1>');
    SB.AppendLine('<h2>Resources</h2><ul>');
    if AApp <> nil then
      for R in AApp.Resources do
        SB.AppendFormat('<li>%s (%d) %s</li>',
          [R.Name, Ord(R.Kind), R.ConnectionString]).AppendLine;
    SB.AppendLine('</ul><h2>Spawned</h2><ul>');
    for S in FSpawned do
      SB.AppendFormat('<li>%s pid=%d</li>', [S.Name, S.Pid]).AppendLine;
    SB.AppendLine('</ul></body></html>');
    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

end.
