# Async Parallel For (S94)

Loop paralelo sobre `[From, To)` na API fluente async.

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

`MaxDegreeOfParallelism(0)` (padrão) deixa o builder escolher um DOP razoável para o host. `Start` devolve `IAsyncTask` para compor com `WaitPumping`. Passe `WithCancellation` para parada cooperativa entre índices.

Para testes determinísticos de trabalho atrasado, use `TTestScheduler` de `Dext.Threading.Async.Scheduler` (`Post` / `PostDelayed` / `AdvanceBy` / `RunUntilIdle`) — ligue via `TRetryOptions.Scheduler` da Resilience quando o retry não deve dormir wall-clock.

Ver [S94](../../Specs/S94-Async-Parallel-For.md).
