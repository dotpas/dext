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
unit Dext.Testing.Integration;

interface

uses
  System.SysUtils,
  System.Classes,
  System.TimeSpan;

type
  TTestResult = (trNone, trPassed, trFailed, trSkipped, trTimeout, trError);

  TTestInfo = record
    FixtureName: string;
    UnitName: string;
    ClassName: string;
    TestName: string;
    DisplayName: string;
    Result: TTestResult;
    Duration: TTimeSpan;
    ErrorMessage: string;
    ExceptionName: string;
    StackTrace: string;
    CodeAddress: Pointer;
    Categories: TArray<string>;
    /// <summary>The two values of a failed comparison (Should(X).Be(Y)),
    /// when the assertion knew them; HasValues says so.</summary>
    Expected: string;
    Actual: string;
    HasValues: Boolean;
    /// <summary>For a generated case that failed: a smaller case that also
    /// fails, as "(arg, arg)", or empty when none was found.</summary>
    SmallestCase: string;
  end;

type
  ITestRunnerIntegration = interface
    ['{BCB5C2DF-E81D-4A59-BF26-6DF4804FEA97}']
    function GetName: string;
    procedure Execute(const APort: Integer);
  end;

  ITestExecutionHook = interface
    ['{E4B8B67D-89C0-466D-B029-44F43F96245F}']
    function IsActive: Boolean;
    procedure Execute(const ARunProc: TProc);
  end;

  /// <summary>
  ///   Asks a library whether the test that just ran left something unfinished
  ///   on this thread (for example, a mock setup whose call was never
  ///   intercepted). Returns the problem, or '' when there is none, and forgets
  ///   it either way.
  /// </summary>
  TTestEndCheck = function: string;

  /// <summary>Raised by the runner when a test end check reports a problem.</summary>
  ETestEndCheckFailed = class(Exception);

  TTestRunnerRegistry = class
  private
    class var FIntegrations: TInterfaceList;
    class var FExecutionHooks: TInterfaceList;
    class var FTestEndChecks: TArray<TTestEndCheck>;
    class function GetIntegrations: TInterfaceList; static;
    class function GetExecutionHooks: TInterfaceList; static;
    class procedure ReleaseDextHostSwitches; static;
  public
    class procedure RegisterIntegration(const AIntegration: ITestRunnerIntegration); static;
    class function TryExecuteFromCommandLine: Boolean; static;
    class procedure RegisterExecutionHook(const AHook: ITestExecutionHook); static;
    class function TryExecuteActiveHook(const ARunProc: TProc): Boolean; static;
    class function IsAnyHookActive: Boolean; static;
    /// <summary>Registers a test end check; call it from an initialization section.</summary>
    class procedure RegisterTestEndCheck(const ACheck: TTestEndCheck); static;
    /// <summary>
    ///   Runs every test end check on the calling thread and returns their
    ///   problems, one per line, or '' when there is none.
    /// </summary>
    class function CollectTestEndProblems: string; static;
  end;

implementation

{$IFDEF MSWINDOWS}
uses
  Winapi.Windows;
{$ENDIF}

{ TTestRunnerRegistry }

{$IFDEF MSWINDOWS}
function IsDextHostToken(const Token: string; out TakesValue: Boolean): Boolean;
var
  S: string;
begin
  TakesValue := False;
  S := Token.ToLower;
  Result := (S = '-no-wait') or (S = '/no-wait') or (S = '--no-wait')
    or (S = '-discover') or (S = '/discover') or (S = '--discover')
    or (S = '-no-dashboard') or (S = '/no-dashboard') or (S = '--no-dashboard')
    or (S = '-externalui') or (S = '/externalui') or (S = '--externalui')
    or (S = '-dext-headless') or (S = '/dext-headless') or (S = '--dext-headless');
  if Result then
    Exit;
  if (S = '-port') or (S = '/port') or (S = '--port') then
  begin
    TakesValue := True;
    Exit(True);
  end;
  Result := S.StartsWith('--port=') or S.StartsWith('--port:')
    or S.StartsWith('-port=') or S.StartsWith('-port:')
    or S.StartsWith('/port=') or S.StartsWith('/port:')
    or S.StartsWith('-junit:') or S.StartsWith('/junit:') or S.StartsWith('--junit=')
    or S.StartsWith('-json:') or S.StartsWith('/json:') or S.StartsWith('--json=')
    or S.StartsWith('-html:') or S.StartsWith('/html:') or S.StartsWith('--html=')
    or S.StartsWith('-sonar:') or S.StartsWith('/sonar:') or S.StartsWith('--sonar=')
    or S.StartsWith('-sonarqube:') or S.StartsWith('/sonarqube:') or S.StartsWith('--sonarqube=')
    or S.StartsWith('-filter:') or S.StartsWith('/filter:') or S.StartsWith('--filter=')
    or S.StartsWith('-fixture:') or S.StartsWith('/fixture:') or S.StartsWith('--fixture=')
    or S.StartsWith('-category:') or S.StartsWith('/category:') or S.StartsWith('--category=');
end;

function QuoteCommandArg(const Value: string): string;
begin
  if (Value = '') or (Value.IndexOf(' ') >= 0) or (Value.IndexOf('"') >= 0) then
    Result := '"' + Value.Replace('"', '""') + '"'
  else
    Result := Value;
end;
{$ENDIF}

class procedure TTestRunnerRegistry.ReleaseDextHostSwitches;
{$IFDEF MSWINDOWS}
var
  Cmd: PChar;
  Rebuilt: string;
  Token: string;
  I: Integer;
  TakesValue: Boolean;
  OldLen, NewLen: Integer;
begin
  Rebuilt := QuoteCommandArg(ParamStr(0));
  I := 1;
  while I <= ParamCount do
  begin
    Token := ParamStr(I);
    if IsDextHostToken(Token, TakesValue) then
    begin
      Inc(I);
      if TakesValue and (I <= ParamCount) then
      begin
        Token := ParamStr(I);
        if (Token <> '') and (Token[1] <> '-') and (Token[1] <> '/') then
          Inc(I);
      end;
      Continue;
    end;
    Rebuilt := Rebuilt + ' ' + QuoteCommandArg(Token);
    Inc(I);
  end;

  Cmd := GetCommandLine;
  if Cmd = nil then
    Exit;
  OldLen := StrLen(Cmd);
  NewLen := Length(Rebuilt);
  if NewLen > OldLen then
    Exit;
  Move(PChar(Rebuilt)^, Cmd^, NewLen * SizeOf(Char));
  Cmd[NewLen] := #0;
end;
{$ELSE}
begin
end;
{$ENDIF}

class function TTestRunnerRegistry.GetIntegrations: TInterfaceList;
begin
  if FIntegrations = nil then
    FIntegrations := TInterfaceList.Create;
  Result := FIntegrations;
end;

class procedure TTestRunnerRegistry.RegisterIntegration(const AIntegration: ITestRunnerIntegration);
begin
  GetIntegrations.Add(AIntegration);
end;

class function TTestRunnerRegistry.TryExecuteFromCommandLine: Boolean;
var
  PortStr: string;
  Port: Integer;
  Intf: IInterface;
  Runner: ITestRunnerIntegration;
begin
  Result := False;
  if FindCmdLineSwitch('port', PortStr, True) or FindCmdLineSwitch('-port', PortStr, True) then
  begin
    Port := StrToIntDef(PortStr, 8102);
    if GetIntegrations.Count > 0 then
    begin
      Intf := GetIntegrations[0];
      if Supports(Intf, ITestRunnerIntegration, Runner) then
      begin
        Runner.Execute(Port);
        Exit(True);
      end;
    end;
  end;
  { Direct run (script, CI, double-click): DUnit, DUnit2 and DUnitX keep their
    own options. Explorer switches such as -no-wait are removed first. }
  ReleaseDextHostSwitches;
end;

class function TTestRunnerRegistry.GetExecutionHooks: TInterfaceList;
begin
  if FExecutionHooks = nil then
    FExecutionHooks := TInterfaceList.Create;
  Result := FExecutionHooks;
end;

class procedure TTestRunnerRegistry.RegisterExecutionHook(const AHook: ITestExecutionHook);
begin
  GetExecutionHooks.Add(AHook);
end;

class function TTestRunnerRegistry.TryExecuteActiveHook(const ARunProc: TProc): Boolean;
var
  i: Integer;
  Intf: IInterface;
  Hook: ITestExecutionHook;
begin
  Result := False;
  for i := 0 to GetExecutionHooks.Count - 1 do
  begin
    Intf := GetExecutionHooks[i];
    if Supports(Intf, ITestExecutionHook, Hook) then
    begin
      if Hook.IsActive then
      begin
        Hook.Execute(ARunProc);
        Exit(True);
      end;
    end;
  end;
end;

class function TTestRunnerRegistry.IsAnyHookActive: Boolean;
var
  i: Integer;
  Intf: IInterface;
  Hook: ITestExecutionHook;
begin
  Result := False;
  for i := 0 to GetExecutionHooks.Count - 1 do
  begin
    Intf := GetExecutionHooks[i];
    if Supports(Intf, ITestExecutionHook, Hook) then
    begin
      if Hook.IsActive then
        Exit(True);
    end;
  end;
end;

class procedure TTestRunnerRegistry.RegisterTestEndCheck(const ACheck: TTestEndCheck);
begin
  if not Assigned(ACheck) then
    Exit;
  SetLength(FTestEndChecks, Length(FTestEndChecks) + 1);
  FTestEndChecks[High(FTestEndChecks)] := ACheck;
end;

class function TTestRunnerRegistry.CollectTestEndProblems: string;
var
  i: Integer;
  Check: TTestEndCheck;
  Problem: string;
begin
  Result := '';
  for i := 0 to High(FTestEndChecks) do
  begin
    Check := FTestEndChecks[i];
    Problem := Check();
    if Problem = '' then
      Continue;
    if Result <> '' then
      Result := Result + sLineBreak;
    Result := Result + Problem;
  end;
end;

initialization

finalization
  if TTestRunnerRegistry.FIntegrations <> nil then
    TTestRunnerRegistry.FIntegrations.Free;
  if TTestRunnerRegistry.FExecutionHooks <> nil then
    TTestRunnerRegistry.FExecutionHooks.Free;

end.

