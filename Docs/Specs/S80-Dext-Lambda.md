# S80: Dext.Lambda — AWS Custom Runtime

**Status:** Implementing (MVP)  
**Depends on:** S20 (HTTP), Hosting, Logging/Telemetry  
**Wave:** B  
**See also:** [cloud-roadmap.md](../roadmap/cloud-roadmap.md)

## Goal

Run native Delphi/Dext binaries on AWS Lambda via OS-only runtime `provided.al2023`, with first-class DI, logging, and per-invocation telemetry.

## Scope

- Linux `bootstrap` polling the Lambda Runtime API — done (`THttpLambdaRuntimeClient`, `TLambdaRuntime.Run`)
- Adapters: API Gateway / Function URL → typed handler — done (`TApiGatewayAdapter`)
- `dext new lambda`, `dext publish lambda` — deferred
- Local test via AWS Runtime Interface Emulator — deferred; unit tests use `TInMemoryLambdaRuntimeClient`
- Azure Functions custom handler as phase 2 — deferred

## Non-goals

- Replacing Appercept / AWS SDK for Delphi service clients
- Emulating full ASP.NET Lambda hosting surface

## Acceptance

- [x] Invocation loop + handler + response/error posting (unit tests with in-memory runtime)
- [x] Function URL / HTTP API v2 event parse + proxy response JSON
- [ ] Hello Minimal API deploys to Lambda and responds over Function URL (deploy smoke)
- [ ] Cold-start / memory narrative vs managed runtimes
- [x] Invocation spans via `TTracer` (`Lambda.Invoke`)

## Units

| Unit | Role |
|------|------|
| `Dext.Lambda.Runtime` | Runtime API client, context, `TLambdaRuntime.Run` |
| `Dext.Lambda.Events` | API Gateway / Function URL adapter |
| `Dext.Lambda` | Facade |
