# Async Retry (S91)

Retry no builder fluente async. Cancelamento nunca é retentado.

```pascal
uses Dext.Threading.Async;

Value := TAsyncTask.Run<Integer>(
  function: Integer
  begin
    Result := CallFlakyService;
  end)
  .Retry(3, 50) // até 3 tentativas, 50 ms entre elas
  .Await;
```

Para políticas estilo Polly (predicado, backoff exponencial, **jitter**, circuit breaker e `IAsyncScheduler` / `TTestScheduler` em testes), use o [Pipeline de Resiliência (S32)](resiliencia.md) com `TRetryOptions`.

Ver [S91](../../Specs/S91-Async-Retry.md).
