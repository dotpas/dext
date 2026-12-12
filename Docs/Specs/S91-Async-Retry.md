# S91: Async Retry

**Status:** Implementing  
**Depends on:** `Dext.Threading.Async` (`TAsyncBuilder<T>`, `TAsyncTask`)  
**Wave:** D (Metal / concurrency)

## Goal

Fluent retry for transient failures on async work — `.Retry(Count, DelayMs)` wraps the pipeline work without retrying cancellation.

## Scope (done)

- `TAsyncBuilder<T>.Retry(AMaxAttempts, ADelayMs = 0)` — done
- Sleep between attempts when `ADelayMs > 0` — done
- `EOperationCancelled` never retried — done

## Deferred

- Exponential / jitter backoff (use S32 resilience pipeline for that)
- Predicate-based `ShouldRetry`
- Deterministic test scheduler for delay

## Acceptance

- [x] Succeeds after transient failures within max attempts
- [x] Exhausts attempts and re-raises the last exception
- [x] Cancellation is not retried
