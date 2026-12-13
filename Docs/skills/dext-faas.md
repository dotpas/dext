---
name: dext-faas
description: Build AWS Lambda custom runtime (provided.al2023) and Azure Functions custom handlers with Dext CLIs (dext new lambda / azure-function / publish). Use for FaaS scaffolds and adapters.
---

# FaaS — Lambda & Azure Functions

## AWS Lambda (S80)

Native Delphi Linux64 `bootstrap` on `provided.al2023`.

```pascal
uses Dext.Lambda;

TLambdaRuntime.Run(
  function(const Payload: string; const Ctx: TLambdaContext): string
  begin
    Result := '{"message":"hello","requestId":"' + Ctx.RequestId + '"}';
  end);

TLambdaRuntime.Run(
  TApiGatewayAdapter.WrapHttp(
    function(const Req: TApiGatewayRequest): string
    begin
      Result := TApiGatewayAdapter.Response(200, '{"ok":true}');
    end));

TLambdaRuntime.Run(TSqsAdapter.Wrap(
  function(const Msg: TSqsMessage; const Ctx: TLambdaContext): Boolean
  begin
    Process(Msg.Body);
    Result := True;
  end));

TLambdaRuntime.Run(TEventBridgeAdapter.Wrap(
  function(const Ev: TEventBridgeEvent; const Ctx: TLambdaContext): string
  begin
    Result := '{}';
  end));
```

Unit tests: `TInMemoryLambdaRuntimeClient`.

### Deploy / CLI

1. Compile Linux 64-bit as `bootstrap`.
2. `Scripts/lambda/package-bootstrap.ps1` → zip root.
3. `Scripts/lambda/deploy-function.ps1` + `DEXT_LAMBDA_ROLE_ARN` (operator-gated).

```bash
dext new lambda MyFunc
dext publish lambda --bootstrap path/to/bootstrap --dry-run
```

Local emulator: `Scripts/lambda/run-rie.ps1`. Sample: `Samples/Cloud/Lambda.Hello`.

## Azure Functions custom handler

```pascal
uses Dext.AzureFunctions;

Host := TInMemoryAzureFunctionsHost.Create(
  function(const Inv: TAzureFunctionInvocation): string
  begin
    Result := TInMemoryAzureFunctionsHost.HttpOkJson('{"ok":true}');
  end);

Response := Host.Invoke('Hello', Payload);
Port := TInMemoryAzureFunctionsHost.CustomHandlerPortFromEnv;

Inv := TAzureHttpTriggerAdapter.FromHttp('Hello', 'GET', '/api/Hello', Body);
```

Localhost Indy:

```pascal
uses Dext.AzureFunctions.HttpHost;

HttpHost := TAzureFunctionsHttpHost.Create(Handler, StrToIntDef(Port, 0));
HttpHost.Start;
```

```bash
dext new azure-function MyAzFn
```

## Related CLIs

```bash
dext new cloud MyCloud [--profile memory|minio|aws|azure]
dext new mongo-api MyApi
dext new apphost MyTopo
dext new ai-agent MyAgent
```

## Rules

- Prefer adapters (`TApiGatewayAdapter`, `TSqsAdapter`, …) over hand-rolled Runtime API loops.
- Live AWS/Azure deploy stays operator-gated; unit path uses in-memory hosts.

## Refs

- Book `12-networking/lambda.md`, `azure-functions.md`
- Skills `dext-cloud`, `dext-mongo`, `dext-aspire`
