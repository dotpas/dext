---
name: dext-hybrid-cache
description: Configure IHybridCache (L1+L2), tag invalidation, stampede metrics, and deep health checks. Use when caching expensive work or wiring /health ready probes.
---

# HybridCache & Deep Health

## Register

```pascal
uses Dext.Web; // IHybridCache, AddHybridCache

Services.AddHybridCache; // L1 memory
Services.AddHybridCache(TRedisCacheStore.Create('127.0.0.1', 6379)); // L1 + L2
```

## GetOrCreate

```pascal
var Cache: IHybridCache := ...;
Value := Cache.GetOrCreate('user:1',
  function: string
  begin
    Result := LoadUserJson;
  end, 60);
```

Miss path: L1 → L2 → factory (stampede-protected) → write-through both layers. L2 hits promote into L1.

## Tags

```pascal
Value := Cache.GetOrCreate('product:42',
  function: string
  begin
    Result := LoadProductJson(42);
  end,
  ['catalog', 'product'], 60);

Cache.SetValue('product:99', Payload, ['catalog'], 60);
Cache.InvalidateByTag('catalog');
if Cache.HasTag('catalog') then
  // still has live members
```

## Stampede metrics

```pascal
Metrics := Cache.GetStampedeMetrics; // factory runs vs stampede avoided
```

## Deep health

```pascal
Services.AddHealthChecks
  .AddCheck<TProcessHealthCheck>
  .AddCheck<TCacheHealthCheck>
  .Build;

App.UseHealthChecks; // /health, /health/live, /health/ready
```

- `/health/live` — process up only
- `/health` and `/health/ready` — registered checks; `Degraded` → HTTP 200; `Unhealthy` → 503
- `TCacheHealthCheck` canaries `IHybridCache` when injected

## Rules

- Do not invent a separate Redis-only cache API when `IHybridCache` already covers L1+L2.
- Pair response-body HTTP caching with `UseResponseCache` in skill `dext-api-features` — different concern.

## Refs

- Book `04-api-features/hybrid-cache.md`
