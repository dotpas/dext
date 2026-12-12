# S88: Async WhenAll / WhenAny

**Status:** Implementing  
**Depends on:** `Dext.Threading.Async` (`TAsyncTask`, `IAsyncTask`)  
**Wave:** D (Metal / concurrency)

## Goal

Fork/join composition for fluent async tasks — wait for all, or race until the first finishes.

## Scope (done)

- `TAsyncTask.WhenAll(array of ITask): IAsyncTask` — done
- `TAsyncTask.WhenAny(array of ITask): IAsyncTask` — done
- Empty input completes immediately — done

## Deferred

- Typed result aggregation (`WhenAll<T>`)
- Cancellation propagation across the set
- Deterministic test scheduler

## Acceptance

- [x] WhenAll waits until every child finishes
- [x] WhenAny completes when the first child finishes
- [x] Empty WhenAll returns a completed task
