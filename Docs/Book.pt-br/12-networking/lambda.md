# AWS Lambda — Runtime Customizado (S80)

Rode um binário Delphi nativo no Lambda com o runtime `provided.al2023`. O processo se chama `bootstrap` e faz polling na Runtime API até a AWS congelar o processo entre invocações.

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

`AWS_LAMBDA_RUNTIME_API` é definida pela própria Lambda. Nos testes unitários use `TInMemoryLambdaRuntimeClient` no lugar do HTTP.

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

## Deploy

1. Compile para Linux 64-bit; o executável deve se chamar `bootstrap`.
2. Zip com `bootstrap` na raiz do pacote (bit de execução ligado).
3. Crie a função com `--runtime provided.al2023`.
4. Prefira Function URL no primeiro smoke test.

Templates CLI (`dext new lambda`) e o Runtime Interface Emulator ainda estão em aberto.
