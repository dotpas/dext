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

## Deferred

- Chunk size / degree-of-parallelism controls
- Aggregating `For` with typed results
- Deterministic test scheduler

## Acceptance

- [x] Every index in `[From, To)` is visited exactly once
- [x] Empty range does not invoke the body
- [x] Cooperative cancellation is checked between iterations
