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
  .Await;
```

`Start` returns an `IAsyncTask` so you can compose with `WaitPumping`. Pass `WithCancellation` for cooperative stop between indices.

See [S94](../../Specs/S94-Async-Parallel-For.md).
