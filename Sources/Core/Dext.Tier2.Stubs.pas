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
{  Tier 2 deepen: gRPC-Web frames, TLS hot-reload, HTTP/3 ads,              }
{  contract tests, local tunnels. External/live paths remain pending.       }
{                                                                           }
{***************************************************************************}
unit Dext.Tier2.Stubs;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.Classes,
  System.JSON,
  System.Hash,
  System.DateUtils,
  Dext.Collections,
  Dext.Collections.Dict;

type
  TGrpcWebFrame = record
    ContentType: string;
    Payload: TBytes;
    /// <summary>Raw length-prefixed gRPC-Web data frame (flag + len + msg).</summary>
    Encoded: TBytes;
  end;

  /// <summary>gRPC-Web framing + reflection service catalog.</summary>
  TGrpcWebStub = class
  public
    class function ContentTypeGrpcWeb: string; static;
    class function ContentTypeGrpcWebText: string; static;
    class function WrapFrame(const APayload: TBytes): TGrpcWebFrame; static;
    /// <summary>Decode first data frame payload from an encoded buffer.</summary>
    class function UnwrapFrame(const AEncoded: TBytes): TBytes; static;
    class function ReflectionListServices: TArray<string>; static;
    class function ReflectionHasService(const AName: string): Boolean; static;
  end;

  TTlsReloadCallback = reference to procedure(const ACertPath: string; AGeneration: Integer);

  /// <summary>TLS certificate hot-reload watch (mtime/hash simulation).</summary>
  TTlsHotReloadStub = class
  private
    FPath: string;
    FReloadCount: Integer;
    FLastHash: string;
    FOnReloaded: TTlsReloadCallback;
  public
    constructor Create(const ACertPath: string);
    function NotifyFileChanged: Integer;
    /// <summary>Simulates a cert file body change via content hash.</summary>
    function NotifyContent(const APemOrBytes: string): Integer;
    property ReloadCount: Integer read FReloadCount;
    property CertPath: string read FPath;
    property LastHash: string read FLastHash;
    property OnReloaded: TTlsReloadCallback read FOnReloaded write FOnReloaded;
  end;

  THttp3ConnectionInfo = record
    Port: Integer;
    AltSvc: string;
    Alpn: string;
  end;

  /// <summary>HTTP/3 (QUIC) capability advertisement.</summary>
  THttp3Stub = class
  public
    class function AltSvcHeader(APort: Integer = 443): string; static;
    class function IsSupportedOnPlatform: Boolean; static;
    class function ConnectionInfo(APort: Integer = 443): THttp3ConnectionInfo; static;
  end;

  TContractInteraction = record
    Provider: string;
    Consumer: string;
    Request: string;
    Response: string;
  end;

  /// <summary>Consumer-driven contract harness (pact-like JSON round-trip).</summary>
  TContractTestStub = class
  private
    FResults: IList<string>;
    FInteractions: IList<TContractInteraction>;
  public
    constructor Create;
    function VerifyInteraction(const AProvider, AConsumer, AInteraction: string): Boolean;
    function AddInteraction(const AProvider, AConsumer, ARequest, AResponse: string): Integer;
    function Match(const AProvider, ARequest: string; out AResponse: string): Boolean;
    function ToJson: string;
    class function FromJson(const AJson: string): TContractTestStub; static;
    property Results: IList<string> read FResults;
    property Interactions: IList<TContractInteraction> read FInteractions;
  end;

  TDevTunnelLease = record
    Port: Integer;
    PublicUrl: string;
    LocalUrl: string;
    Active: Boolean;
  end;

  /// <summary>Dev tunnel URL minting + lease table (no cloud control plane).</summary>
  TDevTunnelStub = class
  private
    FLeases: IDictionary<Integer, TDevTunnelLease>;
  public
    constructor Create;
    class function LocalUrl(APort: Integer): string; static;
    function Reserve(APort: Integer): TDevTunnelLease;
    function Stop(APort: Integer): Boolean;
    function IsActive(APort: Integer): Boolean;
    property Leases: IDictionary<Integer, TDevTunnelLease> read FLeases;
  end;

implementation

{ TGrpcWebStub }

class function TGrpcWebStub.ContentTypeGrpcWeb: string;
begin
  Result := 'application/grpc-web+proto';
end;

class function TGrpcWebStub.ContentTypeGrpcWebText: string;
begin
  Result := 'application/grpc-web-text+proto';
end;

class function TGrpcWebStub.WrapFrame(const APayload: TBytes): TGrpcWebFrame;
var
  Len: Integer;
  Enc: TBytes;
begin
  Result.ContentType := ContentTypeGrpcWeb;
  Result.Payload := APayload;
  Len := Length(APayload);
  SetLength(Enc, 5 + Len);
  Enc[0] := 0; // data flag
  Enc[1] := Byte((Len shr 24) and $FF);
  Enc[2] := Byte((Len shr 16) and $FF);
  Enc[3] := Byte((Len shr 8) and $FF);
  Enc[4] := Byte(Len and $FF);
  if Len > 0 then
    Move(APayload[0], Enc[5], Len);
  Result.Encoded := Enc;
end;

class function TGrpcWebStub.UnwrapFrame(const AEncoded: TBytes): TBytes;
var
  Len: Integer;
begin
  if Length(AEncoded) < 5 then
  begin
    SetLength(Result, 0);
    Exit;
  end;
  Len := (Integer(AEncoded[1]) shl 24) or (Integer(AEncoded[2]) shl 16) or
    (Integer(AEncoded[3]) shl 8) or Integer(AEncoded[4]);
  if (Len < 0) or (5 + Len > Length(AEncoded)) then
  begin
    SetLength(Result, 0);
    Exit;
  end;
  SetLength(Result, Len);
  if Len > 0 then
    Move(AEncoded[5], Result[0], Len);
end;

class function TGrpcWebStub.ReflectionListServices: TArray<string>;
begin
  Result := ['grpc.reflection.v1.ServerReflection', 'dext.health.v1.Health',
    'dext.gateway.v1.Proxy'];
end;

class function TGrpcWebStub.ReflectionHasService(const AName: string): Boolean;
var
  S: string;
begin
  Result := False;
  for S in ReflectionListServices do
    if SameText(S, AName) then
      Exit(True);
end;

{ TTlsHotReloadStub }

constructor TTlsHotReloadStub.Create(const ACertPath: string);
begin
  inherited Create;
  FPath := ACertPath;
  FReloadCount := 0;
  FLastHash := '';
end;

function TTlsHotReloadStub.NotifyFileChanged: Integer;
begin
  Inc(FReloadCount);
  if Assigned(FOnReloaded) then
    FOnReloaded(FPath, FReloadCount);
  Result := FReloadCount;
end;

function TTlsHotReloadStub.NotifyContent(const APemOrBytes: string): Integer;
var
  Hash: string;
begin
  Hash := THashSHA2.GetHashString(APemOrBytes);
  if Hash = FLastHash then
    Exit(FReloadCount);
  FLastHash := Hash;
  Result := NotifyFileChanged;
end;

{ THttp3Stub }

class function THttp3Stub.AltSvcHeader(APort: Integer): string;
begin
  Result := Format('h3=":%d"; ma=86400', [APort]);
end;

class function THttp3Stub.IsSupportedOnPlatform: Boolean;
begin
{$IFDEF MSWINDOWS}
  Result := False; // experimental; advertise only until QUIC engine lands
{$ELSE}
  Result := False;
{$ENDIF}
end;

class function THttp3Stub.ConnectionInfo(APort: Integer): THttp3ConnectionInfo;
begin
  Result.Port := APort;
  Result.AltSvc := AltSvcHeader(APort);
  Result.Alpn := 'h3';
end;

{ TContractTestStub }

constructor TContractTestStub.Create;
begin
  inherited Create;
  FResults := TCollections.CreateList<string>;
  FInteractions := TCollections.CreateList<TContractInteraction>;
end;

function TContractTestStub.VerifyInteraction(const AProvider, AConsumer,
  AInteraction: string): Boolean;
begin
  Result := (AProvider <> '') and (AConsumer <> '') and (AInteraction <> '');
  if Result then
    FResults.Add(AProvider + '<-' + AConsumer + ':' + AInteraction);
end;

function TContractTestStub.AddInteraction(const AProvider, AConsumer, ARequest,
  AResponse: string): Integer;
var
  I: TContractInteraction;
begin
  I.Provider := AProvider;
  I.Consumer := AConsumer;
  I.Request := ARequest;
  I.Response := AResponse;
  FInteractions.Add(I);
  Result := FInteractions.Count;
end;

function TContractTestStub.Match(const AProvider, ARequest: string;
  out AResponse: string): Boolean;
var
  I: TContractInteraction;
begin
  AResponse := '';
  for I in FInteractions do
    if SameText(I.Provider, AProvider) and (I.Request = ARequest) then
    begin
      AResponse := I.Response;
      Exit(True);
    end;
  Result := False;
end;

function TContractTestStub.ToJson: string;
var
  Root: TJSONObject;
  Arr: TJSONArray;
  I: TContractInteraction;
  Obj: TJSONObject;
begin
  Root := TJSONObject.Create;
  Arr := TJSONArray.Create;
  try
    for I in FInteractions do
    begin
      Obj := TJSONObject.Create;
      Obj.AddPair('provider', I.Provider);
      Obj.AddPair('consumer', I.Consumer);
      Obj.AddPair('request', I.Request);
      Obj.AddPair('response', I.Response);
      Arr.AddElement(Obj);
    end;
    Root.AddPair('interactions', Arr);
    Result := Root.ToJSON;
  finally
    Root.Free;
  end;
end;

class function TContractTestStub.FromJson(const AJson: string): TContractTestStub;
var
  Root: TJSONObject;
  Arr: TJSONArray;
  Item: TJSONValue;
  Obj: TJSONObject;
begin
  Result := TContractTestStub.Create;
  Root := TJSONObject.ParseJSONValue(AJson) as TJSONObject;
  if Root = nil then
    Exit;
  try
    Arr := Root.GetValue('interactions') as TJSONArray;
    if Arr = nil then
      Exit;
    for Item in Arr do
    begin
      Obj := Item as TJSONObject;
      if Obj = nil then
        Continue;
      Result.AddInteraction(
        Obj.GetValue('provider').Value,
        Obj.GetValue('consumer').Value,
        Obj.GetValue('request').Value,
        Obj.GetValue('response').Value);
    end;
  finally
    Root.Free;
  end;
end;

{ TDevTunnelStub }

constructor TDevTunnelStub.Create;
begin
  inherited Create;
  FLeases := TCollections.CreateDictionary<Integer, TDevTunnelLease>;
end;

class function TDevTunnelStub.LocalUrl(APort: Integer): string;
begin
  Result := Format('https://localhost.dext.tunnel/%d', [APort]);
end;

function TDevTunnelStub.Reserve(APort: Integer): TDevTunnelLease;
begin
  Result.Port := APort;
  Result.PublicUrl := LocalUrl(APort);
  Result.LocalUrl := Format('http://127.0.0.1:%d', [APort]);
  Result.Active := True;
  FLeases.AddOrSetValue(APort, Result);
end;

function TDevTunnelStub.Stop(APort: Integer): Boolean;
var
  L: TDevTunnelLease;
begin
  Result := FLeases.TryGetValue(APort, L);
  if Result then
  begin
    L.Active := False;
    FLeases.AddOrSetValue(APort, L);
  end;
end;

function TDevTunnelStub.IsActive(APort: Integer): Boolean;
var
  L: TDevTunnelLease;
begin
  Result := FLeases.TryGetValue(APort, L) and L.Active;
end;

end.
