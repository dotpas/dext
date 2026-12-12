# Observability Hub (S78)

The Observability Hub is an in-app live view of HTTP and SQL telemetry. It sits on top of `TDiagnosticSource` and does not replace production OTLP/Seq export.

## Enable

```pascal
uses Dext.Web;

begin
  App.Builder
    .UseDextObservability  // DEBUG builds: on by default
    .MapGet('/', ...);
end.
```

Or with explicit options:

```pascal
var Options := TObservabilityHubOptions.Default;
Options.Enabled := True;
Options.Capacity := 4096;
Options.PathBase := '/_dext';

App.Builder.UseDextObservability(Options);
```

Open `http://localhost:<port>/_dext/dashboard`.

## What you get

| Surface | Path | Role |
| :--- | :--- | :--- |
| Hub UI | `GET /_dext/dashboard` | Live stream, time-relative Trace Gantt, Object Inspector |
| Shared assets | `GET /_dext/assets/observability-hub.css` / `.js` | Sidecar-aligned UI (embedded from `Sources/Dashboard/shared/`) |
| Events API | `GET /_dext/api/events?since=N` | JSON poll (`lastSequence` + `events`) |
| Clear | `POST /_dext/api/clear` | Reset the in-process ring |

The Object Inspector shows HTTP / SQL / Error / Attributes panels with **Copy as cURL**, **Copy SQL**, and **Copy JSON**. Field aliases match the Sidecar drawer (`sql` / `db.statement`, `http.url` / `Path`, stack keys, etc.). Pascal helpers live in `TObservabilityCopy` for the same rules.

## Cost model

- Producers already gate on `TDiagnosticSource.Instance.IsActive`.
- If you never call `UseDextObservability` (or `Enabled=False`), no observer is subscribed → near-zero overhead.
- When the hub is on, events are copied into a fixed ring (`TInProcessTelemetryBuffer`). That path allocates strings for the dashboard; it is a DEBUG/local tool, not the production hot path.

## `[Trace]` on business methods

Mark interface methods (or the type) and register with a Trace proxy:

```pascal
type
  {$M+}
  IOrderService = interface
    ['{...}']
    [Trace]
    function PlaceOrder(const AId: string): string;
  end;

// In ConfigureServices:
Services.AddTracedSingleton<IOrderService, TOrderService>;
```

Requires `uses Dext.Logging.Tracing.DI` (or `Dext`) so the `TDextServices` helper is in scope. Spans only fire when telemetry is active (e.g. after `UseDextObservability`). On exception the span status is `Error` and `data.stack` carries a symbolized stack when a MAP file is available.

## Relation to Sidecar

| Mode | How |
| :--- | :--- |
| In-app Hub (S78) | `App.UseDextObservability` → `/_dext/dashboard` |
| Out-of-process Sidecar | `DEXT_SIDECAR_ENABLED=true` → DextSidecar on `:3030` |
| Production APM | `AddOpenTelemetry` / Seq (S35) |

Use the Hub while developing; keep OTLP for deployed environments.
