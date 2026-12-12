# HybridCache e Deep Health

## HybridCache (L1 + L2)

```pascal
uses Dext.Web; // IHybridCache, AddHybridCache

Services.AddHybridCache; // L1 em memória
// ou
Services.AddHybridCache(TRedisCacheStore.Create('127.0.0.1', 6379));

var Cache: IHybridCache := ...;
Value := Cache.GetOrCreate('user:1',
  function: string
  begin
    Result := LoadUserJson;
  end, 60);
```

Caminho de miss: L1 → L2 → factory (protegida contra stampede) → write-through nas duas camadas. Hits em L2 sobem para L1.

## Tags e invalidação

Associe entradas a tags para invalidar um grupo inteiro sem enumerar chaves:

```pascal
Value := Cache.GetOrCreate('product:42',
  function: string
  begin
    Result := LoadProductJson(42);
  end,
  ['catalog', 'product'], 60);

Cache.SetValue('product:99', Payload, ['catalog'], 60);

Cache.InvalidateByTag('catalog'); // remove toda chave com a tag catalog
if Cache.HasTag('catalog') then
  // ainda há membros vivos
```

## Métricas de stampede

`GetOrCreate` serializa factories concorrentes para a mesma chave. Inspecione contadores com `GetStampedeMetrics` (`THybridCacheStampedeMetrics`: execuções da factory vs stampede evitado).

## Deep health

```pascal
Services.AddHealthChecks
  .AddCheck<TProcessHealthCheck>
  .AddCheck<TCacheHealthCheck>
  .Build;

App.UseHealthChecks; // /health, /health/live, /health/ready
```

- `/health/live` — processo no ar (sem checar dependências)
- `/health` e `/health/ready` — checks registrados; `Degraded` permanece HTTP 200; `Unhealthy` é 503
- `THealthCheckResult.Degraded('...')` para falhas suaves de dependência
- `TCacheHealthCheck` faz canary de `IHybridCache` quando injetado
