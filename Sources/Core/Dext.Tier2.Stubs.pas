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
{  Tier 2 remainder MVP stubs: gRPC-Web, TLS hot-reload, HTTP/3,            }
{  contract tests, tunnels.                                                 }
{                                                                           }
{***************************************************************************}
unit Dext.Tier2.Stubs;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.Classes,
  Dext.Collections;

type
  TGrpcWebFrame = record
    ContentType: string;
    Payload: TBytes;
  end;

  /// <summary>gRPC-Web + reflection stubs.</summary>
  TGrpcWebStub = class
  public
    class function ContentTypeGrpcWeb: string; static;
    class function WrapFrame(const APayload: TBytes): TGrpcWebFrame; static;
    class function ReflectionListServices: TArray<string>; static;
  end;

  /// <summary>TLS certificate hot-reload watch stub.</summary>
  TTlsHotReloadStub = class
  private
    FPath: string;
    FReloadCount: Integer;
  public
    constructor Create(const ACertPath: string);
    function NotifyFileChanged: Integer;
    property ReloadCount: Integer read FReloadCount;
    property CertPath: string read FPath;
  end;

  /// <summary>HTTP/3 (QUIC) capability advertisement stub.</summary>
  THttp3Stub = class
  public
    class function AltSvcHeader(APort: Integer = 443): string; static;
    class function IsSupportedOnPlatform: Boolean; static;
  end;

  /// <summary>Consumer-driven contract test harness stub.</summary>
  TContractTestStub = class
  private
    FResults: IList<string>;
  public
    constructor Create;
    function VerifyInteraction(const AProvider, AConsumer, AInteraction: string): Boolean;
    property Results: IList<string> read FResults;
  end;

  /// <summary>Dev tunnel URL minting stub (no cloud).</summary>
  TDevTunnelStub = class
  public
    class function LocalUrl(APort: Integer): string; static;
  end;

implementation

class function TGrpcWebStub.ContentTypeGrpcWeb: string;
begin
  Result := 'application/grpc-web+proto';
end;

class function TGrpcWebStub.WrapFrame(const APayload: TBytes): TGrpcWebFrame;
begin
  Result.ContentType := ContentTypeGrpcWeb;
  Result.Payload := APayload;
end;

class function TGrpcWebStub.ReflectionListServices: TArray<string>;
begin
  Result := ['grpc.reflection.v1.ServerReflection', 'dext.health.v1.Health'];
end;

constructor TTlsHotReloadStub.Create(const ACertPath: string);
begin
  inherited Create;
  FPath := ACertPath;
  FReloadCount := 0;
end;

function TTlsHotReloadStub.NotifyFileChanged: Integer;
begin
  Inc(FReloadCount);
  Result := FReloadCount;
end;

class function THttp3Stub.AltSvcHeader(APort: Integer): string;
begin
  Result := Format('h3=":%d"; ma=86400', [APort]);
end;

class function THttp3Stub.IsSupportedOnPlatform: Boolean;
begin
{$IFDEF MSWINDOWS}
  Result := False; // experimental; advertise only
{$ELSE}
  Result := False;
{$ENDIF}
end;

constructor TContractTestStub.Create;
begin
  inherited Create;
  FResults := TCollections.CreateList<string>;
end;

function TContractTestStub.VerifyInteraction(const AProvider, AConsumer,
  AInteraction: string): Boolean;
begin
  Result := (AProvider <> '') and (AConsumer <> '') and (AInteraction <> '');
  if Result then
    FResults.Add(AProvider + '<-' + AConsumer + ':' + AInteraction);
end;

class function TDevTunnelStub.LocalUrl(APort: Integer): string;
begin
  Result := Format('https://localhost.dext.tunnel/%d', [APort]);
end;

end.
