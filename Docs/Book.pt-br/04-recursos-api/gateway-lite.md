# Gateway Lite

Roteamento path/host no estilo YARP que faz proxy das requisições batidas para uma URL upstream. Paths sem match seguem no pipeline de middleware.

```pascal
uses Dext.Web; // UseGateway, TGatewayBuilder, TMemoryGatewayUpstream

App.UseGateway(
  procedure(var Builder: TGatewayBuilder)
  begin
    Builder
      .RequireJwt('my-shared-secret')   // JWT na borda (opcional; 401 se inválido)
      .Map('orders', '/orders', 'http://orders.local:8081', 100, 60)
      .Map('catalog', '/catalog', 'http://catalog.local:8082')
      .TraceHeader('X-Trace-Id');
  end);
```

- `/orders/42` → `GET http://orders.local:8081/42` (prefixo removido, resto mantido)
- Match opcional de `Host` em `TGatewayRoute.Host`
- Limite FixedWindow por rota (`PermitLimit` / `WindowSeconds`); `0` = ilimitado
- Cria ou encaminha `X-Trace-Id` (configurável via `TraceHeader`)
- Header de resposta `X-Gateway-Route` nomeia a rota
- `RequireJwt` valida `Authorization: Bearer` com `TJwtTokenHandler` e preenche `IHttpContext.User`
- O header `Authorization` de entrada só é copiado para o upstream depois de `.ForwardAuthorization`

## Teste com upstream fake

```pascal
var Upstream := TMemoryGatewayUpstream.Create;
Upstream.On('GET /42', 200, '{"id":42}');

App.UseGateway(
  procedure(var Builder: TGatewayBuilder)
  begin
    Builder.Upstream(Upstream).Map('orders', '/orders', 'http://orders.local');
  end);
```

Upstream de produção padrão: `THttpGatewayUpstream` (`System.Net.HttpClient`, XE8+).

## gateway.yaml

```pascal
uses Dext.Web.Gateway.Yaml;

Options := TGatewayYamlLoader.Load(
  'traceHeader: X-Trace-Id' + sLineBreak +
  '- name: orders / path: /orders / upstream: http://orders.local:8081 / limit: 100 / window: 60');
App.UseGateway(Options);
```

Campos reconhecidos: `traceHeader` e linhas de rota com `name` / `path` / `upstream` / `limit` / `window`.

## Agregação BFF

```pascal
Calls: TArray<TGatewayBffCall> := [
  (Name: 'orders'; Method: 'GET'; Url: 'http://orders.local/42'),
  (Name: 'customer'; Method: 'GET'; Url: 'http://customers.local/7')
];
Json := TGatewayBffAggregator.Aggregate(Upstream, Calls);
// {"orders":…,"customer":…}
```

## Rate limiter Redis-ready

`TRedisReadyRateLimiter` mantém FixedWindow em processo e expõe o label `Backend` (`'memory'` por padrão) para plugar Redis multi-instância depois, sem mudar o call site.

## Stubs Hub/WebSocket e gRPC

`TGatewayUpstreamKind` escolhe a fábrica de transporte:

| Kind | Classe | Notas |
|------|--------|-------|
| `gukHttp` | `THttpGatewayUpstream` | Cliente HTTP de produção |
| `gukHubWs` | `THubWsGatewayUpstream` | Stub de proxy Hub/WebSocket |
| `gukGrpc` | `TGrpcGatewayUpstream` | Stub de upstream gRPC |

Transports live de Hub e gRPC continuam operator-gated; os stubs fecham a superfície do Gateway para testes e scaffold.

Ver [S83](../../Specs/S83-Gateway-Lite.md).
