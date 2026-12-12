# S80: Dext.Lambda — AWS Custom Runtime

**Status:** Implementing (deployable Hello + adapters)  
**Depends on:** S20 (HTTP), Hosting, Logging/Telemetry  
**Wave:** B  
**Branch:** `feature/dext-lambda`  
**See also:** [cloud-roadmap.md](../roadmap/cloud-roadmap.md), [Samples/Cloud/Lambda.Hello](../../Samples/Cloud/Lambda.Hello/README.md)

## Goal

Run **native Delphi/Dext binaries** on AWS Lambda via OS-only runtime `provided.al2023`, with DI-friendly handlers, logging, and per-invocation telemetry — without a managed language runtime.

## Scope

- Linux `bootstrap` polling the Lambda Runtime API — done (`THttpLambdaRuntimeClient`, `TLambdaRuntime.Run`)
- Adapters: API Gateway / Function URL — done (`TApiGatewayAdapter`)
- Adapters: SQS batch + partial failures — done (`TSqsAdapter`)
- Adapters: EventBridge — done (`TEventBridgeAdapter`)
- Sample Hello + package/deploy/RIE scripts — done (`Samples/Cloud/Lambda.Hello`, `Scripts/lambda/*`)
- `dext new lambda` / `dext publish lambda` — local MVP (`--dry-run` packages zip; live AWS still operator-gated)
- Azure Functions custom handler — deferred (phase 2)

## Non-goals

- Replacing Appercept / AWS SDK for Delphi service clients
- Emulating full ASP.NET Lambda hosting surface

## Acceptance

- [x] Invocation loop + handler + response/error posting (unit tests with in-memory runtime)
- [x] Function URL / HTTP API v2 event parse + proxy response JSON
- [x] SQS + EventBridge adapters with unit tests
- [x] Hello sample + zip/deploy/RIE scripts documented
- [x] Cold-start / memory narrative vs managed runtimes (Book)
- [x] Invocation spans via `TTracer` (`Lambda.Invoke`)
- [ ] Live AWS account smoke (operator runs `deploy-function.ps1` with a role)

## Units

| Unit / asset | Role |
|------|------|
| `Dext.Lambda.Runtime` | Runtime API client, context, `TLambdaRuntime.Run` |
| `Dext.Lambda.Events` | HTTP / SQS / EventBridge adapters |
| `Dext.Lambda` | Facade |
| `Samples/Cloud/Lambda.Hello` | Deployable `bootstrap` |
| `Scripts/lambda/*` | package, deploy, RIE |
