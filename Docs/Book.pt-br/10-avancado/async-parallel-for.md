# Async Parallel For (S94)

Loop paralelo sobre `[From, To)` na API fluente de async.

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

`Start` devolve um `IAsyncTask` para compor com `WaitPumping`. Use `WithCancellation` para parada cooperativa entre índices.

Veja [S94](../../Specs/S94-Async-Parallel-For.md).
