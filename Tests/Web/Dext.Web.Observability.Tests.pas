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
  Dext.Logging.Observability.Hub,
  Dext.Web.Observability.Copy,
  Dext.Web.Observability.HubAssets;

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
    [Test]
    procedure Copy_ExtractSql_ShouldPreferDbStatementAlias;
    [Test]
    procedure Copy_BuildCurl_ShouldPrefixRelativePath;
    [Test]
    procedure Copy_BuildCurl_ShouldKeepAbsoluteUrl;
    [Test]
    procedure Copy_ExtractStack_ShouldReadExceptionStack;
    [Test]
    procedure HubAssets_ShouldEmbedCssAndJs;
    [Test]
    procedure HubAssets_Html_ShouldReferenceAssetRoutes;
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

procedure TDextObservabilityHubTests.Copy_ExtractSql_ShouldPreferDbStatementAlias;
var
  Data: TJSONObject;
begin
  Data := TJSONObject.Create;
  try
    Data.AddPair('db.statement', 'select id from orders');
    Should(TObservabilityCopy.ExtractSql(Data)).Be('select id from orders');
    Data.AddPair('sql', 'select 1');
    // Sidecar-compatible: plain sql wins when both are present
    Should(TObservabilityCopy.ExtractSql(Data)).Be('select 1');
  finally
    Data.Free;
  end;
end;

procedure TDextObservabilityHubTests.Copy_BuildCurl_ShouldPrefixRelativePath;
var
  Data: TJSONObject;
  Curl: string;
begin
  Data := TJSONObject.Create;
  try
    Data.AddPair('Method', 'POST');
    Data.AddPair('Path', '/api/orders');
    Curl := TObservabilityCopy.BuildCurl(Data);
    Should(Curl.Contains('curl -X POST')).BeTrue;
    Should(Curl.Contains('"http://localhost/api/orders"')).BeTrue;
  finally
    Data.Free;
  end;
end;

procedure TDextObservabilityHubTests.Copy_BuildCurl_ShouldKeepAbsoluteUrl;
var
  Data: TJSONObject;
  Curl: string;
begin
  Data := TJSONObject.Create;
  try
    Data.AddPair('http.method', 'GET');
    Data.AddPair('http.url', 'https://example.com/v1/ping');
    Curl := TObservabilityCopy.BuildCurl(Data);
    Should(Curl).Be('curl -X GET "https://example.com/v1/ping"');
  finally
    Data.Free;
  end;
end;

procedure TDextObservabilityHubTests.Copy_ExtractStack_ShouldReadExceptionStack;
var
  Data: TJSONObject;
begin
  Data := TJSONObject.Create;
  try
    Data.AddPair('exceptionStack', 'at TOrderService.Place');
    Should(TObservabilityCopy.ExtractStack(Data)).Be('at TOrderService.Place');
  finally
    Data.Free;
  end;
end;

procedure TDextObservabilityHubTests.HubAssets_ShouldEmbedCssAndJs;
begin
  Should(GetObservabilityHubCss.Contains('--accent')).BeTrue;
  Should(GetObservabilityHubJs.Contains('DextObservabilityHub')).BeTrue;
  Should(GetObservabilityHubJs.Contains('buildCurl')).BeTrue;
  Should(GetObservabilityHubJs.Contains('ganttLayout')).BeTrue;
end;

procedure TDextObservabilityHubTests.HubAssets_Html_ShouldReferenceAssetRoutes;
var
  Html: string;
begin
  Html := BuildObservabilityHubHtml(
    '/_dext/assets/observability-hub.css',
    '/_dext/assets/observability-hub.js',
    '/_dext/api/events',
    '/_dext/api/clear');
  Should(Html.Contains('/_dext/assets/observability-hub.css')).BeTrue;
  Should(Html.Contains('/_dext/assets/observability-hub.js')).BeTrue;
  Should(Html.Contains('/_dext/api/events')).BeTrue;
  Should(Html.Contains('Trace Gantt')).BeTrue;
end;

end.
