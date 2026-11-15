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
