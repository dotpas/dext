# AWS Lambda Custom Runtime (S80)

Run a **native Delphi binary** on Lambda with the `provided.al2023` runtime. The process is named `bootstrap` and polls the Runtime API until AWS freezes it between invocations.

## Why native Delphi on Lambda

Managed runtimes pay for a JVM, CLR, or Node isolate on every cold start. A Delphi Linux64 `bootstrap` is one ELF: load the image, run `initialization`, enter the poll loop. Memory stays close to what your units allocate — typically far below common managed defaults for the same “hello HTTP” shape. That is the product story: **FaaS without renting another runtime**.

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

`AWS_LAMBDA_RUNTIME_API` is set by Lambda. Unit tests use `TInMemoryLambdaRuntimeClient`.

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

## SQS and EventBridge

```pascal
TLambdaRuntime.Run(TSqsAdapter.Wrap(
  function(const Msg: TSqsMessage; const Ctx: TLambdaContext): Boolean
  begin
    Process(Msg.Body);
    Result := True; // False → batchItemFailures for Msg.MessageId
  end));

TLambdaRuntime.Run(TEventBridgeAdapter.Wrap(
  function(const Ev: TEventBridgeEvent; const Ctx: TLambdaContext): string
  begin
    Result := '{}';
  end));
```

## Deploy (native path)

1. Compile **Linux 64-bit**; output executable named `bootstrap`.
2. `Scripts/lambda/package-bootstrap.ps1` → zip with `bootstrap` at the root (`chmod +x` on Linux/WSL).
3. `Scripts/lambda/deploy-function.ps1` with an execution role (`DEXT_LAMBDA_ROLE_ARN`) → `provided.al2023` + Function URL.
4. Sample project: [Samples/Cloud/Lambda.Hello](../../../Samples/Cloud/Lambda.Hello/README.md).

Local emulator: `Scripts/lambda/run-rie.ps1` (Docker + AWS RIE).

```bash
dext new lambda MyFunc
dext publish lambda --bootstrap path/to/bootstrap --dry-run
```

Live AWS deploy remains operator-gated (`Scripts/lambda/deploy-function.ps1` + role).
