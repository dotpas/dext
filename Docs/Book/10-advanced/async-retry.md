# Async Retry (S91)

Transient-fault retry on the fluent async builder. Cancellation is never retried.

```pascal
uses Dext.Threading.Async;

Value := TAsyncTask.Run<Integer>(
  function: Integer
  begin
    Result := CallFlakyService;
  end)
  .Retry(3, 50) // up to 3 attempts, 50 ms between them
  .Await;
```

For Polly-style policies (predicate, exponential backoff, circuit breaker), use the [Resilience Pipeline (S32)](resilience.md).

See [S91](../../Specs/S91-Async-Retry.md).
