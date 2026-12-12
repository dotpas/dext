# S94: Async Parallel For

**Status:** Implementing  
**Depends on:** `Dext.Threading.Async`, `System.Threading.TParallel`  
**Wave:** D (Metal / concurrency)

## Goal

Fluent parallel loop over an integer range — `TAsyncTask.For(0, N).Process(...).Start|Await`.

## Scope (done)

- `TAsyncTask.&For(AFromInclusive, AToExclusive)` — done
- `TAsyncForBuilder.Process` / `WithCancellation` / `Start` / `Await` — done
- Empty range is a no-op — done

## Local wave

- `MaxDegreeOfParallelism` on `TAsyncForBuilder` (`1` = sequential) — done
- `Dext.Threading.Async.Scheduler` (`TTestScheduler` virtual clock) — done

## Deferred

- Chunk size controls
- Aggregating `For` with typed results
- Wire test scheduler into Retry/Timeout delays

## Acceptance

- [x] Every index in `[From, To)` is visited exactly once
- [x] Empty range does not invoke the body
- [x] Cooperative cancellation is checked between iterations
