# Azure Functions custom handler

Rode handlers Delphi atrás do host do Azure Functions pelo contrato de custom handler. Testes unitários usam host em memória; bind Indy em localhost está disponível para smoke local.

```pascal
uses Dext.AzureFunctions;

Host := TInMemoryAzureFunctionsHost.Create(
  function(const Inv: TAzureFunctionInvocation): string
  begin
    Result := TInMemoryAzureFunctionsHost.HttpOkJson('{"ok":true}');
  end);

Response := Host.Invoke('Hello', Payload);
Port := TInMemoryAzureFunctionsHost.CustomHandlerPortFromEnv; // FUNCTIONS_CUSTOMHANDLER_PORT
```

Adapter de HTTP trigger:

```pascal
Inv := TAzureHttpTriggerAdapter.FromHttp('Hello', 'GET', '/api/Hello', Body);
```

## Host HTTP em localhost

```pascal
uses Dext.AzureFunctions.HttpHost;

HttpHost := TAzureFunctionsHttpHost.Create(Handler, StrToIntDef(Port, 0));
HttpHost.Start; // listen Indy; Stop ao terminar
```

## CLI

```bash
dext new azure-function MyAzFn
```

Ver [S80](../../Specs/S80-Dext-Lambda.md) (fatia Azure) e o capítulo Lambda para o caminho AWS `provided.al2023`.
