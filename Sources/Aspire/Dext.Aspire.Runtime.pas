{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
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
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-12-12                                                      }
{                                                                           }
{  Aspire process + Docker spawn deepen (local DX). Live Docker Ignore.     }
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
  TSpawnKind = (skProcess, skDocker);

  TSpawnedProcess = record
    Name: string;
    Pid: Cardinal;
    CommandLine: string;
    Kind: TSpawnKind;
    ContainerId: string;
    Running: Boolean;
  end;

  /// <summary>Docker run argument builder (no daemon required for unit path).</summary>
  TAspireDockerSpec = record
    Image: string;
    Name: string;
    Ports: IList<string>; // host:container
    Env: IDictionary<string, string>;
    Detach: Boolean;
    class function Create(const AImage, AName: string): TAspireDockerSpec; static;
    function WithPort(const AHostContainer: string): TAspireDockerSpec;
    function WithEnv(const AKey, AValue: string): TAspireDockerSpec;
    /// <summary>Builds <c>docker run ...</c> argv string for CreateProcess / logging.</summary>
    function BuildCommandLine: string;
  end;

  /// <summary>Spawns project executables and optional Docker containers locally.</summary>
  TAspireProcessRuntime = class
  private
    FSpawned: IList<TSpawnedProcess>;
    procedure AddSpawned(const ARec: TSpawnedProcess);
  public
    constructor Create;
    /// <summary>
    ///   Starts <paramref name="AProject"/>.Executable when the file exists.
    ///   Returns False when missing (safe unit path).
    /// </summary>
    function TryStartProject(const AProject: IAppHostProjectResource;
      const AWorkingDirectory: string = ''): Boolean;
    /// <summary>Starts every project resource that has an on-disk executable.</summary>
    function StartAllProjects(const AApp: IDistributedApplication): Integer;
    /// <summary>
    ///   Builds and records a Docker run command. When <paramref name="AExecute"/>
    ///   is False (default in unit tests), does not call docker — only records the
    ///   command line. Live docker execute is Cesar-gated.
    /// </summary>
    function TryStartDocker(const ASpec: TAspireDockerSpec;
      AExecute: Boolean = False): Boolean;
    /// <summary>Marks matching spawned entries stopped (best-effort; no kill in unit path).</summary>
    function StopByName(const AName: string): Boolean;
    function DashboardHtml(const AApp: IDistributedApplication): string;
    property Spawned: IList<TSpawnedProcess> read FSpawned;
  end;

implementation

{ TAspireDockerSpec }

class function TAspireDockerSpec.Create(const AImage, AName: string): TAspireDockerSpec;
begin
  Result.Image := AImage;
  Result.Name := AName;
  Result.Ports := TCollections.CreateList<string>;
  Result.Env := TCollections.CreateDictionary<string, string>;
  Result.Detach := True;
end;

function TAspireDockerSpec.WithPort(const AHostContainer: string): TAspireDockerSpec;
begin
  Result := Self;
  if Result.Ports = nil then
    Result.Ports := TCollections.CreateList<string>;
  Result.Ports.Add(AHostContainer);
end;

function TAspireDockerSpec.WithEnv(const AKey, AValue: string): TAspireDockerSpec;
begin
  Result := Self;
  if Result.Env = nil then
    Result.Env := TCollections.CreateDictionary<string, string>;
  Result.Env.AddOrSetValue(AKey, AValue);
end;

function TAspireDockerSpec.BuildCommandLine: string;
var
  SB: TStringBuilder;
  P: string;
  Pair: TPair<string, string>;
begin
  SB := TStringBuilder.Create;
  try
    SB.Append('docker run');
    if Detach then
      SB.Append(' -d');
    if Name <> '' then
      SB.Append(' --name ').Append(Name);
    if Ports <> nil then
      for P in Ports do
        SB.Append(' -p ').Append(P);
    if Env <> nil then
      for Pair in Env do
        SB.Append(' -e ').Append(Pair.Key).Append('=').Append(Pair.Value);
    SB.Append(' ').Append(Image);
    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

{ TAspireProcessRuntime }

constructor TAspireProcessRuntime.Create;
begin
  inherited Create;
  FSpawned := TCollections.CreateList<TSpawnedProcess>;
end;

procedure TAspireProcessRuntime.AddSpawned(const ARec: TSpawnedProcess);
begin
  FSpawned.Add(ARec);
end;

function TAspireProcessRuntime.TryStartProject(
  const AProject: IAppHostProjectResource;
  const AWorkingDirectory: string): Boolean;
{$IFDEF MSWINDOWS}
var
  SI: TStartupInfo;
  PI: TProcessInformation;
  Cmd: string;
  Rec: TSpawnedProcess;
  Pair: TPair<string, string>;
  WorkDir: PChar;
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
  if AProject.Environment <> nil then
    for Pair in AProject.Environment do
      SetEnvironmentVariable(PChar(Pair.Key), PChar(Pair.Value));
  if AWorkingDirectory <> '' then
    WorkDir := PChar(AWorkingDirectory)
  else
    WorkDir := nil;
  if CreateProcess(nil, PChar(Cmd), nil, nil, False, 0, nil, WorkDir, SI, PI) then
  begin
    Rec.Name := AProject.Name;
    Rec.Pid := PI.dwProcessId;
    Rec.CommandLine := Cmd;
    Rec.Kind := skProcess;
    Rec.ContainerId := '';
    Rec.Running := True;
    AddSpawned(Rec);
    CloseHandle(PI.hThread);
    CloseHandle(PI.hProcess);
    Result := True;
  end;
{$ENDIF}
end;

function TAspireProcessRuntime.StartAllProjects(
  const AApp: IDistributedApplication): Integer;
var
  R: IAppHostResource;
  Proj: IAppHostProjectResource;
begin
  Result := 0;
  if AApp = nil then
    Exit;
  for R in AApp.Resources do
    if Supports(R, IAppHostProjectResource, Proj) then
      if TryStartProject(Proj) then
        Inc(Result);
end;

function TAspireProcessRuntime.TryStartDocker(const ASpec: TAspireDockerSpec;
  AExecute: Boolean): Boolean;
var
  Rec: TSpawnedProcess;
  Cmd: string;
{$IFDEF MSWINDOWS}
  SI: TStartupInfo;
  PI: TProcessInformation;
{$ENDIF}
begin
  Result := False;
  if ASpec.Image = '' then
    Exit;
  Cmd := ASpec.BuildCommandLine;
  Rec.Name := ASpec.Name;
  if Rec.Name = '' then
    Rec.Name := ASpec.Image;
  Rec.Pid := 0;
  Rec.CommandLine := Cmd;
  Rec.Kind := skDocker;
  Rec.ContainerId := '';
  Rec.Running := False;

  if not AExecute then
  begin
    // Unit / dry-run path: record intent without talking to the daemon.
    Rec.Running := False;
    AddSpawned(Rec);
    Exit(True);
  end;

{$IFDEF MSWINDOWS}
  FillChar(SI, SizeOf(SI), 0);
  SI.cb := SizeOf(SI);
  if CreateProcess(nil, PChar(Cmd), nil, nil, False, 0, nil, nil, SI, PI) then
  begin
    Rec.Pid := PI.dwProcessId;
    Rec.Running := True;
    AddSpawned(Rec);
    CloseHandle(PI.hThread);
    CloseHandle(PI.hProcess);
    Result := True;
  end;
{$ELSE}
  AddSpawned(Rec);
  Result := False;
{$ENDIF}
end;

function TAspireProcessRuntime.StopByName(const AName: string): Boolean;
var
  i: Integer;
  Rec: TSpawnedProcess;
begin
  Result := False;
  for i := 0 to FSpawned.Count - 1 do
  begin
    Rec := FSpawned[i];
    if SameText(Rec.Name, AName) then
    begin
      Rec.Running := False;
      FSpawned[i] := Rec;
      Result := True;
    end;
  end;
end;

function TAspireProcessRuntime.DashboardHtml(
  const AApp: IDistributedApplication): string;
var
  SB: TStringBuilder;
  R: IAppHostResource;
  S: TSpawnedProcess;
  KindName: string;
begin
  SB := TStringBuilder.Create;
  try
    SB.AppendLine('<!DOCTYPE html><html><head><title>Dext Aspire Dashboard</title></head><body>');
    SB.AppendLine('<h1>Dext Aspire Dashboard</h1>');
    SB.AppendLine('<h2>Resources</h2><ul>');
    if AApp <> nil then
      for R in AApp.Resources do
        SB.AppendFormat('<li>%s (%d) %s</li>',
          [R.Name, Ord(R.Kind), R.ConnectionString]).AppendLine;
    SB.AppendLine('</ul><h2>Spawned</h2><ul>');
    for S in FSpawned do
    begin
      if S.Kind = skDocker then
        KindName := 'docker'
      else
        KindName := 'process';
      SB.AppendFormat('<li>%s kind=%s pid=%d running=%s <code>%s</code></li>',
        [S.Name, KindName, S.Pid, BoolToStr(S.Running, True), S.CommandLine]).AppendLine;
    end;
    SB.AppendLine('</ul></body></html>');
    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

end.
