/* S78 Observability Hub UI — Sidecar-compatible field aliases + Gantt + Copy */
(function (global) {
  'use strict';

  const ATTR_ALIASES = {
    sql: ['sql', 'db.statement', 'db.query', 'statement', 'SQL'],
    url: ['http.url', 'url', 'request.url', 'Path', 'path'],
    method: ['http.method', 'method', 'Method'],
    status: ['http.status_code', 'status', 'statusCode', 'StatusCode'],
    error: ['exception.message', 'error', 'error.message', 'otel.status_description'],
    stack: ['exception.stacktrace', 'stack', 'stackTrace', 'exceptionStack']
  };

  function attrMap(attrs) {
    const m = {};
    if (!attrs) return m;
    if (Array.isArray(attrs)) {
      attrs.forEach(function (a) {
        if (a && a.key != null) m[String(a.key)] = a.value;
      });
      return m;
    }
    if (typeof attrs === 'object') {
      Object.keys(attrs).forEach(function (k) { m[k] = attrs[k]; });
    }
    return m;
  }

  function pickAttr(attrs, aliases) {
    const m = attrMap(attrs);
    for (let i = 0; i < aliases.length; i++) {
      const k = aliases[i];
      if (m[k] != null && String(m[k]).length) return String(m[k]);
    }
    return '';
  }

  /** Normalize Hub poll events and Sidecar-like spans into one view model. */
  function normalize(item) {
    if (!item) return null;
    const data = item.data && typeof item.data === 'object' ? item.data : {};
    const attributes = item.attributes != null ? item.attributes : data;
    const view = {
      id: item.spanId || item.id || (item.sequence != null ? String(item.sequence) : ''),
      sequence: item.sequence,
      name: item.name || item.msg || '',
      category: item.category || '',
      timestamp: item.timestamp,
      durationMs: typeof item.durationMs === 'number' ? item.durationMs
        : (typeof item.duration_ms === 'number' ? item.duration_ms
          : (typeof item.duration === 'number' ? item.duration : 0)),
      status: item.status || item.lvl || '',
      error: item.error || '',
      traceId: item.traceId || item.trace_id || '',
      spanId: item.spanId || item.span_id || '',
      parentId: item.parentId || item.parent_id || '',
      data: data,
      attributes: attributes,
      headers: item.headers || data.headers || null,
      body: item.body || data.body || '',
      raw: item
    };
    if (!view.category) {
      if (pickAttr(attributes, ATTR_ALIASES.sql)) view.category = 'SQL';
      else if (pickAttr(attributes, ATTR_ALIASES.url) || pickAttr(attributes, ATTR_ALIASES.method)) view.category = 'HTTP';
      else view.category = 'SYS';
    }
    if (!view.error) view.error = pickAttr(attributes, ATTR_ALIASES.error);
    view.success = !(view.status === 'Error' || view.status === 'Failed' || !!view.error);
    view.sql = pickAttr(attributes, ATTR_ALIASES.sql);
    view.url = pickAttr(attributes, ATTR_ALIASES.url);
    view.method = pickAttr(attributes, ATTR_ALIASES.method) || 'GET';
    view.statusCode = pickAttr(attributes, ATTR_ALIASES.status);
    view.stack = pickAttr(attributes, ATTR_ALIASES.stack);
    return view;
  }

  function extractSql(item) {
    const v = item && item.sql != null ? item : normalize(item);
    return v ? String(v.sql || '') : '';
  }

  function extractUrl(item) {
    const v = item && item.url != null && item.attributes ? item : normalize(item);
    if (!v) return '';
    const u = v.url || '';
    if (u.indexOf('http') === 0) return u;
    if (u.charAt(0) === '/') return 'http://localhost' + u;
    return u;
  }

  function extractMethod(item) {
    const v = item && item.method != null && item.attributes ? item : normalize(item);
    return v ? String(v.method || 'GET') : 'GET';
  }

  function extractStatus(item) {
    const v = item && item.statusCode != null && item.attributes ? item : normalize(item);
    return v ? String(v.statusCode || '') : '';
  }

  function extractError(item) {
    const v = item && item.error != null && item.attributes ? item : normalize(item);
    return v ? String(v.error || '') : '';
  }

  function extractStack(item) {
    const v = item && item.stack != null && item.attributes ? item : normalize(item);
    return v ? String(v.stack || '') : '';
  }

  function esc(s) {
    return String(s == null ? '' : s)
      .replace(/\\/g, '\\\\')
      .replace(/"/g, '\\"');
  }

  function buildCurl(item) {
    const v = normalize(item);
    if (!v) return '';
    const method = v.method || 'GET';
    let url = v.url || '';
    if (!url) url = 'http://localhost/';
    else if (url.charAt(0) === '/') url = 'http://localhost' + url;
    const headers = v.headers || {};
    let out = 'curl -X ' + method + ' "' + esc(url) + '"';
    Object.keys(headers || {}).forEach(function (k) {
      out += ' \\\n  -H "' + esc(k) + ': ' + esc(headers[k]) + '"';
    });
    if (v.body) {
      out += ' \\\n  --data-raw "' + esc(v.body) + '"';
    }
    return out;
  }

  function parseTs(v) {
    if (v == null || v === '') return NaN;
    if (typeof v === 'number') return v;
    const t = Date.parse(String(v));
    return isNaN(t) ? NaN : t;
  }

  function durationMs(item) {
    const v = item && typeof item.durationMs === 'number' ? item : normalize(item);
    return v ? (v.durationMs || 0) : 0;
  }

  function depthMap(items) {
    const byId = {};
    items.forEach(function (it) {
      if (it && it.id) byId[it.id] = it;
    });
    const cache = {};
    function depth(it) {
      if (!it || !it.id) return 0;
      if (cache[it.id] != null) return cache[it.id];
      let d = 0;
      let p = it.parentId;
      const seen = {};
      while (p && byId[p] && !seen[p]) {
        seen[p] = true;
        d++;
        p = byId[p].parentId;
      }
      cache[it.id] = d;
      return d;
    }
    const out = {};
    items.forEach(function (it) {
      if (it && it.id) out[it.id] = depth(it);
    });
    return out;
  }

  function ganttLayout(items) {
    const list = (items || []).map(normalize).filter(Boolean);
    const starts = list.map(function (it) { return parseTs(it.timestamp); }).filter(function (t) { return !isNaN(t); });
    const ends = list.map(function (it) {
      const t0 = parseTs(it.timestamp);
      if (isNaN(t0)) return NaN;
      return t0 + Math.max(it.durationMs || 0, 1);
    }).filter(function (t) { return !isNaN(t); });
    const tMin = starts.length ? Math.min.apply(null, starts) : 0;
    const tMax = ends.length ? Math.max.apply(null, ends) : tMin + 1;
    const windowMs = Math.max(tMax - tMin, 1);
    const depths = depthMap(list);
    return {
      windowMs: windowMs,
      tMin: tMin,
      bars: list.map(function (it) {
        const t0 = parseTs(it.timestamp);
        const d = Math.max(it.durationMs || 0, 1);
        const left = isNaN(t0) ? 0 : ((t0 - tMin) / windowMs) * 100;
        const width = Math.min(100 - left, Math.max((d / windowMs) * 100, 0.8));
        return {
          item: it,
          left: left,
          width: width,
          depth: depths[it.id] || 0,
          label: (it.category || 'SYS') + ' · ' + (it.name || '') + ' · ' + d + 'ms'
        };
      })
    };
  }

  function copyText(text) {
    text = String(text == null ? '' : text);
    if (global.navigator && navigator.clipboard && navigator.clipboard.writeText) {
      return navigator.clipboard.writeText(text).then(function () { return true; }).catch(function () {
        return fallbackCopy(text);
      });
    }
    return Promise.resolve(fallbackCopy(text));
  }

  function fallbackCopy(text) {
    try {
      const ta = document.createElement('textarea');
      ta.value = text;
      ta.style.position = 'fixed';
      ta.style.left = '-9999px';
      document.body.appendChild(ta);
      ta.select();
      const ok = document.execCommand('copy');
      document.body.removeChild(ta);
      return ok;
    } catch (e) {
      return false;
    }
  }

  function toast(msg) {
    let el = document.getElementById('hub-toast');
    if (!el) {
      el = document.createElement('div');
      el.id = 'hub-toast';
      el.className = 'toast';
      document.body.appendChild(el);
    }
    el.textContent = msg;
    el.classList.add('show');
    setTimeout(function () { el.classList.remove('show'); }, 1400);
  }

  function bindCopyButtons(root) {
    (root || document).querySelectorAll('[data-copy]').forEach(function (btn) {
      btn.onclick = function (ev) {
        ev.stopPropagation();
        const id = btn.getAttribute('data-copy');
        const src = document.getElementById(id);
        const text = src ? (src.textContent || src.value || '') : '';
        copyText(text).then(function (ok) {
          toast(ok ? 'Copied' : 'Copy failed');
        });
      };
    });
  }

  function escapeHtml(s) {
    return String(s == null ? '' : s)
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;');
  }

  function renderInspectorHtml(item) {
    const v = normalize(item);
    if (!v) return '<p class="empty">Select a span</p>';
    const sql = v.sql;
    const url = extractUrl(v);
    const method = v.method || 'GET';
    const status = v.statusCode;
    const err = v.error;
    const stack = v.stack;
    const curl = buildCurl(v);
    const attrs = attrMap(v.attributes);
    const skip = {
      sql: 1, 'db.statement': 1, 'db.query': 1, statement: 1, SQL: 1,
      'http.url': 1, url: 1, Path: 1, path: 1,
      'http.method': 1, method: 1, Method: 1,
      'http.status_code': 1, statusCode: 1, StatusCode: 1,
      error: 1, stack: 1, exceptionStack: 1, headers: 1, body: 1, params: 1
    };
    const attrKeys = Object.keys(attrs).filter(function (k) { return !skip[k]; });
    let html = '';
    html += '<div class="insp-meta">';
    html += '<div><div class="insp-label">Name</div><div class="insp-val">' + escapeHtml(v.name) + '</div></div>';
    html += '<div><div class="insp-label">Category</div><div class="insp-val">' + escapeHtml(v.category) + '</div></div>';
    html += '<div><div class="insp-label">Duration</div><div class="insp-val">' + escapeHtml(String(v.durationMs || 0)) + ' ms</div></div>';
    html += '<div><div class="insp-label">Status</div><div class="insp-val ' + (!v.success ? 'err' : '') + '">' +
      escapeHtml(!v.success ? 'Error' : 'OK') + '</div></div>';
    html += '</div>';

    if (v.category === 'HTTP' || url) {
      html += '<div class="insp-section"><h3>HTTP <button type="button" class="btn-copy" data-copy="curl-box">Copy as cURL</button></h3>';
      html += '<div class="tag-row">';
      html += '<span class="tag"><strong>method</strong>' + escapeHtml(method) + '</span>';
      if (status) html += '<span class="tag"><strong>status</strong>' + escapeHtml(status) + '</span>';
      if (v.traceId) html += '<span class="tag"><strong>trace</strong>' + escapeHtml(v.traceId) + '</span>';
      html += '</div>';
      html += '<pre class="insp-code" style="margin-top:8px">' + escapeHtml(url) + '</pre>';
      html += '<pre class="insp-code" id="curl-box" style="margin-top:8px">' + escapeHtml(curl) + '</pre></div>';
    }

    if (v.category === 'SQL' || sql) {
      html += '<div class="insp-section"><h3>SQL <button type="button" class="btn-copy" data-copy="sql-box">Copy SQL</button></h3>';
      html += '<pre class="insp-code" id="sql-box">' + escapeHtml(sql || '(no statement)') + '</pre></div>';
    }

    if (err || stack) {
      html += '<div class="insp-section"><h3>Error</h3>';
      if (err) html += '<pre class="insp-code">' + escapeHtml(err) + '</pre>';
      if (stack) html += '<pre class="insp-code" style="margin-top:8px">' + escapeHtml(stack) + '</pre>';
      html += '</div>';
    }

    if (attrKeys.length) {
      html += '<div class="insp-section"><h3>Attributes</h3><div class="tag-row">';
      attrKeys.forEach(function (k) {
        html += '<span class="tag"><strong>' + escapeHtml(k) + '</strong>' + escapeHtml(String(attrs[k])) + '</span>';
      });
      html += '</div></div>';
    }

    html += '<div class="insp-section"><h3>Raw <button type="button" class="btn-copy" data-copy="raw-box">Copy JSON</button></h3>';
    html += '<pre class="insp-code" id="raw-box">' + escapeHtml(JSON.stringify(v.raw || item, null, 2)) + '</pre></div>';
    return html;
  }

  function renderGanttHtml(items) {
    const layout = ganttLayout(items);
    let html = '<div class="gantt-axis"><span>t0</span><span>' + Math.round(layout.windowMs) + ' ms window</span></div>';
    html += '<div class="gantt">';
    if (!layout.bars.length) {
      html += '<p class="empty">No spans yet</p>';
    } else {
      layout.bars.forEach(function (b) {
        const cat = (b.item.category || 'SYS');
        const err = !b.item.success;
        const pad = (b.depth || 0) * 12;
        html += '<div class="bar ' + escapeHtml(cat) + (err ? ' Error' : '') + '" style="margin-left:' + pad + 'px" title="' + escapeHtml(b.label) + '">';
        html += '<i style="left:' + b.left.toFixed(2) + '%;width:' + b.width.toFixed(2) + '%"></i>';
        html += '<span>' + escapeHtml(b.label) + '</span></div>';
      });
    }
    html += '</div>';
    return html;
  }

  global.DextObservabilityHub = {
    ATTR_ALIASES: ATTR_ALIASES,
    normalize: normalize,
    extractSql: extractSql,
    extractUrl: extractUrl,
    extractMethod: extractMethod,
    extractStatus: extractStatus,
    extractError: extractError,
    extractStack: extractStack,
    buildCurl: buildCurl,
    ganttLayout: ganttLayout,
    copyText: copyText,
    toast: toast,
    bindCopyButtons: bindCopyButtons,
    renderInspectorHtml: renderInspectorHtml,
    renderGanttHtml: renderGanttHtml,
    escapeHtml: escapeHtml,
    durationMs: durationMs
  };
})(typeof window !== 'undefined' ? window : globalThis);
