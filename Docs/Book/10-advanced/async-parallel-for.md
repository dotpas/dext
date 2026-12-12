# Async Parallel For (S94)

Parallel loop over `[From, To)` on the fluent async API.

```pascal
uses Dext.Threading.Async;

TAsyncTask.&For(0, 1000)
  .Process(
    procedure(I: Integer)
    begin
      ProcessItem(I);
    end)
  .MaxDegreeOfParallelism(4)
  .Await;
```

`MaxDegreeOfParallelism(0)` (default) lets the builder pick a host-sensible DOP. `Start` returns an `IAsyncTask` so you can compose with `WaitPumping`. Pass `WithCancellation` for cooperative stop between indices.

For deterministic unit tests of delayed work, use `TTestScheduler` from `Dext.Threading.Async.Scheduler` (`Post` / `PostDelayed` / `AdvanceBy` / `RunUntilIdle`) — wire it through Resilience `TRetryOptions.Scheduler` when retries must not sleep wall-clock.

See [S94](../../Specs/S94-Async-Parallel-For.md).
