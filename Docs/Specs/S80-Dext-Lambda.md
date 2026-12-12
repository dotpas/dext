# S80: Dext.Lambda — AWS Custom Runtime

**Status:** Draft  
**Depends on:** S20 (HTTP), Hosting, Logging/Telemetry  
**Wave:** B  
**See also:** [cloud-roadmap.md](../roadmap/cloud-roadmap.md), [EVOLUTION_2026.md](../roadmap/EVOLUTION_2026.md)

## Goal

Run native Delphi/Dext binaries on AWS Lambda via OS-only runtime `provided.al2023`, with first-class DI, logging, and per-invocation telemetry.

## Scope

- Linux `bootstrap` polling the Lambda Runtime API
- Adapters: API Gateway / Function URL / SQS / EventBridge → typed handler or Minimal API bridge
- `dext new lambda`, `dext publish lambda` (zip and container image)
- Local test via AWS Runtime Interface Emulator
- Azure Functions custom handler as phase 2 (same handler model)

## Non-goals

- Replacing Appercept / AWS SDK for Delphi service clients
- Emulating full ASP.NET Lambda hosting surface

## Acceptance

- [ ] Hello Minimal API deploys to Lambda and responds over Function URL
- [ ] Cold-start and memory footprint documented vs managed runtimes narrative
- [ ] Invocation spans appear when Observability/OTLP enabled
