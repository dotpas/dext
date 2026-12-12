# Distributed lock e doubles de rate-limit em cluster

Doubles in-process no formato Redis RedLock e rate-limit multi-instância. Use em testes unitários; troque por Redis no live.

## Distributed lock

```pascal
uses Dext.Distributed.Lock;

Lock := TMemoryDistributedLock.Create;
if Lock.TryAcquire('orders:42', 5000, Handle) then
try
  // seção crítica
finally
  Handle.Release;
end;
```

Compartilhe um `TMemoryLockStore` entre instâncias de lock para simular vários nós no mesmo processo. Handles expõem `Key`, `Token`, `IsHeld`.

## Rate-limit multi-instância

```pascal
uses Dext.Distributed.RateLimit;

Store := TSharedRateLimitStore.Create;
A := TMemoryClusterRateLimiter.Create(Store, 10, 1000);
B := TMemoryClusterRateLimiter.Create(Store, 10, 1000);
Res := A.TryAcquire('ip:1.2.3.4'); // Allowed / Remaining / Limit
```

Os caps valem cluster-wide entre limiters que compartilham o store. Para FixedWindow na borda do Gateway, ver [Gateway Lite](../04-recursos-api/gateway-lite.md) e [Rate Limiting](../04-recursos-api/rate-limiting.md).
