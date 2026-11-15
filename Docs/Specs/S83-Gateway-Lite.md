# S83: Gateway Lite (YARP-like)

**Status:** Draft  
**Depends on:** Web pipeline, S32, JWT/OIDC, Hubs (proxy later)  
**Wave:** B (sketch), E (v1)  
**See also:** [EVOLUTION_2026.md](../roadmap/EVOLUTION_2026.md)

## Goal

Thin in-process or standalone Dext process for composing Delphi microservices — not a Kong/APIM clone.

## Scope

- Path/host routing to REST and gRPC upstreams
- JWT validation at the edge + `traceId` propagation
- Per-route rate limit / resilience (reuse existing middleware)
- Simple response aggregation (BFF without GraphQL)
- Declarative config (`gateway.yaml` / Options)
- Hub/WebSocket proxy (phase 2)
- Telemetry into Observability Hub

## Non-goals

- Replacing Nginx/Traefik/Caddy at the cloud edge
- Full service mesh (Istio)

## Acceptance

- [ ] Two Dext APIs reachable through one gateway with shared JWT
- [ ] Per-route limits visible in Hub/metrics
