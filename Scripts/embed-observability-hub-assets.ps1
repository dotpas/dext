<#
.SYNOPSIS
  Embeds Sources/Dashboard/shared/observability-hub.{css,js} into HubAssets.pas

.DESCRIPTION
  Minifies assets to single-line strings (Delphi string literals cannot span lines),
  chunks them into quoted Pascal concatenations, and rewrites HubAssets.pas including
  BuildObservabilityHubHtml.
#>
$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
Set-Location $Root

function Esc([string]$s) { return ($s -replace "'", "''") }

function Emit-Fn([string]$name, [string]$content) {
  if ($content.IndexOfAny([char[]]@(10, 13)) -ge 0) {
    throw "$name still contains newlines"
  }
  $chunk = 180
  $sb = New-Object System.Text.StringBuilder
  [void]$sb.AppendLine("function ${name}: string;")
  [void]$sb.AppendLine('begin')
  [void]$sb.AppendLine('  Result :=')
  for ($i = 0; $i -lt $content.Length; $i += $chunk) {
    $len = [Math]::Min($chunk, $content.Length - $i)
    $part = Esc $content.Substring($i, $len)
    if (($i + $chunk) -lt $content.Length) {
      [void]$sb.AppendLine("    '$part' +")
    } else {
      [void]$sb.AppendLine("    '$part';")
    }
  }
  [void]$sb.AppendLine('end;')
  return $sb.ToString()
}

$cssPath = 'Sources\Dashboard\shared\observability-hub.css'
$jsPath = 'Sources\Dashboard\shared\observability-hub.js'
$unitPath = 'Sources\Web\Dext.Web.Observability.HubAssets.pas'

$cssRaw = Get-Content -Raw -Encoding UTF8 $cssPath
$jsRaw = Get-Content -Raw -Encoding UTF8 $jsPath

$css = [regex]::Replace($cssRaw, '/\*[\s\S]*?\*/', '')
$css = [regex]::Replace($css, '\s+', ' ').Trim()

$js = [regex]::Replace($jsRaw, '/\*[\s\S]*?\*/', '')
$jsLines = $js.Replace("`r`n", "`n").Replace("`r", "`n").Split("`n")
$jsParts = foreach ($line in $jsLines) {
  $t = $line.Trim()
  if ($t.Length -eq 0) { continue }
  if ($t.StartsWith('//')) { continue }
  $t
}
$js = ($jsParts -join ' ')

$cssFn = Emit-Fn 'GetObservabilityHubCss' $css
$jsFn = Emit-Fn 'GetObservabilityHubJs' $js

$boot = @'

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
'@

$header = @'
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

'@

$out = $header + "`r`n" + $cssFn + "`r`n" + $jsFn + "`r`n" + $boot
[System.IO.File]::WriteAllText((Join-Path $Root $unitPath), $out, [System.Text.UTF8Encoding]::new($false))
Write-Host "Updated $unitPath ($((Get-Item $unitPath).Length) bytes)"
