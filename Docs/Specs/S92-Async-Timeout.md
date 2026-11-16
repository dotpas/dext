# S92: Async Timeout

**Status:** Implementing  
**Depends on:** `Dext.Threading.Async` (`TAsyncBuilder<T>`, `TCancellationTokenSource`)  
**Wave:** D (Metal / concurrency)

## Goal

Fluent deadline on async work — `.Timeout(Ms)` cancels a linked token when the budget expires and raises `EAsyncTimeoutException`.

## Scope (done)

- `TAsyncBuilder<T>.Timeout(ATimeoutMs)` — done
- Race the work on the thread pool; raise `EAsyncTimeoutException` on expiry — done
- Caller cancellation still surfaces as `EOperationCancelled` — done

## Deferred

- Hard-abort of non-cooperative work (Delphi cannot kill a pool thread)
- Typed timeout result / `TryTimeout`
- Deterministic test scheduler

## Acceptance

- [x] Work that exceeds the budget raises `EAsyncTimeoutException`
- [x] Work that finishes in time returns normally
- [x] Linked parent cancellation is not reported as a timeout
