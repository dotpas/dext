{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2025 Cesar Romero & Dext Contributors             }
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
{  Observability Hub middleware (S78): /_dext/dashboard + JSON poll API.    }
{                                                                           }
{***************************************************************************}
unit Dext.Web.Observability;

interface

uses
  System.SysUtils,
  System.Classes,
  Dext.Web.Interfaces,
  Dext.Web.Builder,
  Dext.Logging.Telemetry,
  Dext.Logging.Observability.Hub,
  Dext.Web.Observability.Copy,
  Dext.Web.Observability.HubAssets;

type
  TObservabilityHubOptions = Dext.Logging.Observability.Hub.TObservabilityHubOptions;
  TBufferedTelemetryEvent = Dext.Logging.Observability.Hub.TBufferedTelemetryEvent;
  IObservabilityHubBuffer = Dext.Logging.Observability.Hub.IObservabilityHubBuffer;
  TInProcessTelemetryBuffer = Dext.Logging.Observability.Hub.TInProcessTelemetryBuffer;
  TObservabilityCopy = Dext.Web.Observability.Copy.TObservabilityCopy;

  /// <summary>
  ///   Serves the Observability Hub UI, shared assets, and JSON APIs under PathBase.
  /// </summary>
  TObservabilityMiddleware = class(TMiddleware)
  private
    FBuffer: IObservabilityHubBuffer;
    FPathBase: string;
    FDashboardPath: string;
    FEventsPath: string;
    FClearPath: string;
    FCssPath: string;
    FJsPath: string;
    function ShouldHandle(const APath: string): Boolean;
    procedure HandleDashboard(AContext: IHttpContext);
    procedure HandleEvents(AContext: IHttpContext);
    procedure HandleClear(AContext: IHttpContext);
    procedure HandleCss(AContext: IHttpContext);
    procedure HandleJs(AContext: IHttpContext);
  public
    /// <summary>Creates middleware bound to a shared hub buffer.</summary>
    constructor Create(const ABuffer: IObservabilityHubBuffer; const APathBase: string);

    procedure Invoke(AContext: IHttpContext; ANext: TRequestDelegate); override;
  end;

  /// <summary>
  ///   Extension methods to enable the in-app Observability Hub.
  /// </summary>
  TObservabilityExtensions = class
  public
    /// <summary>
    ///   Subscribes an in-process buffer and mounts /_dext/dashboard when options.Enabled.
    /// </summary>
    class function UseDextObservability(App: IApplicationBuilder;
      const AOptions: TObservabilityHubOptions): IApplicationBuilder; overload;
    /// <summary>Uses TObservabilityHubOptions.Default (DEBUG-on / RELEASE-off).</summary>
    class function UseDextObservability(App: IApplicationBuilder): IApplicationBuilder; overload;
  end;

implementation

{ TObservabilityMiddleware }

constructor TObservabilityMiddleware.Create(const ABuffer: IObservabilityHubBuffer;
  const APathBase: string);
var
  Base: string;
begin
  inherited Create;
  FBuffer := ABuffer;
  Base := APathBase.TrimRight(['/']);
  if Base = '' then
    Base := '/_dext';
  FPathBase := Base;
  FDashboardPath := Base + '/dashboard';
  FEventsPath := Base + '/api/events';
  FClearPath := Base + '/api/clear';
  FCssPath := Base + '/assets/observability-hub.css';
  FJsPath := Base + '/assets/observability-hub.js';
end;

function TObservabilityMiddleware.ShouldHandle(const APath: string): Boolean;
begin
  Result := APath.Equals(FDashboardPath)
    or APath.Equals(FEventsPath)
    or APath.Equals(FClearPath)
    or APath.Equals(FCssPath)
    or APath.Equals(FJsPath)
    or APath.Equals(FPathBase)
    or APath.Equals(FPathBase + '/');
end;

procedure TObservabilityMiddleware.HandleDashboard(AContext: IHttpContext);
begin
  AContext.Response.StatusCode := 200;
  AContext.Response.SetContentType('text/html; charset=utf-8');
  AContext.Response.Write(BuildObservabilityHubHtml(FCssPath, FJsPath, FEventsPath, FClearPath));
end;

procedure TObservabilityMiddleware.HandleCss(AContext: IHttpContext);
begin
  AContext.Response.StatusCode := 200;
  AContext.Response.SetContentType('text/css; charset=utf-8');
  AContext.Response.AddHeader('Cache-Control', 'no-store');
  AContext.Response.Write(GetObservabilityHubCss);
end;

procedure TObservabilityMiddleware.HandleJs(AContext: IHttpContext);
begin
  AContext.Response.StatusCode := 200;
  AContext.Response.SetContentType('application/javascript; charset=utf-8');
  AContext.Response.AddHeader('Cache-Control', 'no-store');
  AContext.Response.Write(GetObservabilityHubJs);
end;

procedure TObservabilityMiddleware.HandleEvents(AContext: IHttpContext);
var
  SinceText: string;
  SinceSequence: Int64;
begin
  SinceText := AContext.Request.GetQueryParam('since');
  if SinceText = '' then
    SinceSequence := 0
  else
    SinceSequence := StrToInt64Def(SinceText, 0);

  AContext.Response.StatusCode := 200;
  AContext.Response.SetContentType('application/json; charset=utf-8');
  AContext.Response.AddHeader('Cache-Control', 'no-store');
  AContext.Response.Write(FBuffer.ToJson(SinceSequence));
end;

procedure TObservabilityMiddleware.HandleClear(AContext: IHttpContext);
begin
  FBuffer.Clear;
  AContext.Response.StatusCode := 204;
end;

procedure TObservabilityMiddleware.Invoke(AContext: IHttpContext; ANext: TRequestDelegate);
var
  Path: string;
  Method: string;
begin
  Path := AContext.Request.Path;
  if not ShouldHandle(Path) then
  begin
    ANext(AContext);
    Exit;
  end;

  Method := AContext.Request.Method.ToUpperInvariant;
  if Path.Equals(FDashboardPath) or Path.Equals(FPathBase) or Path.Equals(FPathBase + '/') then
  begin
    if Method = 'GET' then
      HandleDashboard(AContext)
    else
      AContext.Response.StatusCode := 405;
    Exit;
  end;

  if Path.Equals(FCssPath) then
  begin
    if Method = 'GET' then
      HandleCss(AContext)
    else
      AContext.Response.StatusCode := 405;
    Exit;
  end;

  if Path.Equals(FJsPath) then
  begin
    if Method = 'GET' then
      HandleJs(AContext)
    else
      AContext.Response.StatusCode := 405;
    Exit;
  end;

  if Path.Equals(FEventsPath) then
  begin
    if Method = 'GET' then
      HandleEvents(AContext)
    else
      AContext.Response.StatusCode := 405;
    Exit;
  end;

  if Path.Equals(FClearPath) then
  begin
    if (Method = 'POST') or (Method = 'DELETE') then
      HandleClear(AContext)
    else
      AContext.Response.StatusCode := 405;
    Exit;
  end;

  ANext(AContext);
end;

{ TObservabilityExtensions }

class function TObservabilityExtensions.UseDextObservability(App: IApplicationBuilder;
  const AOptions: TObservabilityHubOptions): IApplicationBuilder;
var
  Buffer: IObservabilityHubBuffer;
  Observer: ITelemetryObserver;
  MetricsObserver: ITelemetryObserver;
  Middleware: IMiddleware;
  PathBase: string;
  Capacity: Integer;
begin
  Result := App;
  if not AOptions.Enabled then
    Exit;

  if AOptions.Capacity > 0 then
    Capacity := AOptions.Capacity
  else
    Capacity := 2048;

  if AOptions.PathBase <> '' then
    PathBase := AOptions.PathBase
  else
    PathBase := '/_dext';

  Buffer := TInProcessTelemetryBuffer.Create(Capacity);
  Observer := Buffer as ITelemetryObserver;
  TDiagnosticSource.Instance.Subscribe(Observer);

  MetricsObserver := TMetricsTelemetryObserver.Create;
  TDiagnosticSource.Instance.Subscribe(MetricsObserver);

  Middleware := TObservabilityMiddleware.Create(Buffer, PathBase);
  Result := App.UseMiddleware(Middleware);
end;

class function TObservabilityExtensions.UseDextObservability(App: IApplicationBuilder): IApplicationBuilder;
begin
  Result := UseDextObservability(App, TObservabilityHubOptions.Default);
end;

end.
