{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
unit TestMCP.Bridge;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  Dext.Core.Json.NextGen,
  Dext.Testing,
  Dext.AI.MCP.Server,
  Dext.AI.MCP.Types,
  Dext.AI.MCP.Protocol,
  Dext.AI.MCP.Bridge;

type
  [TestFixture('TMCPDomainBridge')]
  TMCPBridgeTests = class
  private
    function ParseResponse(const AJson: string): TJsonObject;
    function ContentText(const AResponse: string): string;
  public
    [Test]
    procedure DataApi_ListAndGet_RoundTrip;
    [Test]
    procedure AuthPolicy_DeniesUnauthorized;
  end;

implementation

function TMCPBridgeTests.ParseResponse(const AJson: string): TJsonObject;
var
  Parsed: TJsonBaseObject;
begin
  Parsed := TJsonBaseObject.Parse(AJson);
  Should(Parsed is TJsonObject).BeTrue;
  Result := TJsonObject(Parsed);
end;

function TMCPBridgeTests.ContentText(const AResponse: string): string;
var
  Root, ResultObj: TJsonObject;
  ContentArr: TJsonArray;
begin
  Root := ParseResponse(AResponse);
  try
    if Root.Contains('error') then
    begin
      Result := Root.O['error'].S['message'];
      Exit;
    end;
    ResultObj := Root.O['result'];
    if ResultObj.B['isError'] then
    begin
      ContentArr := ResultObj.A['content'];
      Result := ContentArr.O[0].S['text'];
      Exit;
    end;
    ContentArr := ResultObj.A['content'];
    Result := ContentArr.O[0].S['text'];
  finally
    Root.Free;
  end;
end;

procedure TMCPBridgeTests.DataApi_ListAndGet_RoundTrip;
var
  Server: TMCPServer;
  Bridge: TMCPDomainBridge;
  Response: string;
begin
  Server := TMCPServer.Create('bridge-server');
  Bridge := TMCPDomainBridge.Create(Server, TMCPAllowAllPolicy.Create);
  try
    Bridge.DefaultContext := TMCPBridgeContext.ForPrincipal('alice');
    Bridge.MapDataApi('customers',
      function(const AFilter: string; const AContext: TMCPBridgeContext): string
      begin
        Result := '[{"id":"1","name":"Ada"}]';
      end,
      function(const AId: string; const AContext: TMCPBridgeContext): string
      begin
        Result := '{"id":"' + AId + '","name":"Ada"}';
      end);

    Response := Server.Dispatch(
      '{"jsonrpc":"2.0","id":1,"method":"tools/call",' +
      '"params":{"name":"customers.list","arguments":{"filter":""}}}');
    Should(ContentText(Response)).Contain('Ada');

    Response := Server.Dispatch(
      '{"jsonrpc":"2.0","id":2,"method":"tools/call",' +
      '"params":{"name":"customers.get","arguments":{"id":"42"}}}');
    Should(ContentText(Response)).Contain('"id":"42"');
  finally
    Bridge.Free;
    Server.Free;
  end;
end;

procedure TMCPBridgeTests.AuthPolicy_DeniesUnauthorized;
var
  Server: TMCPServer;
  Bridge: TMCPDomainBridge;
  Response: string;
  Text: string;
begin
  Server := TMCPServer.Create('bridge-server');
  Bridge := TMCPDomainBridge.Create(Server,
    TMCPNamedAllowPolicy.Create(['alice']));
  try
    Bridge.DefaultContext := TMCPBridgeContext.ForPrincipal('bob');
    Bridge.MapTool('secret', 'Secret tool',
      function(const Args: TJsonObject; const AContext: TMCPBridgeContext): string
      begin
        Result := 'leak';
      end);

    Response := Server.Dispatch(
      '{"jsonrpc":"2.0","id":3,"method":"tools/call",' +
      '"params":{"name":"secret","arguments":{}}}');
    Text := ContentText(Response);
    Should(Text).Contain('Forbidden');
  finally
    Bridge.Free;
    Server.Free;
  end;
end;

end.
