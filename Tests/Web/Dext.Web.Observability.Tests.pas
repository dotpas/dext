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
{                                                                           }
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-11-15                                                      }
{                                                                           }
{***************************************************************************}
unit Dext.Web.Observability.Tests;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.JSON,
  Dext.Testing,
  Dext.Testing.Attributes,
  Dext.Logging.Telemetry,
  Dext.Logging.Observability.Hub;

type
  [TestFixture('Dext Observability Hub')]
  TDextObservabilityHubTests = class
  public
    [Test]
    procedure Buffer_OnEvent_ShouldRetainAndSequence;
    [Test]
    procedure Buffer_ShouldWrapAtCapacity;
    [Test]
    procedure Buffer_ToJson_ShouldFilterBySince;
    [Test]
    procedure Buffer_Clear_ShouldReset;
    [Test]
    procedure Options_Default_ShouldUseHubPath;
    [Test]
    procedure DiagnosticSource_WithBuffer_ShouldActivate;
  end;

implementation

{ TDextObservabilityHubTests }

procedure TDextObservabilityHubTests.Buffer_OnEvent_ShouldRetainAndSequence;
var
  Buffer: TInProcessTelemetryBuffer;
  Observer: ITelemetryObserver;
  Hub: IObservabilityHubBuffer;
  Payload: TJSONObject;
  Ev: TTelemetryEvent;
  Json: string;
begin
  Buffer := TInProcessTelemetryBuffer.Create(32);
  Observer := Buffer;
  Hub := Buffer;

  Payload := TJSONObject.Create;
  try
    Payload.AddPair('sql', 'select 1');
    Ev := Default(TTelemetryEvent);
    Ev.Name := 'SQL.Query';
    Ev.Timestamp := Now;
    Ev.Data := Payload;
    Ev.Category := 'SQL';
    Ev.DurationMs := 3;
    Ev.Status := 'Success';
    Ev.TraceId := 't1';
    Ev.SpanId := 's1';
    Observer.OnEvent(Ev);
  finally
    Payload.Free;
  end;

  Should(Hub.Count).Be(1);
  Should(Hub.LastSequence).Be(1);
  Json := Hub.ToJson(0);
  Should(Json.Contains('"SQL.Query"')).BeTrue;
  Should(Json.Contains('"select 1"')).BeTrue;
end;

procedure TDextObservabilityHubTests.Buffer_ShouldWrapAtCapacity;
var
  Buffer: TInProcessTelemetryBuffer;
  Observer: ITelemetryObserver;
  Hub: IObservabilityHubBuffer;
  i: Integer;
  Ev: TTelemetryEvent;
begin
  Buffer := TInProcessTelemetryBuffer.Create(16);
  Observer := Buffer;
  Hub := Buffer;

  for i := 1 to 20 do
  begin
    Ev := Default(TTelemetryEvent);
    Ev.Name := 'E' + IntToStr(i);
    Ev.Category := 'SYS';
    Ev.Timestamp := Now;
    Observer.OnEvent(Ev);
  end;

  Should(Hub.Count).Be(16);
  Should(Hub.LastSequence).Be(20);
  // Capacity 16 after 20 writes keeps E5..E20
  Should(Hub.ToJson(0).Contains('"E4"')).BeFalse;
  Should(Hub.ToJson(0).Contains('"E5"')).BeTrue;
  Should(Hub.ToJson(0).Contains('"E20"')).BeTrue;
end;

procedure TDextObservabilityHubTests.Buffer_ToJson_ShouldFilterBySince;
var
  Buffer: TInProcessTelemetryBuffer;
  Observer: ITelemetryObserver;
  Hub: IObservabilityHubBuffer;
  Ev: TTelemetryEvent;
  Json: string;
begin
  Buffer := TInProcessTelemetryBuffer.Create(32);
  Observer := Buffer;
  Hub := Buffer;

  Ev := Default(TTelemetryEvent);
  Ev.Name := 'first';
  Ev.Category := 'SYS';
  Ev.Timestamp := Now;
  Observer.OnEvent(Ev);

  Ev.Name := 'second';
  Observer.OnEvent(Ev);

  Json := Hub.ToJson(1);
  Should(Json.Contains('"first"')).BeFalse;
  Should(Json.Contains('"second"')).BeTrue;
end;

procedure TDextObservabilityHubTests.Buffer_Clear_ShouldReset;
var
  Buffer: TInProcessTelemetryBuffer;
  Observer: ITelemetryObserver;
  Hub: IObservabilityHubBuffer;
  Ev: TTelemetryEvent;
begin
  Buffer := TInProcessTelemetryBuffer.Create(32);
  Observer := Buffer;
  Hub := Buffer;

  Ev := Default(TTelemetryEvent);
  Ev.Name := 'x';
  Ev.Category := 'SYS';
  Ev.Timestamp := Now;
  Observer.OnEvent(Ev);

  Hub.Clear;
  Should(Hub.Count).Be(0);
  Should(Hub.LastSequence).Be(0);
end;

procedure TDextObservabilityHubTests.Options_Default_ShouldUseHubPath;
var
  Options: TObservabilityHubOptions;
begin
  Options := TObservabilityHubOptions.Default;
  Should(Options.PathBase).Be('/_dext');
  Should(Options.Capacity).Be(2048);
end;

procedure TDextObservabilityHubTests.DiagnosticSource_WithBuffer_ShouldActivate;
var
  Buffer: TInProcessTelemetryBuffer;
  Observer: ITelemetryObserver;
  Hub: IObservabilityHubBuffer;
  Data: TJSONObject;
begin
  Buffer := TInProcessTelemetryBuffer.Create(32);
  Observer := Buffer;
  Hub := Buffer;
  TDiagnosticSource.Instance.Subscribe(Observer);
  try
    Should(TDiagnosticSource.Instance.IsActive).BeTrue;
    Data := TJSONObject.Create;
    Data.AddPair('Path', '/api/demo');
    TDiagnosticSource.Instance.Write('HTTP.Request', Data, 'HTTP', 12);
    Should(Hub.Count).Be(1);
    Should(Hub.ToJson(0).Contains('HTTP.Request')).BeTrue;
  finally
    TDiagnosticSource.Instance.Unsubscribe(Observer);
  end;
end;

end.
