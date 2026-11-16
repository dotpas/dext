# Async WhenAll / WhenAny (S88)

Fork/join composition over `ITask` / `IAsyncTask`.

```pascal
uses Dext.Threading.Async;

T1 := TAsyncTask.Run(procedure begin DoA; end).Start;
T2 := TAsyncTask.Run(procedure begin DoB; end).Start;

All := TAsyncTask.WhenAll([T1, T2]);
TAsyncTask.WaitPumping(All);

Any := TAsyncTask.WhenAny([T1, T2]); // completes when the first finishes
```

Empty `WhenAll([])` / `WhenAny([])` complete immediately. Typed result aggregation is deferred.

See [S88](../../Specs/S88-Async-WhenAll-WhenAny.md).
