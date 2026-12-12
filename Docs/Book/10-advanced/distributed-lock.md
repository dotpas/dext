# Distributed lock & cluster rate-limit doubles

In-process doubles shaped like Redis RedLock and multi-instance rate limiting. Use them in unit tests; swap to Redis when live.

## Distributed lock

```pascal
uses Dext.Distributed.Lock;

Lock := TMemoryDistributedLock.Create;
if Lock.TryAcquire('orders:42', 5000, Handle) then
try
  // critical section
finally
  Handle.Release;
end;
```

Share one `TMemoryLockStore` across lock instances to simulate several nodes in the same process. Handles expose `Key`, `Token`, `IsHeld`.

## Multi-instance rate limit

```pascal
uses Dext.Distributed.RateLimit;

Store := TSharedRateLimitStore.Create;
A := TMemoryClusterRateLimiter.Create(Store, 10, 1000);
B := TMemoryClusterRateLimiter.Create(Store, 10, 1000);
Res := A.TryAcquire('ip:1.2.3.4'); // Allowed / Remaining / Limit
```

Caps apply cluster-wide across limiter instances that share the store. For edge FixedWindow on Gateway routes, see [Gateway Lite](../04-api-features/gateway-lite.md) and [Rate Limiting](../04-api-features/rate-limiting.md).
