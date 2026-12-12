{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{           Licensed under the Apache License, Version 2.0 (the "License"); }
{                                                                           }
{  Embedded Hub CSS/JS. Canonical sources: Sources/Dashboard/shared/        }
{  Regenerate: pwsh Scripts/embed-observability-hub-assets.ps1              }
{                                                                           }
{***************************************************************************}
unit Dext.Web.Observability.HubAssets;

interface

/// <summary>Shared Hub stylesheet (Sidecar-aligned).</summary>
function GetObservabilityHubCss: string;
/// <summary>Shared Hub script (Gantt, inspector, Copy helpers).</summary>
function GetObservabilityHubJs: string;
/// <summary>Dashboard HTML shell linking asset routes under PathBase.</summary>
function BuildObservabilityHubHtml(const ACssPath, AJsPath, AEventsPath, AClearPath: string): string;

implementation

uses
  System.SysUtils;

function GetObservabilityHubCss: string;
begin
  Result :=
    ':root{ --bg:#0f1419;--panel:#1a2332;--line:#2a3548;--text:#e7ecf3;--muted:#8b9bb4; --accent:#3d8bfd;--err:#f07178;--ok:#7fd962;--sql:#c3a6ff;--http:#5ccfe6;--sys:#8b9bb4 } *{box-si' +
    'zing:border-box} body{margin:0;font:13px/1.45 system-ui,Segoe UI,sans-serif;background:var(--bg);color:var(--text); display:grid;grid-template-rows:auto 1fr;height:100vh} header{di' +
    'splay:flex;align-items:center;gap:12px;padding:10px 16px;border-bottom:1px solid var(--line);background:var(--panel)} header h1{font-size:15px;margin:0;font-weight:600} header .met' +
    'a{color:var(--muted);margin-left:auto} button, .btn{background:#243044;color:var(--text);border:1px solid var(--line);border-radius:6px;padding:6px 10px;cursor:pointer} button:hove' +
    'r,.btn:hover{border-color:var(--accent)} .btn-copy{font-size:11px;padding:4px 8px} .layout{display:grid;grid-template-columns:1.15fr 1.1fr;min-height:0} @media(max-width:1100px){.l' +
    'ayout{grid-template-columns:1fr}} section{min-height:0;display:flex;flex-direction:column;border-right:1px solid var(--line)} section h2{margin:0;padding:10px 14px;font-size:12px;l' +
    'etter-spacing:.04em;text-transform:uppercase;color:var(--muted);border-bottom:1px solid var(--line)} .list{overflow:auto;flex:1} .row{padding:8px 14px;border-bottom:1px solid var(-' +
    '-line);cursor:pointer} .row:hover,.row.active{background:#222c3d} .row .top{display:flex;gap:8px;align-items:baseline} .cat{font-size:10px;font-weight:700;padding:1px 6px;border-ra' +
    'dius:999px;background:#243044} .cat.SQL{color:var(--sql)}.cat.HTTP{color:var(--http)}.cat.SYS{color:var(--sys)} .name{font-weight:600}.dur{margin-left:auto;color:var(--muted)}.err{' +
    'color:var(--err)} .right{display:flex;flex-direction:column;min-height:0;border-right:none} .gantt-wrap{border-bottom:1px solid var(--line);max-height:42%;overflow:auto} .gantt-axi' +
    's{display:flex;justify-content:space-between;padding:6px 14px;font-size:10px;color:var(--muted)} .gantt{padding:4px 14px 10px} .bar{position:relative;height:24px;margin:3px 0;backg' +
    'round:#1e2838;border-radius:4px;overflow:hidden} .bar>i{position:absolute;top:0;bottom:0;border-radius:3px;opacity:.9} .bar.HTTP>i{background:linear-gradient(90deg,#2a7ab8,var(--ht' +
    'tp))} .bar.SQL>i{background:linear-gradient(90deg,#6b4ea3,var(--sql))} .bar.SYS>i,.bar>i{background:linear-gradient(90deg,var(--accent),#6ea8fe)} .bar.Error>i{background:linear-gra' +
    'dient(90deg,#a33,#f07178)} .bar span{position:absolute;left:8px;top:3px;font-size:11px;white-space:nowrap;text-shadow:0 0 4px #000} .inspector{overflow:auto;flex:1;padding:12px 14p' +
    'x;background:#121821} .insp-meta{display:grid;grid-template-columns:1fr 1fr;gap:10px;margin-bottom:12px} .insp-label{font-size:10px;text-transform:uppercase;color:var(--muted);lett' +
    'er-spacing:.04em} .insp-val{font-weight:600;word-break:break-word} .insp-section{margin-top:14px} .insp-section h3{margin:0 0 8px;font-size:11px;text-transform:uppercase;color:var(' +
    '--muted);display:flex;justify-content:space-between;align-items:center} .insp-section pre,.insp-code{margin:0;padding:10px;background:#0c1017;border:1px solid var(--line);border-ra' +
    'dius:6px; white-space:pre-wrap;word-break:break-word;font:12px/1.4 ui-monospace,Consolas,monospace;color:#d7dee9} .tag-row{display:flex;flex-wrap:wrap;gap:6px} .tag{font-size:11px;' +
    'padding:3px 8px;border-radius:999px;background:#243044;border:1px solid var(--line)} .tag strong{color:var(--muted);margin-right:4px} .toast{position:fixed;bottom:16px;right:16px;b' +
    'ackground:#243044;border:1px solid var(--accent); padding:8px 12px;border-radius:8px;opacity:0;transition:opacity .2s;pointer-events:none} .toast.show{opacity:1} .empty{color:var(-' +
    '-muted);padding:8px}';
end;

function GetObservabilityHubJs: string;
begin
  Result :=
    '(function (global) { ''use strict''; const ATTR_ALIASES = { sql: [''sql'', ''db.statement'', ''db.query'', ''statement'', ''SQL''], url: [''http.url'', ''url'', ''request.url'', ''Path'', ''path''], met' +
    'hod: [''http.method'', ''method'', ''Method''], status: [''http.status_code'', ''status'', ''statusCode'', ''StatusCode''], error: [''exception.message'', ''error'', ''error.message'', ''otel.status_de' +
    'scription''], stack: [''exception.stacktrace'', ''stack'', ''stackTrace'', ''exceptionStack''] }; function attrMap(attrs) { const m = {}; if (!attrs) return m; if (Array.isArray(attrs)) { a' +
    'ttrs.forEach(function (a) { if (a && a.key != null) m[String(a.key)] = a.value; }); return m; } if (typeof attrs === ''object'') { Object.keys(attrs).forEach(function (k) { m[k] = at' +
    'trs[k]; }); } return m; } function pickAttr(attrs, aliases) { const m = attrMap(attrs); for (let i = 0; i < aliases.length; i++) { const k = aliases[i]; if (m[k] != null && String(' +
    'm[k]).length) return String(m[k]); } return ''''; } function normalize(item) { if (!item) return null; const data = item.data && typeof item.data === ''object'' ? item.data : {}; const' +
    ' attributes = item.attributes != null ? item.attributes : data; const view = { id: item.spanId || item.id || (item.sequence != null ? String(item.sequence) : ''''), sequence: item.se' +
    'quence, name: item.name || item.msg || '''', category: item.category || '''', timestamp: item.timestamp, durationMs: typeof item.durationMs === ''number'' ? item.durationMs : (typeof ite' +
    'm.duration_ms === ''number'' ? item.duration_ms : (typeof item.duration === ''number'' ? item.duration : 0)), status: item.status || item.lvl || '''', error: item.error || '''', traceId: i' +
    'tem.traceId || item.trace_id || '''', spanId: item.spanId || item.span_id || '''', parentId: item.parentId || item.parent_id || '''', data: data, attributes: attributes, headers: item.he' +
    'aders || data.headers || null, body: item.body || data.body || '''', raw: item }; if (!view.category) { if (pickAttr(attributes, ATTR_ALIASES.sql)) view.category = ''SQL''; else if (pi' +
    'ckAttr(attributes, ATTR_ALIASES.url) || pickAttr(attributes, ATTR_ALIASES.method)) view.category = ''HTTP''; else view.category = ''SYS''; } if (!view.error) view.error = pickAttr(attr' +
    'ibutes, ATTR_ALIASES.error); view.success = !(view.status === ''Error'' || view.status === ''Failed'' || !!view.error); view.sql = pickAttr(attributes, ATTR_ALIASES.sql); view.url = pi' +
    'ckAttr(attributes, ATTR_ALIASES.url); view.method = pickAttr(attributes, ATTR_ALIASES.method) || ''GET''; view.statusCode = pickAttr(attributes, ATTR_ALIASES.status); view.stack = pi' +
    'ckAttr(attributes, ATTR_ALIASES.stack); return view; } function extractSql(item) { const v = item && item.sql != null ? item : normalize(item); return v ? String(v.sql || '''') : '''';' +
    ' } function extractUrl(item) { const v = item && item.url != null && item.attributes ? item : normalize(item); if (!v) return ''''; const u = v.url || ''''; if (u.indexOf(''http'') === 0' +
    ') return u; if (u.charAt(0) === ''/'') return ''http://localhost'' + u; return u; } function extractMethod(item) { const v = item && item.method != null && item.attributes ? item : nor' +
    'malize(item); return v ? String(v.method || ''GET'') : ''GET''; } function extractStatus(item) { const v = item && item.statusCode != null && item.attributes ? item : normalize(item); ' +
    'return v ? String(v.statusCode || '''') : ''''; } function extractError(item) { const v = item && item.error != null && item.attributes ? item : normalize(item); return v ? String(v.er' +
    'ror || '''') : ''''; } function extractStack(item) { const v = item && item.stack != null && item.attributes ? item : normalize(item); return v ? String(v.stack || '''') : ''''; } function' +
    ' esc(s) { return String(s == null ? '''' : s) .replace(/\\/g, ''\\\\'') .replace(/"/g, ''\\"''); } function buildCurl(item) { const v = normalize(item); if (!v) return ''''; const method =' +
    ' v.method || ''GET''; let url = v.url || ''''; if (!url) url = ''http://localhost/''; else if (url.charAt(0) === ''/'') url = ''http://localhost'' + url; const headers = v.headers || {}; let' +
    ' out = ''curl -X '' + method + '' "'' + esc(url) + ''"''; Object.keys(headers || {}).forEach(function (k) { out += '' \\\n  -H "'' + esc(k) + '': '' + esc(headers[k]) + ''"''; }); if (v.body) ' +
    '{ out += '' \\\n  --data-raw "'' + esc(v.body) + ''"''; } return out; } function parseTs(v) { if (v == null || v === '''') return NaN; if (typeof v === ''number'') return v; const t = Date' +
    '.parse(String(v)); return isNaN(t) ? NaN : t; } function durationMs(item) { const v = item && typeof item.durationMs === ''number'' ? item : normalize(item); return v ? (v.durationMs' +
    ' || 0) : 0; } function depthMap(items) { const byId = {}; items.forEach(function (it) { if (it && it.id) byId[it.id] = it; }); const cache = {}; function depth(it) { if (!it || !it' +
    '.id) return 0; if (cache[it.id] != null) return cache[it.id]; let d = 0; let p = it.parentId; const seen = {}; while (p && byId[p] && !seen[p]) { seen[p] = true; d++; p = byId[p].p' +
    'arentId; } cache[it.id] = d; return d; } const out = {}; items.forEach(function (it) { if (it && it.id) out[it.id] = depth(it); }); return out; } function ganttLayout(items) { cons' +
    't list = (items || []).map(normalize).filter(Boolean); const starts = list.map(function (it) { return parseTs(it.timestamp); }).filter(function (t) { return !isNaN(t); }); const en' +
    'ds = list.map(function (it) { const t0 = parseTs(it.timestamp); if (isNaN(t0)) return NaN; return t0 + Math.max(it.durationMs || 0, 1); }).filter(function (t) { return !isNaN(t); }' +
    '); const tMin = starts.length ? Math.min.apply(null, starts) : 0; const tMax = ends.length ? Math.max.apply(null, ends) : tMin + 1; const windowMs = Math.max(tMax - tMin, 1); const' +
    ' depths = depthMap(list); return { windowMs: windowMs, tMin: tMin, bars: list.map(function (it) { const t0 = parseTs(it.timestamp); const d = Math.max(it.durationMs || 0, 1); const' +
    ' left = isNaN(t0) ? 0 : ((t0 - tMin) / windowMs) * 100; const width = Math.min(100 - left, Math.max((d / windowMs) * 100, 0.8)); return { item: it, left: left, width: width, depth:' +
    ' depths[it.id] || 0, label: (it.category || ''SYS'') + '' · '' + (it.name || '''') + '' · '' + d + ''ms'' }; }) }; } function copyText(text) { text = String(text == null ? '''' : text); if (gl' +
    'obal.navigator && navigator.clipboard && navigator.clipboard.writeText) { return navigator.clipboard.writeText(text).then(function () { return true; }).catch(function () { return f' +
    'allbackCopy(text); }); } return Promise.resolve(fallbackCopy(text)); } function fallbackCopy(text) { try { const ta = document.createElement(''textarea''); ta.value = text; ta.style.' +
    'position = ''fixed''; ta.style.left = ''-9999px''; document.body.appendChild(ta); ta.select(); const ok = document.execCommand(''copy''); document.body.removeChild(ta); return ok; } catc' +
    'h (e) { return false; } } function toast(msg) { let el = document.getElementById(''hub-toast''); if (!el) { el = document.createElement(''div''); el.id = ''hub-toast''; el.className = ''t' +
    'oast''; document.body.appendChild(el); } el.textContent = msg; el.classList.add(''show''); setTimeout(function () { el.classList.remove(''show''); }, 1400); } function bindCopyButtons(r' +
    'oot) { (root || document).querySelectorAll(''[data-copy]'').forEach(function (btn) { btn.onclick = function (ev) { ev.stopPropagation(); const id = btn.getAttribute(''data-copy''); con' +
    'st src = document.getElementById(id); const text = src ? (src.textContent || src.value || '''') : ''''; copyText(text).then(function (ok) { toast(ok ? ''Copied'' : ''Copy failed''); }); };' +
    ' }); } function escapeHtml(s) { return String(s == null ? '''' : s) .replace(/&/g, ''&amp;'') .replace(/</g, ''&lt;'') .replace(/>/g, ''&gt;'') .replace(/"/g, ''&quot;''); } function renderI' +
    'nspectorHtml(item) { const v = normalize(item); if (!v) return ''<p class="empty">Select a span</p>''; const sql = v.sql; const url = extractUrl(v); const method = v.method || ''GET'';' +
    ' const status = v.statusCode; const err = v.error; const stack = v.stack; const curl = buildCurl(v); const attrs = attrMap(v.attributes); const skip = { sql: 1, ''db.statement'': 1, ' +
    '''db.query'': 1, statement: 1, SQL: 1, ''http.url'': 1, url: 1, Path: 1, path: 1, ''http.method'': 1, method: 1, Method: 1, ''http.status_code'': 1, statusCode: 1, StatusCode: 1, error: 1,' +
    ' stack: 1, exceptionStack: 1, headers: 1, body: 1, params: 1 }; const attrKeys = Object.keys(attrs).filter(function (k) { return !skip[k]; }); let html = ''''; html += ''<div class="i' +
    'nsp-meta">''; html += ''<div><div class="insp-label">Name</div><div class="insp-val">'' + escapeHtml(v.name) + ''</div></div>''; html += ''<div><div class="insp-label">Category</div><div' +
    ' class="insp-val">'' + escapeHtml(v.category) + ''</div></div>''; html += ''<div><div class="insp-label">Duration</div><div class="insp-val">'' + escapeHtml(String(v.durationMs || 0)) +' +
    ' '' ms</div></div>''; html += ''<div><div class="insp-label">Status</div><div class="insp-val '' + (!v.success ? ''err'' : '''') + ''">'' + escapeHtml(!v.success ? ''Error'' : ''OK'') + ''</div><' +
    '/div>''; html += ''</div>''; if (v.category === ''HTTP'' || url) { html += ''<div class="insp-section"><h3>HTTP <button type="button" class="btn-copy" data-copy="curl-box">Copy as cURL</' +
    'button></h3>''; html += ''<div class="tag-row">''; html += ''<span class="tag"><strong>method</strong>'' + escapeHtml(method) + ''</span>''; if (status) html += ''<span class="tag"><strong' +
    '>status</strong>'' + escapeHtml(status) + ''</span>''; if (v.traceId) html += ''<span class="tag"><strong>trace</strong>'' + escapeHtml(v.traceId) + ''</span>''; html += ''</div>''; html +=' +
    ' ''<pre class="insp-code" style="margin-top:8px">'' + escapeHtml(url) + ''</pre>''; html += ''<pre class="insp-code" id="curl-box" style="margin-top:8px">'' + escapeHtml(curl) + ''</pre><' +
    '/div>''; } if (v.category === ''SQL'' || sql) { html += ''<div class="insp-section"><h3>SQL <button type="button" class="btn-copy" data-copy="sql-box">Copy SQL</button></h3>''; html += ' +
    '''<pre class="insp-code" id="sql-box">'' + escapeHtml(sql || ''(no statement)'') + ''</pre></div>''; } if (err || stack) { html += ''<div class="insp-section"><h3>Error</h3>''; if (err) ht' +
    'ml += ''<pre class="insp-code">'' + escapeHtml(err) + ''</pre>''; if (stack) html += ''<pre class="insp-code" style="margin-top:8px">'' + escapeHtml(stack) + ''</pre>''; html += ''</div>''; ' +
    '} if (attrKeys.length) { html += ''<div class="insp-section"><h3>Attributes</h3><div class="tag-row">''; attrKeys.forEach(function (k) { html += ''<span class="tag"><strong>'' + escape' +
    'Html(k) + ''</strong>'' + escapeHtml(String(attrs[k])) + ''</span>''; }); html += ''</div></div>''; } html += ''<div class="insp-section"><h3>Raw <button type="button" class="btn-copy" da' +
    'ta-copy="raw-box">Copy JSON</button></h3>''; html += ''<pre class="insp-code" id="raw-box">'' + escapeHtml(JSON.stringify(v.raw || item, null, 2)) + ''</pre></div>''; return html; } fun' +
    'ction renderGanttHtml(items) { const layout = ganttLayout(items); let html = ''<div class="gantt-axis"><span>t0</span><span>'' + Math.round(layout.windowMs) + '' ms window</span></div' +
    '>''; html += ''<div class="gantt">''; if (!layout.bars.length) { html += ''<p class="empty">No spans yet</p>''; } else { layout.bars.forEach(function (b) { const cat = (b.item.category ' +
    '|| ''SYS''); const err = !b.item.success; const pad = (b.depth || 0) * 12; html += ''<div class="bar '' + escapeHtml(cat) + (err ? '' Error'' : '''') + ''" style="margin-left:'' + pad + ''px"' +
    ' title="'' + escapeHtml(b.label) + ''">''; html += ''<i style="left:'' + b.left.toFixed(2) + ''%;width:'' + b.width.toFixed(2) + ''%"></i>''; html += ''<span>'' + escapeHtml(b.label) + ''</spa' +
    'n></div>''; }); } html += ''</div>''; return html; } global.DextObservabilityHub = { ATTR_ALIASES: ATTR_ALIASES, normalize: normalize, extractSql: extractSql, extractUrl: extractUrl, ' +
    'extractMethod: extractMethod, extractStatus: extractStatus, extractError: extractError, extractStack: extractStack, buildCurl: buildCurl, ganttLayout: ganttLayout, copyText: copyTe' +
    'xt, toast: toast, bindCopyButtons: bindCopyButtons, renderInspectorHtml: renderInspectorHtml, renderGanttHtml: renderGanttHtml, escapeHtml: escapeHtml, durationMs: durationMs }; })' +
    '(typeof window !== ''undefined'' ? window : globalThis);';
end;


function BuildObservabilityHubHtml(const ACssPath, AJsPath, AEventsPath, AClearPath: string): string;
var
  Boot: string;
begin
  Boot :=
    '(function(){' +
    'var H=window.DextObservabilityHub;if(!H){document.body.innerHTML="<p>Hub assets failed to load</p>";return;}' +
    'var eventsPath=' + QuotedStr(AEventsPath) + ';' +
    'var clearPath=' + QuotedStr(AClearPath) + ';' +
    'var since=0,items=[],selected=null;' +
    'var stream=document.getElementById("stream");' +
    'var gantt=document.getElementById("gantt");' +
    'var inspector=document.getElementById("inspector");' +
    'var stats=document.getElementById("stats");' +
    'function showSelected(){' +
    'if(!selected){inspector.innerHTML="<p class=\"empty\">Select an event</p>";gantt.innerHTML=H.renderGanttHtml([]);return;}' +
    'var related=items.filter(function(e){return selected.traceId&&e.traceId===selected.traceId;});' +
    'if(!related.length)related=[selected];' +
    'gantt.innerHTML=H.renderGanttHtml(related);' +
    'inspector.innerHTML=H.renderInspectorHtml(selected);' +
    'H.bindCopyButtons(inspector);}' +
    'function render(){' +
    'stats.textContent=items.length+" events";' +
    'stream.innerHTML=items.slice().reverse().map(function(e){' +
    'var v=H.normalize(e);' +
    'var active=(selected&&selected.sequence===e.sequence)?" active":"";' +
    'var err=!v.success?"<div class=\"err\">"+H.escapeHtml(v.error||"Error")+"</div>":"";' +
    'return "<div class=\"row"+active+"\" data-seq=\""+e.sequence+"\"><div class=\"top\">"' +
    '+"<span class=\"cat "+H.escapeHtml(v.category)+"\">"+H.escapeHtml(v.category||"SYS")+"</span>"' +
    '+"<span class=\"name\">"+H.escapeHtml(v.name)+"</span>"' +
    '+"<span class=\"dur\">"+(v.durationMs||0)+" ms</span></div>"+err+"</div>";' +
    '}).join("");' +
    'var rows=stream.querySelectorAll(".row");' +
    'for(var i=0;i<rows.length;i++){(function(el){el.onclick=function(){' +
    'selected=items.find(function(x){return x.sequence===Number(el.dataset.seq);});render();};})(rows[i]);}' +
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
    '<link rel="stylesheet" href="' + ACssPath + '"/>' +
    '</head><body>' +
    '<header><h1>Dext Observability Hub</h1>' +
    '<button id="btnClear" type="button">Clear</button>' +
    '<div class="meta"><span id="stats">0 events</span> · live</div></header>' +
    '<div class="layout">' +
    '<section><h2>Live stream</h2><div class="list" id="stream"></div></section>' +
    '<div class="right">' +
    '<div class="gantt-wrap"><h2 style="margin:0;padding:10px 14px;font-size:12px;letter-spacing:.04em;text-transform:uppercase;color:var(--muted);border-bottom:1px solid var(--line)">Trace Gantt</h2><div id="gantt"></div></div>' +
    '<div class="inspector" id="inspector"><p class="empty">Select an event</p></div>' +
    '</div></div>' +
    '<script src="' + AJsPath + '"></script>' +
    '<script>' + Boot + '</script></body></html>';
end;

end.