# Gateway Lite

Roteamento estilo YARP por path/host que faz proxy das requisições casadas para uma URL base de upstream. Paths sem match seguem no pipeline de middleware.

```pascal
uses Dext.Web; // UseGateway, TGatewayBuilder, TMemoryGatewayUpstream

App.UseGateway(
  procedure(var Builder: TGatewayBuilder)
  begin
    Builder
      .Map('orders', '/orders', 'http://orders.local:8081', 100, 60)
      .Map('catalog', '/catalog', 'http://catalog.local:8082')
      .TraceHeader('X-Trace-Id');
  end);
```

- `/orders/42` → `GET http://orders.local:8081/42` (prefixo removido, resto mantido)
- Match opcional de `Host` em `TGatewayRoute.Host`
- Limite FixedWindow por rota (`PermitLimit` / `WindowSeconds`); `0` = ilimitado
- Cria ou repassa `X-Trace-Id` (configurável via `TraceHeader`)
- Header de resposta `X-Gateway-Route` identifica a rota casada

## Testes com upstream falso

```pascal
var Upstream := TMemoryGatewayUpstream.Create;
Upstream.On('GET /42', 200, '{"id":42}');

App.UseGateway(
  procedure(var Builder: TGatewayBuilder)
  begin
    Builder.Upstream(Upstream).Map('orders', '/orders', 'http://orders.local');
  end);
```

O upstream padrão de produção é `THttpGatewayUpstream` (`System.Net.HttpClient`, XE8+).
