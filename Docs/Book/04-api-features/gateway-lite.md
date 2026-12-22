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
- `RequireJwt` validates `Authorization: Bearer` with `TJwtTokenHandler` and sets `IHttpContext.User`
- The inbound `Authorization` header is copied upstream only after `.ForwardAuthorization`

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

## gateway.yaml

```pascal
uses Dext.Web.Gateway.Yaml;

Options := TGatewayYamlLoader.Load(
  'traceHeader: X-Trace-Id' + sLineBreak +
  '- name: orders / path: /orders / upstream: http://orders.local:8081 / limit: 100 / window: 60');
App.UseGateway(Options);
```

Recognized fields: `traceHeader`, and route lines with `name` / `path` / `upstream` / `limit` / `window`.

## BFF aggregation

```pascal
Calls: TArray<TGatewayBffCall> := [
  (Name: 'orders'; Method: 'GET'; Url: 'http://orders.local/42'),
  (Name: 'customer'; Method: 'GET'; Url: 'http://customers.local/7')
];
Json := TGatewayBffAggregator.Aggregate(Upstream, Calls);
// {"orders":…,"customer":…}
```

## Redis-ready rate limiter

`TRedisReadyRateLimiter` keeps FixedWindow semantics in-process and exposes a `Backend` label (`'memory'` by default) so a multi-instance Redis backend can plug in later without changing call sites.

## Hub / WebSocket and gRPC upstream stubs

`TGatewayUpstreamKind` selects the transport factory:

| Kind | Class | Notes |
|------|-------|-------|
| `gukHttp` | `THttpGatewayUpstream` | Production HTTP client |
| `gukHubWs` | `THubWsGatewayUpstream` | Hub/WebSocket proxy stub (unit path) |
| `gukGrpc` | `TGrpcGatewayUpstream` | gRPC upstream stub (unit path) |

Live Hub and gRPC wire transports remain operator-gated; the stubs close the Gateway surface for tests and scaffolding.

See [S83](../../Specs/S83-Gateway-Lite.md).
