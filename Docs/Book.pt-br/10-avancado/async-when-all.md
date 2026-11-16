# Async WhenAll / WhenAny (S88)

Composição fork/join sobre `ITask` / `IAsyncTask`.

```pascal
uses Dext.Threading.Async;

T1 := TAsyncTask.Run(procedure begin DoA; end).Start;
T2 := TAsyncTask.Run(procedure begin DoB; end).Start;

All := TAsyncTask.WhenAll([T1, T2]);
TAsyncTask.WaitPumping(All);

Any := TAsyncTask.WhenAny([T1, T2]); // completa quando a primeira terminar
```

`WhenAll([])` / `WhenAny([])` vazios completam imediatamente. Agregação tipada de resultados está adiada.

Ver [S88](../../Specs/S88-Async-WhenAll-WhenAny.md).
