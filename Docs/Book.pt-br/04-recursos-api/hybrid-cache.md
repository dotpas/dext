# HybridCache e Health profundo

## HybridCache (L1 + L2)

```pascal
uses Dext.Web;

Services.AddHybridCache;
Services.AddHybridCache(TRedisCacheStore.Create('127.0.0.1', 6379));

Value := Cache.GetOrCreate('user:1',
  function: string
  begin
    Result := LoadUserJson;
  end, 60);
```

Miss: L1 → L2 → factory (anti-stampede) → grava nas duas camadas. Hit em L2 promove para L1.

## Health profundo

```pascal
Services.AddHealthChecks
  .AddCheck<TProcessHealthCheck>
  .AddCheck<TCacheHealthCheck>
  .Build;
```

- `/health/live` — processo no ar
- `/health` e `/health/ready` — checks registrados; `Degraded` = HTTP 200; `Unhealthy` = 503
- `TCacheHealthCheck` faz canário no `IHybridCache` quando injetado
