# S88: Async WhenAll / WhenAny

**Status:** Done (local wave #7)  
**Depends on:** `Dext.Threading.Async` (`TAsyncTask`, `IAsyncTask`)  
**Wave:** D (Metal / concurrency)

## Goal

Fork/join composition for fluent async tasks — wait for all, or race until the first finishes.

## Scope (done)

- `TAsyncTask.WhenAll(array of ITask): IAsyncTask` — done
- `TAsyncTask.WhenAny(array of ITask): IAsyncTask` — done
- Empty input completes immediately — done
- Typed result aggregation `WhenAll<T>(array of TFunc<T>): TAsyncBuilder<TArray<T>>` — done (sequential gather; untyped `WhenAll` remains parallel)

## Deferred

- Parallel gather inside `WhenAll<T>` (Delphi generic/local-proc + `TArray<T>` thread-safety limits)
- Cancellation propagation across the set
- Deterministic test scheduler
- ParallelFor degree-of-parallelism / test-scheduler (local-wave backlog)

## Acceptance

- [x] WhenAll waits until every child finishes
- [x] WhenAny completes when the first child finishes
- [x] Empty WhenAll returns a completed task
- [x] `WhenAll<T>` aggregates parallel function results into `TArray<T>`
