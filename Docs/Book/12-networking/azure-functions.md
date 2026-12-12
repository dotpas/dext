# Azure Functions custom handler

Run Delphi handlers behind the Azure Functions host using the custom-handler contract. Unit tests use an in-memory host; localhost Indy bind is available for local smoke.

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

HTTP trigger adapter:

```pascal
Inv := TAzureHttpTriggerAdapter.FromHttp('Hello', 'GET', '/api/Hello', Body);
```

## Localhost HTTP host

```pascal
uses Dext.AzureFunctions.HttpHost;

HttpHost := TAzureFunctionsHttpHost.Create(Handler, StrToIntDef(Port, 0));
HttpHost.Start; // Indy listen; Stop when done
```

## CLI

```bash
dext new azure-function MyAzFn
```

See [S80](../../Specs/S80-Dext-Lambda.md) (Azure slice) and the Lambda chapter for the AWS `provided.al2023` path.
