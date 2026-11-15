# AWS Lambda Custom Runtime (S80)

Run a native Delphi binary on Lambda with the `provided.al2023` runtime. The process is named `bootstrap` and polls the Runtime API until AWS freezes it between invocations.

## Handler loop

```pascal
uses Dext.Lambda;

begin
  TLambdaRuntime.Run(
    function(const Payload: string; const Ctx: TLambdaContext): string
    begin
      Result := '{"message":"hello","requestId":"' + Ctx.RequestId + '"}';
    end);
end.
```

`AWS_LAMBDA_RUNTIME_API` must be set (Lambda does this automatically). Local unit tests use `TInMemoryLambdaRuntimeClient` instead of HTTP.

## Function URL / HTTP API

```pascal
TLambdaRuntime.Run(
  TApiGatewayAdapter.WrapHttp(
    function(const Req: TApiGatewayRequest): string
    begin
      if Req.RawPath = '/health' then
        Result := TApiGatewayAdapter.Response(200, '{"ok":true}')
      else
        Result := TApiGatewayAdapter.Response(404, '{"error":"not found"}');
    end));
```

## Deploy notes

1. Compile for Linux 64-bit; name the executable `bootstrap`.
2. Zip with `bootstrap` at the package root (executable bit set).
3. Create the function with `--runtime provided.al2023`.
4. Prefer a Function URL for the first smoke test.

CLI templates (`dext new lambda`) and the Runtime Interface Emulator are still open.
