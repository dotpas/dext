# S83: Gateway Lite (YARP-like)

**Status:** Implementing (local extras)  
**Depends on:** Web pipeline, Rate Limiting (FixedWindow), Tracing, JWT  
**Wave:** B (sketch), E (v1)  
**See also:** [EVOLUTION_2026.md](../roadmap/EVOLUTION_2026.md)

## Goal

Thin in-process Dext middleware for composing Delphi microservices — not a Kong/APIM clone.

## Scope (shipped)

- Path/host routing to REST upstreams — done (`TGatewayMiddleware`)
- Pluggable upstream (`IGatewayUpstream`: HTTP + in-memory fake) — done
- Per-route FixedWindow rate limit — done
- `X-Trace-Id` propagate-or-create — done
- Fluent `UseGateway` / `TGatewayBuilder` — done
- Edge JWT via `RequireJwt` (shared secret / `TJwtOptions`, 401 + `User`) — done

## Deferred (v1)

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
- [x] Matched routes can require a shared JWT at the edge
- [ ] Per-route limits visible in Hub/metrics
