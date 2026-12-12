# Async Timeout (S92)

Deadline on the fluent async builder. When the budget expires the linked token is cancelled and `EAsyncTimeoutException` is raised. Work that ignores the token may keep running in the background until it finishes.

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

For Polly-style pipelines that compose timeout with retry — including **`HardAbort`** so the caller returns immediately on expiry — use the [Resilience Pipeline (S32)](resilience.md) with `TTimeoutOptions`.

See [S92](../../Specs/S92-Async-Timeout.md).
