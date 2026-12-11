# S78: Observability Hub (Local APM)

**Status:** Draft  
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

## Non-goals

- Replacing Datadog/SigNoz in production (OTLP already covers export)
- Full UIA product surface in v1 of the Hub

## Acceptance

- [ ] Developer opens Hub and sees live HTTP + SQL spans for a request
- [ ] Closed observers add negligible overhead under load
- [ ] Documented one-liner enablement in the Book
