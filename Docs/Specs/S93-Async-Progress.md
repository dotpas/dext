# S93: Async Progress

**Status:** Implementing  
**Depends on:** `Dext.Threading.Async`, `Dext.Threading.Progress`  
**Wave:** D (Metal / concurrency)

## Goal

Granular progress reporting for fluent async work without coupling to UI controls.

## Scope (done)

- `IDextProgress<T>` + `TDextProgress.Create<T>` (optional main-thread queue) — done
- `TAsyncTask.RunWithProgress<TProgress, TResult>` — done

## Deferred

- Builder-chained `.WithProgress` after `Run`
- Percentage helpers / `IProgress<T>` RTL alias
- Cancellation of in-flight `TThread.Queue` progress callbacks

## Acceptance

- [x] Work can `Report` values through `IDextProgress<T>`
- [x] Sync and async (queued) handlers are supported
- [x] `Await` returns the work result
