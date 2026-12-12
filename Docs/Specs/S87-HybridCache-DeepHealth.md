# S87: HybridCache & Deep Health Checks

**Status:** Implementing (MVP)  
**Depends on:** `ICacheStore`, Redis cache store, HealthChecks middleware  
**Wave:** B  
**See also:** [EVOLUTION_2026.md](../roadmap/EVOLUTION_2026.md) (parity gaps)

## Goal

Unify L1 (memory) + L2 (Redis/custom) behind one API (.NET 9 HybridCache style), and deepen readiness probes with Degraded status and built-in process/cache checks.

## Scope

- `IHybridCache` / `THybridCache` — GetOrCreate, TryGet, SetValue, Remove; L1+L2; stampede lock — done
- `AddHybridCache` DI / `Services.AddHybridCache` — done
- `THealthCheckResult.Degraded` — done
- Built-in `TProcessHealthCheck`, `TCacheHealthCheck` — done
- Tag-filtered ready checks — done (`TTaggedCacheReadyCheck`, `HasTag`)
- Stampede metrics / tag invalidation — done (`GetStampedeMetrics`, `InvalidateByTag`)

## Acceptance

- [x] GetOrCreate hits L1 on second call without re-running factory
- [x] L2 hit promotes into L1
- [x] Process + cache canary health checks
- [x] Tag invalidation removes associated keys
- [x] Tag-filtered ready check
- [x] Stampede / factory / hit metrics
