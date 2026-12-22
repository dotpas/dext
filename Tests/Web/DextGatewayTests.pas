{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
unit DextGatewayTests;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.Rtti,
  Dext.Assertions,
  Dext.Testing,
  Dext.Testing.Attributes,
  Dext.Collections,
  Dext.Collections.Dict,
  Dext.Mocks,
  Dext.Auth.JWT,
  Dext.Auth.Identity,
  Dext.Web.Builder,
  Dext.Web.Interfaces,
  Dext.Web.Mocks,
  Dext.Web.Gateway,
  Dext.Web.Gateway.Jwt,
  Dext.Web.Gateway.Yaml,
  Dext.RateLimiting.Core;

type
  [TestFixture('Dext Gateway Lite')]
  TDextGatewayTests = class
  public
    [Test]
    procedure MemoryUpstream_MatchesMethodAndPath;
    [Test]
    procedure Builder_MapsRoutesIntoOptions;
    [Test]
    procedure Builder_RequireJwt_SetsOptions;
    [Test]
    procedure Builder_ForwardAuthorization_DefaultsOff;
    [Test]
    procedure Middleware_ProxiesMatchedPath_AndSkipsOthers;
    [Test]
    procedure Middleware_AppliesPerRouteRateLimit;
    [Test]
    procedure Middleware_PropagatesOrCreatesTraceId;
    [Test]
    procedure JwtAuth_RejectsMissingAndAcceptsValidToken;
    [Test]
    procedure YamlLoader_ParsesRoutesAndTraceHeader;
    [Test]
    procedure BffAggregator_MergesUpstreamJson;
    [Test]
    procedure RedisReadyLimiter_AllowsUnderLimit;
  end;

implementation

function CreateGatewayRequest(const AMethod, APath, ARemoteIp: string;
  const ATraceId: string = ''; const AAuthorization: string = ''): IHttpRequest;
var
  MockRequest: Mock<IHttpRequest>;
  Query: IStringDictionary;
  Headers: IStringDictionary;
begin
  MockRequest := Mock<IHttpRequest>.Create;
  Query := TCollections.CreateStringDictionary(True);
  Headers := TCollections.CreateStringDictionary(True);

  MockRequest.Setup.Returns(TValue.From<IStringDictionary>(Query)).When.GetQuery;
  MockRequest.Setup.Returns(TValue.From<IStringDictionary>(Headers)).When.GetHeaders;
  MockRequest.Setup.Returns(AMethod).When.GetMethod;
  MockRequest.Setup.Returns(APath).When.GetPath;
  MockRequest.Setup.Returns(ARemoteIp).When.GetRemoteIpAddress;
  MockRequest.Setup.Returns(ATraceId).When.GetHeader('X-Trace-Id');
  MockRequest.Setup.Returns('').When.GetHeader('Host');
  MockRequest.Setup.Returns(AAuthorization).When.GetHeader('Authorization');
  MockRequest.Setup.Returns('').When.GetHeader('Content-Type');

  Result := MockRequest.Instance;
end;

function CreateGatewayContext(const AMethod, APath, ARemoteIp: string;
  const ATraceId: string = ''; const AAuthorization: string = ''): IHttpContext;
begin
  Result := TMockHttpContext.Create(
    CreateGatewayRequest(AMethod, APath, ARemoteIp, ATraceId, AAuthorization),
    TMockHttpResponse.Create);
end;

{ TDextGatewayTests }

procedure TDextGatewayTests.MemoryUpstream_MatchesMethodAndPath;
var
  Upstream: TMemoryGatewayUpstream;
  Headers: IDictionary<string, string>;
  Response: TGatewayUpstreamResponse;
begin
  Upstream := TMemoryGatewayUpstream.Create;
  Upstream.On('GET /orders/1', 200, '{"id":1}');
  Headers := TCollections.CreateDictionary<string, string>;
  Response := Upstream.Send('GET', 'http://orders.local/orders/1', Headers, '');
  Dext.Assertions.Should(Response.StatusCode).Be(200);
  Dext.Assertions.Should(Response.Body).Be('{"id":1}');
  Dext.Assertions.Should(Upstream.Calls.Count).Be(1);
end;

procedure TDextGatewayTests.Builder_MapsRoutesIntoOptions;
var
  Builder: TGatewayBuilder;
  Options: TGatewayOptions;
begin
  Builder := TGatewayBuilder.Create;
  Builder := Builder.Map('orders', '/orders', 'http://orders.local', 10, 30)
    .TraceHeader('X-Request-Id');
  Options := Builder.Build;
  Dext.Assertions.Should(Length(Options.Routes)).Be(1);
  Dext.Assertions.Should(Options.Routes[0].Name).Be('orders');
  Dext.Assertions.Should(Options.Routes[0].PathPrefix).Be('/orders');
  Dext.Assertions.Should(Options.Routes[0].PermitLimit).Be(10);
  Dext.Assertions.Should(Options.TraceHeaderName).Be('X-Request-Id');
end;

procedure TDextGatewayTests.Builder_ForwardAuthorization_DefaultsOff;
var
  Options: TGatewayOptions;
begin
  Options := TGatewayBuilder.Create.Build;
  Dext.Assertions.Should(Options.ForwardAuthorization).BeFalse;
end;

procedure TDextGatewayTests.Builder_RequireJwt_SetsOptions;
var
  Options: TGatewayOptions;
begin
  Options := TGatewayBuilder.Create
    .RequireJwt('gateway-test-secret-key-32chars!!')
    .Map('svc', '/svc', 'http://svc.local')
    .Build;
  Dext.Assertions.Should(Options.RequireJwt).BeTrue;
  Dext.Assertions.Should(Options.Jwt.SecretKey).Be('gateway-test-secret-key-32chars!!');
end;

procedure TDextGatewayTests.Middleware_ProxiesMatchedPath_AndSkipsOthers;
var
  Upstream: TMemoryGatewayUpstream;
  Options: TGatewayOptions;
  Middleware: IMiddleware;
  Ctx: IHttpContext;
  NextCalled: Boolean;
  RouteHeader: string;
begin
  Upstream := TMemoryGatewayUpstream.Create;
  Upstream.On('GET /items/7', 200, '{"ok":true}');

  Options := TGatewayBuilder.Create
    .Upstream(Upstream)
    .Map('catalog', '/catalog', 'http://catalog.local')
    .Build;

  Middleware := TGatewayMiddleware.Create(Options);

  Ctx := CreateGatewayContext('GET', '/catalog/items/7', '10.0.0.1');
  NextCalled := False;
  Middleware.Invoke(Ctx,
    procedure(AContext: IHttpContext)
    begin
      NextCalled := True;
    end);

  Dext.Assertions.Should(not NextCalled).BeTrue;
  Dext.Assertions.Should(Ctx.Response.StatusCode).Be(200);
  Dext.Assertions.Should(Upstream.Calls.Count).Be(1);
  Dext.Assertions.Should(Upstream.Calls[0]).Be('GET /ITEMS/7');
  Dext.Assertions.Should(Ctx.Response.GetHeaders.TryGetValue('X-Gateway-Route', RouteHeader)).BeTrue;
  Dext.Assertions.Should(RouteHeader).Be('catalog');

  Ctx := CreateGatewayContext('GET', '/other', '10.0.0.1');
  NextCalled := False;
  Middleware.Invoke(Ctx,
    procedure(AContext: IHttpContext)
    begin
      NextCalled := True;
    end);
  Dext.Assertions.Should(NextCalled).BeTrue;
  Dext.Assertions.Should(Upstream.Calls.Count).Be(1);
end;

procedure TDextGatewayTests.Middleware_AppliesPerRouteRateLimit;
var
  Upstream: TMemoryGatewayUpstream;
  Options: TGatewayOptions;
  Middleware: IMiddleware;
  Ctx: IHttpContext;
  Index: Integer;
begin
  Upstream := TMemoryGatewayUpstream.Create;
  Upstream.On('GET /', 200, '{}');

  Options := TGatewayBuilder.Create
    .Upstream(Upstream)
    .Map('tight', '/tight', 'http://svc.local', 1, 60)
    .Build;

  Middleware := TGatewayMiddleware.Create(Options);

  for Index := 1 to 2 do
  begin
    Ctx := CreateGatewayContext('GET', '/tight', '10.0.0.2');
    Middleware.Invoke(Ctx,
      procedure(AContext: IHttpContext)
      begin
      end);
    if Index = 1 then
      Dext.Assertions.Should(Ctx.Response.StatusCode).Be(200)
    else
      Dext.Assertions.Should(Ctx.Response.StatusCode).Be(429);
  end;
end;

procedure TDextGatewayTests.Middleware_PropagatesOrCreatesTraceId;
var
  Upstream: TMemoryGatewayUpstream;
  Options: TGatewayOptions;
  Middleware: IMiddleware;
  Ctx: IHttpContext;
  Trace: string;
begin
  Upstream := TMemoryGatewayUpstream.Create;
  Upstream.On('GET /', 200, '{}');

  Options := TGatewayBuilder.Create
    .Upstream(Upstream)
    .Map('svc', '/svc', 'http://svc.local')
    .Build;

  Middleware := TGatewayMiddleware.Create(Options);

  Ctx := CreateGatewayContext('GET', '/svc', '10.0.0.3', 'trace-from-client');
  Middleware.Invoke(Ctx,
    procedure(AContext: IHttpContext)
    begin
    end);
  Dext.Assertions.Should(Ctx.Response.GetHeaders.TryGetValue('X-Trace-Id', Trace)).BeTrue;
  Dext.Assertions.Should(Trace).Be('trace-from-client');

  Ctx := CreateGatewayContext('GET', '/svc', '10.0.0.3');
  Middleware.Invoke(Ctx,
    procedure(AContext: IHttpContext)
    begin
    end);
  Dext.Assertions.Should(Ctx.Response.GetHeaders.TryGetValue('X-Trace-Id', Trace)).BeTrue;
  Dext.Assertions.Should(Trace <> '').BeTrue;
  Dext.Assertions.Should(Trace <> 'trace-from-client').BeTrue;
end;

procedure TDextGatewayTests.JwtAuth_RejectsMissingAndAcceptsValidToken;
var
  Handler: IJwtTokenHandler;
  Token: string;
  Principal: IClaimsPrincipal;
  ErrorJson: string;
begin
  Handler := TJwtTokenHandler.Create('gateway-test-secret-key-32chars!!', '', '', 60);

  Dext.Assertions.Should(
    TGatewayJwtAuth.TryValidate(Handler, '', Principal, ErrorJson)).BeFalse;
  Dext.Assertions.Should(ErrorJson.Contains('missing')).BeTrue;

  Token := Handler.GenerateToken([TClaim.Create('user_id', 'alice')]);
  Dext.Assertions.Should(
    TGatewayJwtAuth.TryValidate(Handler, 'Bearer ' + Token, Principal, ErrorJson)).BeTrue;
  Dext.Assertions.Should(Principal <> nil).BeTrue;
  Dext.Assertions.Should(Principal.Identity.Name).Be('alice');
end;

procedure TDextGatewayTests.YamlLoader_ParsesRoutesAndTraceHeader;
var
  Options: TGatewayOptions;
begin
  Options := TGatewayYamlLoader.Load(
    'traceHeader: X-Request-Id' + sLineBreak +
    '- name: orders path: /orders upstream: http://orders:8080 limit: 50 window: 30');
  Dext.Assertions.Should(Options.TraceHeaderName).Be('X-Request-Id');
  Dext.Assertions.Should(Length(Options.Routes)).Be(1);
  Dext.Assertions.Should(Options.Routes[0].Name).Be('orders');
  Dext.Assertions.Should(Options.Routes[0].PathPrefix).Be('/orders');
  Dext.Assertions.Should(Options.Routes[0].UpstreamBaseUrl).Be('http://orders:8080');
  Dext.Assertions.Should(Options.Routes[0].PermitLimit).Be(50);
  Dext.Assertions.Should(Options.Routes[0].WindowSeconds).Be(30);
end;

procedure TDextGatewayTests.BffAggregator_MergesUpstreamJson;
var
  Up: TMemoryGatewayUpstream;
  Calls: TArray<TGatewayBffCall>;
  Json: string;
begin
  Up := TMemoryGatewayUpstream.Create;
  Up.On('GET /users/1', 200, '{"id":1}');
  Up.On('GET /orders?user=1', 200, '[{"id":9}]');
  SetLength(Calls, 2);
  Calls[0].Name := 'user';
  Calls[0].Method := 'GET';
  Calls[0].Url := 'http://x/users/1';
  Calls[1].Name := 'orders';
  Calls[1].Method := 'GET';
  Calls[1].Url := 'http://x/orders?user=1';
  Json := TGatewayBffAggregator.Aggregate(Up, Calls);
  Dext.Assertions.Should(Json.Contains('"user":{"id":1}')).BeTrue;
  Dext.Assertions.Should(Json.Contains('"orders":[{"id":9}]')).BeTrue;
end;

procedure TDextGatewayTests.RedisReadyLimiter_AllowsUnderLimit;
var
  Limiter: IRateLimiter;
  RedisReady: TRedisReadyRateLimiter;
  Res: TRateLimitResult;
begin
  RedisReady := TRedisReadyRateLimiter.Create(2, 60, 'memory');
  Limiter := RedisReady;
  Dext.Assertions.Should(RedisReady.Backend).Be('memory');
  Res := Limiter.TryAcquire('k');
  Dext.Assertions.Should(Res.IsAllowed).BeTrue;
  Res := Limiter.TryAcquire('k');
  Dext.Assertions.Should(Res.IsAllowed).BeTrue;
  Res := Limiter.TryAcquire('k');
  Dext.Assertions.Should(Res.IsAllowed).BeFalse;
end;

end.
