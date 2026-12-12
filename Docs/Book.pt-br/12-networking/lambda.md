# AWS Lambda Custom Runtime (S80)

Rode um **binário Delphi nativo** no Lambda com o runtime `provided.al2023`. O processo se chama `bootstrap` e faz poll na Runtime API até a AWS congelar o processo entre invocações.

## Por que Delphi nativo no Lambda

Runtimes gerenciados pagam JVM, CLR ou isolate Node a cada cold start. Um `bootstrap` Delphi Linux64 é um ELF: carrega a imagem, roda `initialization`, entra no loop. Memória fica perto do que suas units alocam — em geral bem abaixo dos defaults gerenciados para o mesmo “hello HTTP”. A narrativa do produto: **FaaS sem alugar outro runtime**.

## Loop do handler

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

`AWS_LAMBDA_RUNTIME_API` é definida pelo Lambda. Testes unitários usam `TInMemoryLambdaRuntimeClient`.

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

## SQS e EventBridge

```pascal
TLambdaRuntime.Run(TSqsAdapter.Wrap(
  function(const Msg: TSqsMessage; const Ctx: TLambdaContext): Boolean
  begin
    Process(Msg.Body);
    Result := True; // False → batchItemFailures para Msg.MessageId
  end));

TLambdaRuntime.Run(TEventBridgeAdapter.Wrap(
  function(const Ev: TEventBridgeEvent; const Ctx: TLambdaContext): string
  begin
    Result := '{}';
  end));
```

## Deploy (caminho nativo)

1. Compile para **Linux 64-bit**; o executável deve se chamar `bootstrap`.
2. `Scripts/lambda/package-bootstrap.ps1` → zip com `bootstrap` na raiz (`chmod +x` no Linux/WSL).
3. `Scripts/lambda/deploy-function.ps1` com role de execução (`DEXT_LAMBDA_ROLE_ARN`) → `provided.al2023` + Function URL.
4. Sample: [Samples/Cloud/Lambda.Hello](../../../Samples/Cloud/Lambda.Hello/README.md).

Emulador local: `Scripts/lambda/run-rie.ps1` (Docker + AWS RIE).

```bash
dext new lambda MyFunc
dext publish lambda --bootstrap path/to/bootstrap --dry-run
```

Deploy live na AWS continua gated pelo operador (`Scripts/lambda/deploy-function.ps1` + role).
