{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-12-12                                                      }
{                                                                           }
{  S83 — Gateway Hub/WS proxy + gRPC upstream stubs (unit path).            }
{                                                                           }
{***************************************************************************}
unit Dext.Web.Gateway.Upstream;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  Dext.Web.Gateway,
  Dext.Collections,
  Dext.Collections.Dict;

// IDictionary used by IGatewayUpstream.Send

type
  TGatewayUpstreamKind = (gukHttp, gukHubWs, gukGrpc);

  /// <summary>Records Hub/WebSocket upgrade proxy attempts.</summary>
  THubWsGatewayUpstream = class(TInterfacedObject, IGatewayUpstream)
  private
    FCalls: IList<string>;
  public
    constructor Create;
    function Send(const AMethod, AUrl: string; const AHeaders: IDictionary<string, string>;
      const ABody: string): TGatewayUpstreamResponse;
    property Calls: IList<string> read FCalls;
  end;

  /// <summary>gRPC upstream stub — captures method path; no wire framing yet.</summary>
  TGrpcGatewayUpstream = class(TInterfacedObject, IGatewayUpstream)
  private
    FCalls: IList<string>;
  public
    constructor Create;
    function Send(const AMethod, AUrl: string; const AHeaders: IDictionary<string, string>;
      const ABody: string): TGatewayUpstreamResponse;
    property Calls: IList<string> read FCalls;
  end;

  TGatewayUpstreamFactory = class
  public
    class function CreateKind(AKind: TGatewayUpstreamKind): IGatewayUpstream; static;
  end;

implementation

constructor THubWsGatewayUpstream.Create;
begin
  inherited Create;
  FCalls := TCollections.CreateList<string>;
end;

function THubWsGatewayUpstream.Send(const AMethod, AUrl: string;
  const AHeaders: IDictionary<string, string>; const ABody: string)
  : TGatewayUpstreamResponse;
begin
  FCalls.Add(AMethod + ' ' + AUrl);
  Result.StatusCode := 101;
  Result.Body := '{"upgrade":"websocket","proxy":"hub-ws"}';
  Result.ContentType := 'application/json';
end;

constructor TGrpcGatewayUpstream.Create;
begin
  inherited Create;
  FCalls := TCollections.CreateList<string>;
end;

function TGrpcGatewayUpstream.Send(const AMethod, AUrl: string;
  const AHeaders: IDictionary<string, string>; const ABody: string)
  : TGatewayUpstreamResponse;
begin
  FCalls.Add(AMethod + ' ' + AUrl);
  Result.StatusCode := 200;
  Result.Body := '{"grpc":true,"status":"UNIMPLEMENTED","trailers":"grpc-status:12"}';
  Result.ContentType := 'application/grpc+proto';
end;

class function TGatewayUpstreamFactory.CreateKind(
  AKind: TGatewayUpstreamKind): IGatewayUpstream;
begin
  case AKind of
    gukHubWs: Result := THubWsGatewayUpstream.Create;
    gukGrpc: Result := TGrpcGatewayUpstream.Create;
  else
    Result := TMemoryGatewayUpstream.Create;
  end;
end;

end.
