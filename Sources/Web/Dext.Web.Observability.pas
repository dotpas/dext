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
  Dext.Logging.Observability.Hub;

type
  TObservabilityHubOptions = Dext.Logging.Observability.Hub.TObservabilityHubOptions;
  TBufferedTelemetryEvent = Dext.Logging.Observability.Hub.TBufferedTelemetryEvent;
  IObservabilityHubBuffer = Dext.Logging.Observability.Hub.IObservabilityHubBuffer;
  TInProcessTelemetryBuffer = Dext.Logging.Observability.Hub.TInProcessTelemetryBuffer;

  /// <summary>
  ///   Serves the Observability Hub UI and JSON APIs under PathBase.
  /// </summary>
  TObservabilityMiddleware = class(TMiddleware)
  private
    FBuffer: IObservabilityHubBuffer;
    FPathBase: string;
    FDashboardPath: string;
    FEventsPath: string;
    FClearPath: string;
    function ShouldHandle(const APath: string): Boolean;
    function GetDashboardHtml: string;
    procedure HandleDashboard(AContext: IHttpContext);
    procedure HandleEvents(AContext: IHttpContext);
    procedure HandleClear(AContext: IHttpContext);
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
end;

function TObservabilityMiddleware.ShouldHandle(const APath: string): Boolean;
begin
  Result := APath.Equals(FDashboardPath)
    or APath.Equals(FEventsPath)
    or APath.Equals(FClearPath)
    or APath.Equals(FPathBase)
    or APath.Equals(FPathBase + '/');
end;

function TObservabilityMiddleware.GetDashboardHtml: string;
var
  Script: string;
begin
  Script :=
    '(function(){' +
    'var eventsPath=' + QuotedStr(FEventsPath) + ';' +
    'var clearPath=' + QuotedStr(FClearPath) + ';' +
    'var since=0,items=[],selected=null;' +
    'var stream=document.getElementById("stream");' +
    'var gantt=document.getElementById("gantt");' +
    'var inspector=document.getElementById("inspector");' +
    'var stats=document.getElementById("stats");' +
    'function esc(s){return String(s||"").replace(/[&<>]/g,function(c){return {"&":"&amp;","<":"&lt;",">":"&gt;"}[c];});}' +
    'function extractSql(e){if(!e||!e.data)return"";return e.data.sql||e.data.SQL||"";}' +
    'function buildCurl(e){if(!e||e.category!=="HTTP"||!e.data)return"";' +
    'var m=e.data.Method||e.data.method||"GET";var p=e.data.Path||e.data.path||"/";' +
    'return "curl -X "+m+" \"http://localhost"+p+"\"";}' +
    'function showSelected(){' +
    'if(!selected){inspector.textContent="Select an event";gantt.innerHTML="";return;}' +
    'var related=items.filter(function(e){return selected.traceId&&e.traceId===selected.traceId;});' +
    'var maxDur=1;related.forEach(function(e){if((e.durationMs||1)>maxDur)maxDur=e.durationMs||1;});' +
    'gantt.innerHTML=related.map(function(e){' +
    'var w=Math.max(4,Math.round(100*(e.durationMs||0)/maxDur));' +
    'return "<div class=\"bar\"><i style=\"width:"+w+"%\"></i><span>"+esc(e.name)+" · "+(e.durationMs||0)+"ms</span></div>";' +
    '}).join("")||"<div style=\"color:var(--muted);padding:8px\">No related spans</div>";' +
    'var curl=buildCurl(selected);var sql=extractSql(selected);' +
    'var stack=(selected.data&&(selected.data.stack||selected.data.exceptionStack))||"";' +
    'inspector.textContent=JSON.stringify(selected,null,2)+(curl?"\n\n# Copy as cURL\n"+curl:"")+(sql?"\n\n-- Copy as SQL\n"+sql:"")+(stack?"\n\n# Stack\n"+stack:"");}' +
    'function render(){' +
    'stats.textContent=items.length+" events";' +
    'stream.innerHTML=items.slice().reverse().map(function(e){' +
    'var active=(selected&&selected.sequence===e.sequence)?" active":"";' +
    'var err=(e.status==="Error")?"<div class=\"err\">"+esc(e.error||"Error")+"</div>":"";' +
    'return "<div class=\"row"+active+"\" data-seq=\""+e.sequence+"\"><div class=\"top\">"' +
    '+"<span class=\"cat "+esc(e.category)+"\">"+esc(e.category||"SYS")+"</span>"' +
    '+"<span class=\"name\">"+esc(e.name)+"</span>"' +
    '+"<span class=\"dur\">"+(e.durationMs||0)+" ms</span></div>"+err+"</div>";' +
    '}).join("");' +
    'var rows=stream.querySelectorAll(".row");' +
    'for(var i=0;i<rows.length;i++){(function(el){el.onclick=function(){' +
    'selected=items.find(function(x){return x.sequence===Number(el.dataset.seq);});showSelected();};})(rows[i]);}' +
    'showSelected();}' +
    'function poll(){fetch(eventsPath+"?since="+since).then(function(r){return r.json();}).then(function(j){' +
    'if(j.events&&j.events.length){items=items.concat(j.events);if(items.length>2000)items=items.slice(-2000);render();}' +
    'if(typeof j.lastSequence==="number")since=j.lastSequence;}).catch(function(){});}' +
    'document.getElementById("btnClear").onclick=function(){fetch(clearPath,{method:"POST"}).then(function(){' +
    'items=[];since=0;selected=null;render();});};' +
    'render();setInterval(poll,1000);poll();' +
    '})();';

  Result :=
    '<!DOCTYPE html><html lang="en"><head><meta charset="UTF-8"/>' +
    '<meta name="viewport" content="width=device-width,initial-scale=1"/>' +
    '<title>Dext Observability Hub</title>' +
    '<style>' +
    ':root{--bg:#0f1419;--panel:#1a2332;--line:#2a3548;--text:#e7ecf3;--muted:#8b9bb4;' +
    '--accent:#3d8bfd;--err:#f07178;--sql:#c3a6ff;--http:#5ccfe6}' +
    '*{box-sizing:border-box}body{margin:0;font:13px/1.45 system-ui,Segoe UI,sans-serif;' +
    'background:var(--bg);color:var(--text);display:grid;grid-template-rows:auto 1fr;height:100vh}' +
    'header{display:flex;align-items:center;gap:12px;padding:10px 16px;border-bottom:1px solid var(--line);background:var(--panel)}' +
    'header h1{font-size:15px;margin:0;font-weight:600}header .meta{color:var(--muted);margin-left:auto}' +
    'button{background:#243044;color:var(--text);border:1px solid var(--line);border-radius:6px;padding:6px 10px;cursor:pointer}' +
    'button:hover{border-color:var(--accent)}.layout{display:grid;grid-template-columns:1.2fr 1fr;min-height:0}' +
    '@media(max-width:960px){.layout{grid-template-columns:1fr}}' +
    'section{min-height:0;display:flex;flex-direction:column;border-right:1px solid var(--line)}' +
    'section h2{margin:0;padding:10px 14px;font-size:12px;letter-spacing:.04em;text-transform:uppercase;color:var(--muted);border-bottom:1px solid var(--line)}' +
    '.list{overflow:auto;flex:1}.row{padding:8px 14px;border-bottom:1px solid var(--line);cursor:pointer}' +
    '.row:hover,.row.active{background:#222c3d}.row .top{display:flex;gap:8px;align-items:baseline}' +
    '.cat{font-size:10px;font-weight:700;padding:1px 6px;border-radius:999px;background:#243044}' +
    '.cat.SQL{color:var(--sql)}.cat.HTTP{color:var(--http)}.cat.SYS{color:var(--muted)}' +
    '.name{font-weight:600}.dur{margin-left:auto;color:var(--muted)}.err{color:var(--err)}' +
    '.gantt{padding:8px 14px}.bar{position:relative;height:22px;margin:4px 0;background:#243044;border-radius:4px;overflow:hidden}' +
    '.bar>i{display:block;height:100%;background:linear-gradient(90deg,var(--accent),#6ea8fe);opacity:.85}' +
    '.bar span{position:absolute;left:8px;top:2px;font-size:11px;white-space:nowrap}' +
    'pre{margin:0;padding:12px 14px;overflow:auto;white-space:pre-wrap;word-break:break-word;color:#d7dee9;background:#121821;flex:1}' +
    '</style></head><body>' +
    '<header><h1>Dext Observability Hub</h1>' +
    '<button id="btnClear" type="button">Clear</button>' +
    '<div class="meta"><span id="stats">0 events</span> · live</div></header>' +
    '<div class="layout">' +
    '<section><h2>Live stream</h2><div class="list" id="stream"></div></section>' +
    '<section><h2>Trace / inspector</h2><div class="gantt" id="gantt"></div><pre id="inspector">Select an event</pre></section>' +
    '</div><script>' + Script + '</script></body></html>';
end;

procedure TObservabilityMiddleware.HandleDashboard(AContext: IHttpContext);
begin
  AContext.Response.StatusCode := 200;
  AContext.Response.SetContentType('text/html; charset=utf-8');
  AContext.Response.Write(GetDashboardHtml);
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
