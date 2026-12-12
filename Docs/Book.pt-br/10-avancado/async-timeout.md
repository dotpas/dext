# Async Timeout (S92)

Prazo no builder fluente async. Quando o orçamento expira, o token ligado é cancelado e `EAsyncTimeoutException` é lançada. Trabalho que ignora o token pode continuar em background até terminar.

```pascal
uses Dext.Threading.Async;

TAsyncTask.Run(
  procedure
  begin
    CallSlowService;
  end)
  .Timeout(500)
  .Await;
```

Para pipelines estilo Polly que compõem timeout com retry — incluindo **`HardAbort`** para o caller retornar na hora da expiração — use o [Pipeline de Resiliência (S32)](resiliencia.md) com `TTimeoutOptions`.

Ver [S92](../../Specs/S92-Async-Timeout.md).
