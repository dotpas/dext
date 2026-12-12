# HybridCache & Deep Health

## HybridCache (L1 + L2)

```pascal
uses Dext.Web; // IHybridCache, AddHybridCache

Services.AddHybridCache; // L1 memory
// or
Services.AddHybridCache(TRedisCacheStore.Create('127.0.0.1', 6379));

var Cache: IHybridCache := ...;
Value := Cache.GetOrCreate('user:1',
  function: string
  begin
    Result := LoadUserJson;
  end, 60);
```

Miss path: L1 → L2 → factory (stampede-protected) → write-through both layers. L2 hits are promoted into L1.

## Tags and invalidation

Associate cache entries with tags so you can drop a whole group without enumerating keys:

```pascal
Value := Cache.GetOrCreate('product:42',
  function: string
  begin
    Result := LoadProductJson(42);
  end,
  ['catalog', 'product'], 60);

Cache.SetValue('product:99', Payload, ['catalog'], 60);

Cache.InvalidateByTag('catalog'); // removes every key tagged catalog
if Cache.HasTag('catalog') then
  // still has live members
```

## Stampede metrics

`GetOrCreate` serializes concurrent factories for the same key. Inspect counters with `GetStampedeMetrics` (`THybridCacheStampedeMetrics`: factory runs vs stampede avoided).

## Deep health

```pascal
Services.AddHealthChecks
  .AddCheck<TProcessHealthCheck>
  .AddCheck<TCacheHealthCheck>
  .Build;

App.UseHealthChecks; // /health, /health/live, /health/ready
```

- `/health/live` — process up (no dependency checks)
- `/health` and `/health/ready` — registered checks; overall `Degraded` stays HTTP 200; `Unhealthy` is 503
- `THealthCheckResult.Degraded('...')` for soft dependency failures
- `TCacheHealthCheck` canaries `IHybridCache` when injected
