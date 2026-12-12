---
name: dext-observability
description: Enable the in-app Observability Hub (S78), DiagnosticSource, and choose Hub vs Sidecar vs OTLP.
---

# Dext Observability Hub

Use this skill when the user wants live local APM inside the app (`/_dext/dashboard`), `UseDextObservability`, or to choose between Hub / Sidecar / OTLP.

## One-liner

```pascal
uses Dext.Web;

App.Builder.UseDextObservability;
// Open http://localhost:<port>/_dext/dashboard
```

`TObservabilityHubOptions.Default` sets `Enabled=True` only in DEBUG builds. In RELEASE, pass options with `Enabled := True` explicitly if needed.

```pascal
var Options := TObservabilityHubOptions.Default;
Options.Enabled := True;
Options.Capacity := 4096;
App.Builder.UseDextObservability(Options);
```

## Units

| Unit | Role |
|------|------|
| `Dext.Logging.Observability.Hub` | `TInProcessTelemetryBuffer`, options |
| `Dext.Web.Observability` | Middleware + `TObservabilityExtensions` |
| `Dext.Web.Observability.Copy` | `TObservabilityCopy` (`BuildCurl` / `ExtractSql`) |
| `Dext.Web.Observability.HubAssets` | Embedded CSS/JS from `Sources/Dashboard/shared/` |
| `Dext.Logging.Telemetry` | `TDiagnosticSource` producers/consumers |
| `Dext` / `Dext.Web` | Type aliases |

## Routes

- `GET /_dext/dashboard` — UI (Gantt + Object Inspector)
- `GET /_dext/assets/observability-hub.css` / `.js` — shared Hub assets
- `GET /_dext/api/events?since=N` — JSON poll
- `POST /_dext/api/clear` — reset ring

After editing shared CSS/JS, regenerate embeds with `pwsh Scripts/embed-observability-hub-assets.ps1`.

## Cost rules

- Do **not** subscribe observers in production hot paths unless requested.
- Producers already check `TDiagnosticSource.Instance.IsActive`.
- Hub off (`Enabled=False` or never called) ⇒ zero hub observers.

## Hub vs Sidecar vs OTLP

| Need | Use |
|------|-----|
| Develop in the same process | `UseDextObservability` |
| External desktop dashboard | Sidecar (`DEXT_SIDECAR_ENABLED=true`) |
| Production export | `AddOpenTelemetry` / `AddSeq` |

## `[Trace]` + DI

```pascal
uses Dext, Dext.Logging.Tracing.DI;

type
  {$M+}
  IOrderService = interface
    ['{...}']
    [Trace] // or [Trace('Orders.Place', 'APP')]
    function PlaceOrder(const AId: string): string;
  end;

Services.AddTracedSingleton<IOrderService, TOrderService>;
// Also: AddTracedScoped / AddTracedTransient
```

- Attribute is always compiled; runtime is gated by `TDiagnosticSource.IsActive`.
- On exception: span status `Error` + `data.stack` from `TStackTrace.Capture` (MAP symbols when available).
- Manual wrap: `TProxy.CreateInterfaceWithTarget<ISvc>(Target, TTraceInterceptor.Create)`.

## Do not

- Pull Sidecar Dashboard CLI/test routes into user apps.
- Call `TMetrics.Flush` on every UI poll (clears counters).
- Invent a second DiagnosticSource; subscribe the hub buffer instead.
