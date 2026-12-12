# Observability Hub (S78)

O Observability Hub é a visão ao vivo, dentro do próprio app, da telemetria HTTP e SQL. Ele se apoia em `TDiagnosticSource` e não substitui o export OTLP/Seq em produção.

## Ativar

```pascal
uses Dext.Web;

begin
  App.Builder
    .UseDextObservability  // em DEBUG: ligado por padrão
    .MapGet('/', ...);
end.
```

Ou com opções explícitas:

```pascal
var Options := TObservabilityHubOptions.Default;
Options.Enabled := True;
Options.Capacity := 4096;
Options.PathBase := '/_dext';

App.Builder.UseDextObservability(Options);
```

Abra `http://localhost:<porta>/_dext/dashboard`.

## O que você ganha

| Superfície | Path | Função |
| :--- | :--- | :--- |
| UI do Hub | `GET /_dext/dashboard` | Live stream, barras de trace, inspector |
| API de eventos | `GET /_dext/api/events?since=N` | Poll JSON (`lastSequence` + `events`) |
| Limpar | `POST /_dext/api/clear` | Zera o ring in-process |

A UI oferece Copy as cURL (HTTP) e Copy as SQL quando o payload traz esses campos.

## Custo

- Os produtores já consultam `TDiagnosticSource.Instance.IsActive`.
- Se você não chama `UseDextObservability` (ou `Enabled=False`), não há observer → custo próximo de zero.
- Com o Hub ligado, os eventos vão para um ring fixo (`TInProcessTelemetryBuffer`). Esse caminho aloca strings para o dashboard; é ferramenta local/DEBUG, não o hot path de produção.

## `[Trace]` em métodos de negócio

Marque métodos da interface (ou o tipo) e registre com o proxy de Trace:

```pascal
type
  {$M+}
  IOrderService = interface
    ['{...}']
    [Trace]
    function PlaceOrder(const AId: string): string;
  end;

// Em ConfigureServices:
Services.AddTracedSingleton<IOrderService, TOrderService>;
```

Use `Dext.Logging.Tracing.DI` (ou `Dext`) para o helper em `TDextServices`. Spans só disparam com telemetria ativa (ex.: após `UseDextObservability`). Em exceção o status fica `Error` e `data.stack` traz o stack simbolizado quando o MAP está disponível.

## Relação com o Sidecar

| Modo | Como |
| :--- | :--- |
| Hub in-app (S78) | `App.UseDextObservability` → `/_dext/dashboard` |
| Sidecar externo | `DEXT_SIDECAR_ENABLED=true` → DextSidecar em `:3030` |
| APM de produção | `AddOpenTelemetry` / Seq (S35) |

Use o Hub no desenvolvimento; mantenha OTLP nos ambientes publicados.
