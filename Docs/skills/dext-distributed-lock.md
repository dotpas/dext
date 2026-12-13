---
name: dext-distributed-lock
description: Use in-process distributed lock and cluster rate-limit doubles (Redis RedLock–shaped). Use for critical sections and multi-instance FixedWindow tests.
---

# Distributed lock & cluster rate limit

In-process doubles shaped like Redis RedLock / multi-instance rate limiting. Unit path only — swap to Redis when live.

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

Share one `TMemoryLockStore` across lock instances to simulate several nodes in-process. Handles expose `Key`, `Token`, `IsHeld`.

## Multi-instance rate limit

```pascal
uses Dext.Distributed.RateLimit;

Store := TSharedRateLimitStore.Create;
A := TMemoryClusterRateLimiter.Create(Store, 10, 1000);
B := TMemoryClusterRateLimiter.Create(Store, 10, 1000);
Res := A.TryAcquire('ip:1.2.3.4'); // Allowed / Remaining / Limit
```

Caps apply cluster-wide across limiters that share the store.

## Rules

- Edge FixedWindow on Gateway routes → skill `dext-api-features` / Book gateway-lite.
- Do not claim live Redis RedLock unless Cesar wires it.

## Refs

- Book `10-advanced/distributed-lock.md`
