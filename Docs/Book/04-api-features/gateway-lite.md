# Gateway Lite

YARP-like path/host routing that proxies matched requests to an upstream base URL. Unmatched paths continue through the middleware pipeline.

```pascal
uses Dext.Web; // UseGateway, TGatewayBuilder, TMemoryGatewayUpstream

App.UseGateway(
  procedure(var Builder: TGatewayBuilder)
  begin
    Builder
      .RequireJwt('my-shared-secret')   // optional edge JWT (401 if missing/invalid)
      .Map('orders', '/orders', 'http://orders.local:8081', 100, 60)
      .Map('catalog', '/catalog', 'http://catalog.local:8082')
      .TraceHeader('X-Trace-Id');
  end);
```

- `/orders/42` → `GET http://orders.local:8081/42` (prefix stripped, remainder kept)
- Optional `Host` match on `TGatewayRoute.Host`
- Per-route FixedWindow limit (`PermitLimit` / `WindowSeconds`); `0` = unlimited
- Creates or forwards `X-Trace-Id` (configurable via `TraceHeader`)
- Response header `X-Gateway-Route` names the matched route
- `RequireJwt` validates `Authorization: Bearer` with `TJwtTokenHandler`, sets `IHttpContext.User`, then forwards the same header upstream

## Testing with a fake upstream

```pascal
var Upstream := TMemoryGatewayUpstream.Create;
Upstream.On('GET /42', 200, '{"id":42}');

App.UseGateway(
  procedure(var Builder: TGatewayBuilder)
  begin
    Builder.Upstream(Upstream).Map('orders', '/orders', 'http://orders.local');
  end);
```

Production default upstream is `THttpGatewayUpstream` (`System.Net.HttpClient`, XE8+).

Redis-backed limits, `gateway.yaml`, Hub/WebSocket proxy, and response aggregation remain deferred — see [S83](../../Specs/S83-Gateway-Lite.md).
