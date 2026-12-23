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
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-12-23                                                      }
{                                                                           }
{  Lets a request handler tell the server that it is about to block, so the }
{  server can keep serving other requests during that wait.                 }
{                                                                           }
{***************************************************************************}
unit Dext.Server.BlockingWait;

interface

type
  /// <summary>Called by the server when a handler starts or ends a blocking wait.</summary>
  TDextBlockingWaitProc = procedure;

/// <summary>
///   Starts the blocking-wait scope of one request on the calling thread.
///   ADeadline starts at 0 and receives the deadline of the first wait; it must
///   stay valid until EndBlockingWaitScope. AOnBegin and AOnEnd are optional.
/// </summary>
procedure BeginBlockingWaitScope(var ADeadline: UInt64;
  AOnBegin: TDextBlockingWaitProc = nil; AOnEnd: TDextBlockingWaitProc = nil);
/// <summary>Ends the scope started by BeginBlockingWaitScope.</summary>
procedure EndBlockingWaitScope;
/// <summary>
///   Tick count (TThread.GetTickCount64) at which a wait of ATimeoutMs ends.
///   Inside a scope every wait of the request shares the first deadline.
/// </summary>
function BlockingWaitDeadline(ATimeoutMs: Cardinal): UInt64;
/// <summary>Tells the server that the handler is about to block. No effect outside a scope.</summary>
procedure EnterBlockingWait;
/// <summary>Tells the server that the wait is over. No effect outside a scope.</summary>
procedure LeaveBlockingWait;

implementation

uses
  System.Classes;

threadvar
  ScopeDeadline: PUInt64;
  ScopeOnBegin: TDextBlockingWaitProc;
  ScopeOnEnd: TDextBlockingWaitProc;

procedure BeginBlockingWaitScope(var ADeadline: UInt64;
  AOnBegin, AOnEnd: TDextBlockingWaitProc);
begin
  ScopeDeadline := @ADeadline;
  ScopeOnBegin := AOnBegin;
  ScopeOnEnd := AOnEnd;
end;

procedure EndBlockingWaitScope;
begin
  ScopeDeadline := nil;
  ScopeOnBegin := nil;
  ScopeOnEnd := nil;
end;

function BlockingWaitDeadline(ATimeoutMs: Cardinal): UInt64;
begin
  if (ScopeDeadline <> nil) and (ScopeDeadline^ <> 0) then
    Exit(ScopeDeadline^);
  Result := TThread.GetTickCount64 + ATimeoutMs;
  if ScopeDeadline <> nil then
    ScopeDeadline^ := Result;
end;

procedure EnterBlockingWait;
begin
  if Assigned(ScopeOnBegin) then
    ScopeOnBegin();
end;

procedure LeaveBlockingWait;
begin
  if Assigned(ScopeOnEnd) then
    ScopeOnEnd();
end;

end.
