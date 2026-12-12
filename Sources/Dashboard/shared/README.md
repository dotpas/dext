# Shared Observability Hub assets (S78)

Canonical CSS/JS for the in-process Observability Hub UI.

| File | Role |
|------|------|
| `observability-hub.css` | Hub layout, Gantt bars, Object Inspector |
| `observability-hub.js` | Sidecar-compatible field aliases, time-relative Gantt, Copy as cURL/SQL |

The Hub middleware embeds these via `Dext.Web.Observability.HubAssets` and serves:

- `GET /_dext/assets/observability-hub.css`
- `GET /_dext/assets/observability-hub.js`

After editing the shared files, regenerate the Pascal embeds:

```powershell
pwsh Scripts/embed-observability-hub-assets.ps1
```

Sidecar (`main-assets/`) remains the out-of-process dashboard; Hub reuses the same inspector/copy semantics from this folder without pulling Sidecar CLI routes into user apps.
