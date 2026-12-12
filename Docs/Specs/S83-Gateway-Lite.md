# S83: Gateway Lite (YARP-like)

**Status:** Implementing (MVP sketch)  
**Depends on:** Web pipeline, Rate Limiting (FixedWindow), Tracing  
**Wave:** B (sketch), E (v1)  
**See also:** [EVOLUTION_2026.md](../roadmap/EVOLUTION_2026.md)

## Goal

Thin in-process Dext middleware for composing Delphi microservices — not a Kong/APIM clone.

## Scope (sketch / done)

- Path/host routing to REST upstreams — done (`TGatewayMiddleware`)
- Pluggable upstream (`IGatewayUpstream`: HTTP + in-memory fake) — done
- Per-route FixedWindow rate limit — done
- `X-Trace-Id` propagate-or-create — done
- Fluent `UseGateway` / `TGatewayBuilder` — done

## Deferred (v1)

- JWT validation at the edge
- Response aggregation (BFF)
- Redis-backed per-route limits
- Declarative `gateway.yaml`
- Hub/WebSocket proxy
- Telemetry into Observability Hub
- gRPC upstream

## Non-goals

- Replacing Nginx/Traefik/Caddy at the cloud edge
- Full service mesh (Istio)

## Acceptance

- [x] Path prefix routes to an injectable upstream with remainder path
- [x] Unmatched paths fall through to `Next`
- [x] Per-route permit limit returns HTTP 429
- [x] Trace header propagated or generated
- [ ] Two Dext APIs reachable through one gateway with shared JWT
- [ ] Per-route limits visible in Hub/metrics
