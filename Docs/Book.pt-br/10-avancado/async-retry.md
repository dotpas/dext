# Async Retry (S91)

Retry de falhas transitórias no builder fluente de async. Cancelamento nunca é retentado.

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

Para políticas estilo Polly (predicado, backoff exponencial, circuit breaker), use o [Pipeline de Resiliência (S32)](resiliencia.md).

Veja [S91](../../Specs/S91-Async-Retry.md).
