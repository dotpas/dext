# Gateway Lite

Roteamento path/host estilo YARP que faz proxy das requisições casadas para uma URL base de upstream. Paths sem match seguem no pipeline.

```pascal
uses Dext.Web; // UseGateway, TGatewayBuilder, TMemoryGatewayUpstream

App.UseGateway(
  procedure(var Builder: TGatewayBuilder)
  begin
    Builder
      .RequireJwt('my-shared-secret')   // JWT na borda (opcional)
      .Map('orders', '/orders', 'http://orders.local:8081', 100, 60)
      .Map('catalog', '/catalog', 'http://catalog.local:8082')
      .TraceHeader('X-Trace-Id');
  end);
```

- `/orders/42` → `GET http://orders.local:8081/42`
- Limite FixedWindow por rota; `0` = ilimitado
- `X-Trace-Id` propaga ou cria
- `RequireJwt` valida Bearer, preenche `User` e reenvia o header ao upstream

Limites Redis, `gateway.yaml`, proxy de Hubs e agregação ficam adiados — ver [S83](../../Specs/S83-Gateway-Lite.md).
