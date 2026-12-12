# Async WhenAll / WhenAny (S88)

Fork/join composition over `ITask` / `IAsyncTask`.

```pascal
uses Dext.Threading.Async;

T1 := TAsyncTask.Run(procedure begin DoA; end).Start;
T2 := TAsyncTask.Run(procedure begin DoB; end).Start;

All := TAsyncTask.WhenAll([T1, T2]);
TAsyncTask.WaitPumping(All);

Any := TAsyncTask.WhenAny([T1, T2]); // completes when the first finishes

Values := TAsyncTask.WhenAll<Integer>([
  function: Integer begin Result := 1; end,
  function: Integer begin Result := 2; end
]).Await; // TArray<Integer>
```

Empty `WhenAll([])` / `WhenAny([])` complete immediately. Typed `WhenAll<T>` aggregates function results into `TArray<T>` (sequential gather; untyped `WhenAll` stays parallel).

See [S88](../../Specs/S88-Async-WhenAll-WhenAny.md).
