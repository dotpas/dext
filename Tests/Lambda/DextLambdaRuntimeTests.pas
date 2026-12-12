{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
unit DextLambdaRuntimeTests;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  Dext.Assertions,
  Dext.Testing,
  Dext.Testing.Attributes,
  Dext.Lambda;

type
  [TestFixture('Dext Lambda Runtime')]
  TDextLambdaTests = class
  public
    [Test]
    procedure Run_InvokesHandler_AndPostsResponse;
    [Test]
    procedure Run_OnHandlerException_PostsError;
    [Test]
    procedure ApiGateway_TryParse_AndResponse;
    [Test]
    procedure WrapHttp_ReturnsProxyJson;
    [Test]
    procedure Sqs_Wrap_ReportsBatchItemFailures;
    [Test]
    procedure EventBridge_TryParse_AndWrap;
  end;

implementation

{ TDextLambdaTests }

procedure TDextLambdaTests.Run_InvokesHandler_AndPostsResponse;
var
  Client: TInMemoryLambdaRuntimeClient;
  Runtime: ILambdaRuntimeClient;
begin
  Client := TInMemoryLambdaRuntimeClient.Create;
  Runtime := Client;
  Client.Enqueue('{"ping":1}', 'req-a', 'inv-a');
  TLambdaRuntime.Run(Runtime,
    function(const Payload: string; const Ctx: TLambdaContext): string
    begin
      Dext.Assertions.Should(Ctx.RequestId).Be('req-a');
      Dext.Assertions.Should(Payload).Be('{"ping":1}');
      Result := '{"ok":true}';
    end);
  Dext.Assertions.Should(Client.Responses.Count).Be(1);
  Dext.Assertions.Should(Client.Responses[0]).Be('req-a|{"ok":true}');
end;

procedure TDextLambdaTests.Run_OnHandlerException_PostsError;
var
  Client: TInMemoryLambdaRuntimeClient;
  Runtime: ILambdaRuntimeClient;
begin
  Client := TInMemoryLambdaRuntimeClient.Create;
  Runtime := Client;
  Client.Enqueue('{}', 'req-b', 'inv-b');
  TLambdaRuntime.Run(Runtime,
    function(const Payload: string; const Ctx: TLambdaContext): string
    begin
      raise Exception.Create('boom');
    end);
  Dext.Assertions.Should(Client.Errors.Count).Be(1);
  Dext.Assertions.Should(Client.Errors[0].Contains('boom')).BeTrue;
end;

procedure TDextLambdaTests.ApiGateway_TryParse_AndResponse;
var
  Request: TApiGatewayRequest;
  Payload: string;
  Ok: Boolean;
begin
  Payload :=
    '{"version":"2.0","rawPath":"/hello","requestContext":{"requestId":"r1",' +
    '"http":{"method":"GET","path":"/hello"}},"body":null}';
  Ok := TApiGatewayAdapter.TryParseRequest(Payload, Request);
  Dext.Assertions.Should(Ok).BeTrue;
  Dext.Assertions.Should(Request.Method).Be('GET');
  Dext.Assertions.Should(Request.RawPath).Be('/hello');
  Dext.Assertions.Should(TApiGatewayAdapter.Response(200, '{"hi":1}')).Contain('statusCode');
end;

procedure TDextLambdaTests.WrapHttp_ReturnsProxyJson;
var
  Client: TInMemoryLambdaRuntimeClient;
  Runtime: ILambdaRuntimeClient;
  Handler: TLambdaHandler;
  EventJson: string;
begin
  EventJson :=
    '{"rawPath":"/x","requestContext":{"http":{"method":"POST","path":"/x"}},"body":"{}"}';
  Handler := TApiGatewayAdapter.WrapHttp(
    function(const Req: TApiGatewayRequest): string
    begin
      Dext.Assertions.Should(Req.Method).Be('POST');
      Result := TApiGatewayAdapter.Response(201, '{"created":true}');
    end);
  Client := TInMemoryLambdaRuntimeClient.Create;
  Runtime := Client;
  Client.Enqueue(EventJson, 'req-c', 'inv-c');
  TLambdaRuntime.Run(Runtime, Handler);
  Dext.Assertions.Should(Client.Responses.Count).Be(1);
  Dext.Assertions.Should(Client.Responses[0].Contains('201')).BeTrue;
end;

procedure TDextLambdaTests.Sqs_Wrap_ReportsBatchItemFailures;
var
  Client: TInMemoryLambdaRuntimeClient;
  Runtime: ILambdaRuntimeClient;
  Handler: TLambdaHandler;
  EventJson: string;
begin
  EventJson :=
    '{"Records":[{"messageId":"m1","body":"ok","eventSource":"aws:sqs"},' +
    '{"messageId":"m2","body":"fail","eventSource":"aws:sqs"}]}';
  Handler := TSqsAdapter.Wrap(
    function(const Msg: TSqsMessage; const Ctx: TLambdaContext): Boolean
    begin
      Result := Msg.Body = 'ok';
    end);
  Client := TInMemoryLambdaRuntimeClient.Create;
  Runtime := Client;
  Client.Enqueue(EventJson, 'req-sqs', 'inv-sqs');
  TLambdaRuntime.Run(Runtime, Handler);
  Dext.Assertions.Should(Client.Responses.Count).Be(1);
  Dext.Assertions.Should(Client.Responses[0].Contains('m2')).BeTrue;
  Dext.Assertions.Should(Client.Responses[0].Contains('batchItemFailures')).BeTrue;
end;

procedure TDextLambdaTests.EventBridge_TryParse_AndWrap;
var
  Event: TEventBridgeEvent;
  Client: TInMemoryLambdaRuntimeClient;
  Runtime: ILambdaRuntimeClient;
  Handler: TLambdaHandler;
  Payload: string;
begin
  Payload :=
    '{"id":"e1","source":"dext.app","detail-type":"OrderCreated",' +
    '"time":"2026-11-15T00:00:00Z","detail":{"orderId":42}}';
  Dext.Assertions.Should(TEventBridgeAdapter.TryParse(Payload, Event)).BeTrue;
  Dext.Assertions.Should(Event.Source).Be('dext.app');
  Dext.Assertions.Should(Event.DetailType).Be('OrderCreated');
  Handler := TEventBridgeAdapter.Wrap(
    function(const Ev: TEventBridgeEvent; const Ctx: TLambdaContext): string
    begin
      Result := '{"handled":"' + Ev.Id + '"}';
    end);
  Client := TInMemoryLambdaRuntimeClient.Create;
  Runtime := Client;
  Client.Enqueue(Payload, 'req-eb', 'inv-eb');
  TLambdaRuntime.Run(Runtime, Handler);
  Dext.Assertions.Should(Client.Responses[0].Contains('e1')).BeTrue;
end;

end.
