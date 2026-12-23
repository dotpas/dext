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
{  Blocking-wait scope between a request handler and the server.            }
{                                                                           }
{***************************************************************************}
unit Dext.Server.BlockingWait.Tests;

interface

uses
  Dext.Testing.Attributes;

type
  /// <summary>Blocking-wait scope: shared deadline and server notifications.</summary>
  [TestFixture('Dext server blocking wait')]
  TBlockingWaitTests = class
  public
    [Test]
    procedure Deadline_IsSharedInsideTheScope;
    [Test]
    procedure Deadline_IsNewOutsideTheScope;
    [Test]
    procedure Notifications_RunOnlyInsideTheScope;
  end;

implementation

uses
  System.Classes,
  System.SysUtils,
  Dext.Assertions,
  Dext.Server.BlockingWait;

var
  BeginCount: Integer;
  EndCount: Integer;

procedure CountBegin;
begin
  Inc(BeginCount);
end;

procedure CountEnd;
begin
  Inc(EndCount);
end;

procedure TBlockingWaitTests.Deadline_IsSharedInsideTheScope;
var
  Deadline, First, Second: UInt64;
begin
  Deadline := 0;
  BeginBlockingWaitScope(Deadline);
  try
    First := BlockingWaitDeadline(1000);
    TThread.Sleep(40);
    Second := BlockingWaitDeadline(1000);
  finally
    EndBlockingWaitScope;
  end;
  Should(First = Second).BeTrue;
  Should(Deadline = First).BeTrue;
end;

procedure TBlockingWaitTests.Deadline_IsNewOutsideTheScope;
var
  Deadline, Inside, Outside: UInt64;
begin
  Deadline := 0;
  BeginBlockingWaitScope(Deadline);
  Inside := BlockingWaitDeadline(1000);
  EndBlockingWaitScope;
  TThread.Sleep(40);
  Outside := BlockingWaitDeadline(1000);
  Should(Outside > Inside).BeTrue;
  Should(Deadline = Inside).BeTrue;
end;

procedure TBlockingWaitTests.Notifications_RunOnlyInsideTheScope;
var
  Deadline: UInt64;
begin
  BeginCount := 0;
  EndCount := 0;
  Deadline := 0;
  BeginBlockingWaitScope(Deadline, CountBegin, CountEnd);
  try
    EnterBlockingWait;
    LeaveBlockingWait;
  finally
    EndBlockingWaitScope;
  end;
  EnterBlockingWait;
  LeaveBlockingWait;
  Should(BeginCount).Be(1);
  Should(EndCount).Be(1);
end;

end.
