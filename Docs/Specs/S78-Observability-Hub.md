# S78: Observability Hub (Local APM)

**Status:** Implementing (MVP + Trace/stack)  
**Depends on:** S03, S24, S25, S27, S35, S77  
**Wave:** A  
**See also:** [EVOLUTION_2026.md](../roadmap/EVOLUTION_2026.md)

## Goal

Ship a built-in local observability experience (CodeSite Pro / Datadog-like) on top of existing `TDiagnosticSource`, Sidecar sinks, and Dashboard assets.

## Scope

- UI at `/_dext/dashboard`: Live Stream, Trace Gantt, Object Inspector, SQL/HTTP profiler
- `App.UseDextObservability` — DEBUG on by default; near-zero cost when no observers
- Optional out-of-process sidecar; OTLP remains production path (S35)
- `[Trace]` / DI interceptor for business methods (DEBUG only)
- Copy as cURL / Copy as SQL; stack frames when symbols available

## Implemented (MVP)

| Piece | Location |
| :--- | :--- |
| Ring buffer | `Dext.Logging.Observability.Hub` (`TInProcessTelemetryBuffer`) |
| Middleware + one-liner | `Dext.Web.Observability` → `UseDextObservability` |
| UI + poll API | `GET /_dext/dashboard`, `GET /_dext/api/events`, `POST /_dext/api/clear` |
| Aliases | `Dext.pas`, `Dext.Web.pas` |
| Tests | `Tests/Web/Dext.Web.Observability.Tests` (+ Trace interceptor tests) |
| Book | `Docs/Book/14-observability/observability-hub.md` |
| `[Trace]` | `TraceAttribute` + `TTraceInterceptor` + `AddTracedSingleton/Scoped/Transient` |
| Stack on error | `data.stack` / `data.exceptionStack` via `TStackTrace.Capture` when MAP available |

Still open: richer Sidecar asset reuse / full Gantt polish.

## Non-goals

- Replacing Datadog/SigNoz in production (OTLP already covers export)
- Full UIA product surface in v1 of the Hub

## Acceptance

- [x] Developer opens Hub and sees live HTTP + SQL spans for a request (via DiagnosticSource producers)
- [x] Closed observers add negligible overhead under load (`IsActive` gate; hub off = no subscribe)
- [x] Documented one-liner enablement in the Book
- [x] `[Trace]` / DI interceptor (`AddTraced*` + `TTraceInterceptor`; cost gated by `IsActive`)
- [x] Stack frames when symbols available (attached on traced exceptions; Hub inspector shows `# Stack`)
