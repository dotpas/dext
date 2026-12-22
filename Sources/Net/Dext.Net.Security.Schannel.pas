{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{           Licensed under the Apache License, Version 2.0 (the "License"); }
{           you may not use this file except in compliance with the License.}
{           You may obtain a copy of the License at                         }
{                                                                           }
{               http://www.apache.org/licenses/LICENSE-2.0                  }
{                                                                           }
{           Unless required by applicable law or agreed to in writing,      }
{           software distributed under the License is distributed on an     }
{           "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND,    }
{           either express or implied. See the License for the specific     }
{           language governing permissions and limitations under the        }
{           License.                                                        }
{                                                                           }
{***************************************************************************}
unit Dext.Net.Security.Schannel;

interface

{$IFDEF MSWINDOWS}

uses
  System.SysUtils,
  System.Classes,
  Winapi.Windows,
  Dext.Net.Security;

type
  HCERTSTORE = THandle;
  PCCERT_CONTEXT = Pointer;

  EDextSchannelException = class(Exception);

  TDextSchannelCredHandle = record
    dwLower: ULONG_PTR;
    dwUpper: ULONG_PTR;
  end;

  /// <summary>Server TLS engine backed by Windows Schannel.</summary>
  TDextSchannelTLSEngine = class(TInterfacedObject, IDextTLSEngine)
  private
    FCred: TDextSchannelCredHandle;
    FCtx: TDextSchannelCredHandle;
    FCtxValid: Boolean;
    FHandshakeCompleted: Boolean;
    FIncoming: TBytes;
    FOutgoing: TBytes;
    FOutgoingStart: Integer;
    FPlain: TBytes;
    FPlainStart: Integer;
    FVersion: string;
    FCipher: string;
    FGroup: string;
    FLastIOStatus: TDextTLSIOStatus;
    FLastError: NativeUInt;
    procedure AppendBytes(var ADest: TBytes; const ASrc: Pointer; ACount: Integer);
    procedure CaptureNegotiated;
    function DecryptAvailable: Boolean;
  public
    constructor Create(const ACred: TDextSchannelCredHandle);
    destructor Destroy; override;
    function EncryptedIncoming(const ABuffer: Pointer; ACount: Integer): Integer;
    function PlaintextRead(const ABuffer: Pointer; ACount: Integer): Integer;
    function PlaintextWrite(const ABuffer: Pointer; ACount: Integer): Integer;
    function EncryptedOutgoing(const ABuffer: Pointer; ACount: Integer): Integer;
    function DoHandshake: TDextTLSEngineStatus;
    function IsHandshakeCompleted: Boolean;
    function GetNegotiatedALPN: string;
    function GetNegotiatedVersion: string;
    function GetNegotiatedCipher: string;
    function GetNegotiatedGroup: string;
    function GetLastIOStatus: TDextTLSIOStatus;
    function GetLastErrorCode: NativeUInt;
    function GetPendingEncryptedBytes: NativeInt;
    function Shutdown: TDextTLSIOStatus;
  end;

  /// <summary>Loads one server certificate and shares the Schannel credential.</summary>
  TDextSchannelContextProvider = class(TInterfacedObject, IDextTLSContextProvider)
  private
    FOptions: TDextTLSOptions;
    FStore: HCERTSTORE;
    FCert: Pointer;
    FCred: TDextSchannelCredHandle;
    FCredValid: Boolean;
    procedure LoadCertificate;
  public
    constructor Create(const AOptions: TDextTLSOptions);
    destructor Destroy; override;
    function CreateEngine(AMode: TDextTLSMode): IDextTLSEngine;
    function GetOptions: TDextTLSOptions;
  end;

{$ENDIF}

implementation

{$IFDEF MSWINDOWS}

type
  CRYPT_HASH_BLOB = record
    cbData: DWORD;
    pbData: PByte;
  end;

function CertOpenStore(lpszStoreProvider: LPCSTR; dwEncodingType: DWORD;
  hCryptProv: Pointer; dwFlags: DWORD; pvPara: Pointer): HCERTSTORE; stdcall;
  external 'crypt32.dll' name 'CertOpenStore';
function CertFindCertificateInStore(hCertStore: HCERTSTORE; dwCertEncodingType: DWORD;
  dwFindFlags: DWORD; dwFindType: DWORD; pvFindPara: Pointer;
  pPrevCertContext: PCCERT_CONTEXT): PCCERT_CONTEXT; stdcall;
  external 'crypt32.dll' name 'CertFindCertificateInStore';
function CertGetCertificateContextProperty(pCertContext: PCCERT_CONTEXT;
  dwPropId: DWORD; pvData: Pointer; var pcbData: DWORD): BOOL; stdcall;
  external 'crypt32.dll' name 'CertGetCertificateContextProperty';
function CertFreeCertificateContext(pCertContext: PCCERT_CONTEXT): BOOL; stdcall;
  external 'crypt32.dll' name 'CertFreeCertificateContext';
function CertCloseStore(hCertStore: HCERTSTORE; dwFlags: DWORD): BOOL; stdcall;
  external 'crypt32.dll' name 'CertCloseStore';

const
  CERT_STORE_PROV_SYSTEM_W = LPCSTR(10);

const
  UNISP_NAME = 'Microsoft Unified Security Protocol Provider';
  SECPKG_CRED_INBOUND = 1;
  SCHANNEL_CRED_VERSION = 4;
  SCH_CRED_NO_SYSTEM_MAPPER = $00000002;
  SP_PROT_TLS1_2_SERVER = $00000400;
  SP_PROT_TLS1_3_SERVER = $00001000;
  ASC_REQ_SEQUENCE_DETECT = $00000008;
  ASC_REQ_REPLAY_DETECT = $00000004;
  ASC_REQ_CONFIDENTIALITY = $00000010;
  ASC_REQ_EXTENDED_ERROR = $00004000;
  ASC_REQ_ALLOCATE_MEMORY = $00000100;
  ASC_REQ_STREAM = $00008000;
  SEC_E_OK = HRESULT(0);
  SEC_I_CONTINUE_NEEDED = HRESULT($00090312);
  SEC_E_INCOMPLETE_MESSAGE = HRESULT($80090318);
  SEC_I_CONTEXT_EXPIRED = HRESULT($00090317);
  SECBUFFER_EMPTY = 0;
  SECBUFFER_DATA = 1;
  SECBUFFER_TOKEN = 2;
  SECBUFFER_EXTRA = 5;
  SECBUFFER_STREAM_TRAILER = 6;
  SECBUFFER_STREAM_HEADER = 7;
  SECBUFFER_VERSION = 0;
  SECPKG_ATTR_STREAM_SIZES = 4;
  SECPKG_ATTR_CONNECTION_INFO = 90;
  SECURITY_NATIVE_DREP = $10;
  CERT_FIND_HASH = $00010000;
  CERT_FIND_ANY = 0;
  X509_ASN_ENCODING = $00000001;
  PKCS_7_ASN_ENCODING = $00010000;
  CERT_KEY_PROV_INFO_PROP_ID = 2;
  CERT_SYSTEM_STORE_CURRENT_USER = $00010000;
  CERT_SYSTEM_STORE_LOCAL_MACHINE = $00020000;
  CERT_STORE_READONLY_FLAG = $00008000;

type
  PSecHandle = ^TDextSchannelCredHandle;

  TSecBuffer = record
    cbBuffer: ULONG;
    BufferType: ULONG;
    pvBuffer: Pointer;
  end;
  PSecBuffer = ^TSecBuffer;

  TSecBufferDesc = record
    ulVersion: ULONG;
    cBuffers: ULONG;
    pBuffers: PSecBuffer;
  end;
  PSecBufferDesc = ^TSecBufferDesc;

  TSecPkgContext_StreamSizes = record
    cbHeader: ULONG;
    cbTrailer: ULONG;
    cbMaximumMessage: ULONG;
    cBuffers: ULONG;
    cbBlockSize: ULONG;
  end;

  TSecPkgContext_ConnectionInfo = record
    dwProtocol: DWORD;
    aiCipher: DWORD;
    dwCipherStrength: DWORD;
    aiHash: DWORD;
    dwHashStrength: DWORD;
    aiExch: DWORD;
    dwExchStrength: DWORD;
  end;

  SCHANNEL_CRED = record
    dwVersion: DWORD;
    cCreds: DWORD;
    paCred: Pointer;
    hRootStore: HCERTSTORE;
    cMappers: DWORD;
    aphMappers: Pointer;
    cSupportedAlgs: DWORD;
    palgSupportedAlgs: Pointer;
    grbitEnabledProtocols: DWORD;
    dwMinimumCipherStrength: DWORD;
    dwMaximumCipherStrength: DWORD;
    dwSessionLifespan: DWORD;
    dwFlags: DWORD;
    dwCredFormat: DWORD;
  end;

  TAcquireCredentialsHandleW = function(pszPrincipal: PWideChar; pszPackage: PWideChar;
    fCredentialUse: ULONG; pvLogonId: Pointer; pAuthData: Pointer; pGetKeyFn: Pointer;
    pvGetKeyArgument: Pointer; phCredential: PSecHandle; ptsExpiry: Pointer): HRESULT; stdcall;
  TAcceptSecurityContext = function(phCredential: PSecHandle; phContext: PSecHandle;
    pInput: PSecBufferDesc; fContextReq: ULONG; TargetDataRep: ULONG; phNewContext: PSecHandle;
    pOutput: PSecBufferDesc; pfContextAttr: PULONG; ptsExpiry: Pointer): HRESULT; stdcall;
  TDeleteSecurityContext = function(phContext: PSecHandle): HRESULT; stdcall;
  TFreeCredentialsHandle = function(phCredential: PSecHandle): HRESULT; stdcall;
  TFreeContextBuffer = function(pvContextBuffer: Pointer): HRESULT; stdcall;
  TQueryContextAttributesW = function(phContext: PSecHandle; ulAttribute: ULONG;
    pBuffer: Pointer): HRESULT; stdcall;
  TDecryptMessage = function(phContext: PSecHandle; pMessage: PSecBufferDesc;
    MessageSeqNo: ULONG; pfQOP: PULONG): HRESULT; stdcall;
  TEncryptMessage = function(phContext: PSecHandle; fQOP: ULONG; pMessage: PSecBufferDesc;
    MessageSeqNo: ULONG): HRESULT; stdcall;

var
  GSecur32: HMODULE;
  AcquireCredentialsHandleW: TAcquireCredentialsHandleW;
  AcceptSecurityContext: TAcceptSecurityContext;
  DeleteSecurityContext: TDeleteSecurityContext;
  FreeCredentialsHandle: TFreeCredentialsHandle;
  FreeContextBuffer: TFreeContextBuffer;
  QueryContextAttributesW: TQueryContextAttributesW;
  DecryptMessage: TDecryptMessage;
  EncryptMessage: TEncryptMessage;

procedure LoadSchannel;
begin
  if GSecur32 <> 0 then
    Exit;
  GSecur32 := LoadLibrary('secur32.dll');
  if GSecur32 = 0 then
    raise EDextSchannelException.Create('secur32.dll could not be loaded');
  @AcquireCredentialsHandleW := GetProcAddress(GSecur32, 'AcquireCredentialsHandleW');
  @AcceptSecurityContext := GetProcAddress(GSecur32, 'AcceptSecurityContext');
  @DeleteSecurityContext := GetProcAddress(GSecur32, 'DeleteSecurityContext');
  @FreeCredentialsHandle := GetProcAddress(GSecur32, 'FreeCredentialsHandle');
  @FreeContextBuffer := GetProcAddress(GSecur32, 'FreeContextBuffer');
  @QueryContextAttributesW := GetProcAddress(GSecur32, 'QueryContextAttributesW');
  @DecryptMessage := GetProcAddress(GSecur32, 'DecryptMessage');
  @EncryptMessage := GetProcAddress(GSecur32, 'EncryptMessage');
  if not Assigned(AcquireCredentialsHandleW) or not Assigned(AcceptSecurityContext) or
     not Assigned(DecryptMessage) or not Assigned(EncryptMessage) or
     not Assigned(QueryContextAttributesW) then
    raise EDextSchannelException.Create('Schannel entry points are missing');
end;

function ProtocolName(AProtocol: DWORD): string;
begin
  if (AProtocol and $00003000) <> 0 then
    Result := 'TLSv1.3'
  else if (AProtocol and $00000C00) <> 0 then
    Result := 'TLSv1.2'
  else if (AProtocol and $00000300) <> 0 then
    Result := 'TLSv1.1'
  else if (AProtocol and $000000C0) <> 0 then
    Result := 'TLSv1.0'
  else
    Result := '';
end;

function CipherName(ACipher, AStrength: DWORD): string;
begin
  case ACipher of
    $6610: Result := 'AES_256';
    $660E: Result := 'AES_128';
    $6603: Result := '3DES';
    $6801: Result := 'RC4';
  else
    if ACipher = 0 then
      Result := ''
    else
      Result := 'ALG_' + IntToHex(ACipher, 4);
  end;
  if (Result <> '') and (AStrength > 0) then
    Result := Result + '_' + IntToStr(AStrength);
end;

function HexToBytes(const AHex: string): TBytes;
var
  Clean: string;
  I: Integer;
begin
  Clean := AHex.Replace(' ', '').Replace(':', '');
  SetLength(Result, Length(Clean) div 2);
  for I := 0 to High(Result) do
    Result[I] := Byte(StrToInt('$' + Copy(Clean, I * 2 + 1, 2)));
end;

function CertHasPrivateKey(ACert: PCCERT_CONTEXT): Boolean;
var
  Size: DWORD;
begin
  Size := 0;
  Result := CertGetCertificateContextProperty(ACert, CERT_KEY_PROV_INFO_PROP_ID, nil, Size);
end;

{ TDextSchannelContextProvider }

procedure TDextSchannelContextProvider.LoadCertificate;
var
  StoreName: string;
  Hash: TBytes;
  Blob: CRYPT_HASH_BLOB;
  Cred: SCHANNEL_CRED;
  CertPtr: PCCERT_CONTEXT;
  Status: HRESULT;
  Expiry: TTimeStamp;
begin
  LoadSchannel;
  StoreName := FOptions.StoreName;
  if StoreName = '' then
    StoreName := 'MY';
  FStore := CertOpenStore(CERT_STORE_PROV_SYSTEM_W, 0, nil,
    CERT_SYSTEM_STORE_CURRENT_USER or CERT_STORE_READONLY_FLAG, PWideChar(StoreName));
  if FStore = 0 then
    FStore := CertOpenStore(CERT_STORE_PROV_SYSTEM_W, 0, nil,
      CERT_SYSTEM_STORE_LOCAL_MACHINE or CERT_STORE_READONLY_FLAG, PWideChar(StoreName));
  if FStore = 0 then
    raise EDextSchannelException.Create('Certificate store ' + StoreName + ' could not be opened');

  if FOptions.CertHash <> '' then
  begin
    Hash := HexToBytes(FOptions.CertHash);
    if Length(Hash) = 0 then
      raise EDextSchannelException.Create('SslCertHash is empty');
    Blob.cbData := Length(Hash);
    Blob.pbData := @Hash[0];
    FCert := CertFindCertificateInStore(FStore, X509_ASN_ENCODING or PKCS_7_ASN_ENCODING,
      0, CERT_FIND_HASH, @Blob, nil);
  end
  else
  begin
    FCert := nil;
    repeat
      FCert := CertFindCertificateInStore(FStore, X509_ASN_ENCODING or PKCS_7_ASN_ENCODING,
        0, CERT_FIND_ANY, nil, FCert);
    until (FCert = nil) or CertHasPrivateKey(FCert);
  end;
  if FCert = nil then
    raise EDextSchannelException.Create('No Schannel server certificate with a private key was found');

  FillChar(Cred, SizeOf(Cred), 0);
  Cred.dwVersion := SCHANNEL_CRED_VERSION;
  Cred.cCreds := 1;
  CertPtr := FCert;
  Cred.paCred := @CertPtr;
  Cred.grbitEnabledProtocols := SP_PROT_TLS1_2_SERVER or SP_PROT_TLS1_3_SERVER;
  Cred.dwFlags := SCH_CRED_NO_SYSTEM_MAPPER;
  FillChar(FCred, SizeOf(FCred), 0);
  Status := AcquireCredentialsHandleW(nil, UNISP_NAME, SECPKG_CRED_INBOUND, nil,
    @Cred, nil, nil, @FCred, @Expiry);
  if Status <> SEC_E_OK then
    raise EDextSchannelException.CreateFmt('AcquireCredentialsHandle failed: 0x%s',
      [IntToHex(Integer(Status), 8)]);
  FCredValid := True;
end;

constructor TDextSchannelContextProvider.Create(const AOptions: TDextTLSOptions);
begin
  inherited Create;
  FOptions := AOptions;
  FStore := 0;
  FCert := nil;
  FCredValid := False;
  FillChar(FCred, SizeOf(FCred), 0);
  LoadCertificate;
end;

destructor TDextSchannelContextProvider.Destroy;
begin
  if FCredValid and Assigned(FreeCredentialsHandle) then
    FreeCredentialsHandle(@FCred);
  if FCert <> nil then
    CertFreeCertificateContext(FCert);
  if FStore <> 0 then
    CertCloseStore(FStore, 0);
  inherited;
end;

function TDextSchannelContextProvider.CreateEngine(AMode: TDextTLSMode): IDextTLSEngine;
begin
  if AMode <> tlsmServer then
    raise EDextSchannelException.Create('Schannel IOCP TLS is a server engine');
  Result := TDextSchannelTLSEngine.Create(FCred);
end;

function TDextSchannelContextProvider.GetOptions: TDextTLSOptions;
begin
  Result := FOptions;
end;

{ TDextSchannelTLSEngine }

constructor TDextSchannelTLSEngine.Create(const ACred: TDextSchannelCredHandle);
begin
  inherited Create;
  FCred := ACred;
  FillChar(FCtx, SizeOf(FCtx), 0);
  FCtxValid := False;
  FHandshakeCompleted := False;
  FOutgoingStart := 0;
  FPlainStart := 0;
  FLastIOStatus := tlsIOOk;
  FLastError := 0;
end;

destructor TDextSchannelTLSEngine.Destroy;
begin
  if FCtxValid and Assigned(DeleteSecurityContext) then
    DeleteSecurityContext(@FCtx);
  inherited;
end;

procedure TDextSchannelTLSEngine.AppendBytes(var ADest: TBytes; const ASrc: Pointer;
  ACount: Integer);
var
  Old: Integer;
begin
  if (ASrc = nil) or (ACount <= 0) then
    Exit;
  Old := Length(ADest);
  SetLength(ADest, Old + ACount);
  Move(ASrc^, ADest[Old], ACount);
end;

procedure TDextSchannelTLSEngine.CaptureNegotiated;
var
  Info: TSecPkgContext_ConnectionInfo;
begin
  FillChar(Info, SizeOf(Info), 0);
  if QueryContextAttributesW(@FCtx, SECPKG_ATTR_CONNECTION_INFO, @Info) <> SEC_E_OK then
    Exit;
  FVersion := ProtocolName(Info.dwProtocol);
  FCipher := CipherName(Info.aiCipher, Info.dwCipherStrength);
  // Schannel connection info reports the key-exchange strength, not a named group.
  if Info.dwExchStrength > 0 then
    FGroup := IntToStr(Info.dwExchStrength)
  else
    FGroup := '';
end;

function TDextSchannelTLSEngine.DecryptAvailable: Boolean;
var
  Buffers: array[0..3] of TSecBuffer;
  Desc: TSecBufferDesc;
  Status: HRESULT;
  I, Extra: Integer;
  DataPtr: Pointer;
  DataLen: Integer;
begin
  Result := True;
  while Length(FIncoming) > 0 do
  begin
    FillChar(Buffers, SizeOf(Buffers), 0);
    Buffers[0].BufferType := SECBUFFER_DATA;
    Buffers[0].pvBuffer := @FIncoming[0];
    Buffers[0].cbBuffer := Length(FIncoming);
    Buffers[1].BufferType := SECBUFFER_EMPTY;
    Buffers[2].BufferType := SECBUFFER_EMPTY;
    Buffers[3].BufferType := SECBUFFER_EMPTY;
    Desc.ulVersion := SECBUFFER_VERSION;
    Desc.cBuffers := 4;
    Desc.pBuffers := @Buffers[0];
    Status := DecryptMessage(@FCtx, @Desc, 0, nil);
    if Status = SEC_E_INCOMPLETE_MESSAGE then
      Exit;
    if Status = SEC_I_CONTEXT_EXPIRED then
    begin
      FLastIOStatus := tlsIOClosed;
      Exit(False);
    end;
    if Status <> SEC_E_OK then
    begin
      FLastError := NativeUInt(Status);
      FLastIOStatus := tlsIOError;
      Exit(False);
    end;
    DataPtr := nil;
    DataLen := 0;
    Extra := 0;
    for I := 0 to 3 do
    begin
      if Buffers[I].BufferType = SECBUFFER_DATA then
      begin
        DataPtr := Buffers[I].pvBuffer;
        DataLen := Buffers[I].cbBuffer;
      end
      else if Buffers[I].BufferType = SECBUFFER_EXTRA then
        Extra := Buffers[I].cbBuffer;
    end;
    AppendBytes(FPlain, DataPtr, DataLen);
    if Extra > 0 then
    begin
      Move(FIncoming[Length(FIncoming) - Extra], FIncoming[0], Extra);
      SetLength(FIncoming, Extra);
    end
    else
      FIncoming := nil;
  end;
end;

function TDextSchannelTLSEngine.EncryptedIncoming(const ABuffer: Pointer;
  ACount: Integer): Integer;
begin
  AppendBytes(FIncoming, ABuffer, ACount);
  Result := ACount;
end;

function TDextSchannelTLSEngine.PlaintextRead(const ABuffer: Pointer;
  ACount: Integer): Integer;
var
  Avail: Integer;
begin
  Avail := Length(FPlain) - FPlainStart;
  if Avail <= 0 then
    Exit(0);
  if ACount < Avail then
    Result := ACount
  else
    Result := Avail;
  Move(FPlain[FPlainStart], ABuffer^, Result);
  Inc(FPlainStart, Result);
  if FPlainStart >= Length(FPlain) then
  begin
    FPlain := nil;
    FPlainStart := 0;
  end;
end;

function TDextSchannelTLSEngine.PlaintextWrite(const ABuffer: Pointer;
  ACount: Integer): Integer;
var
  Sizes: TSecPkgContext_StreamSizes;
  Packet: TBytes;
  Buffers: array[0..3] of TSecBuffer;
  Desc: TSecBufferDesc;
  Status: HRESULT;
  Offset: Integer;
  Chunk: Integer;
begin
  Result := 0;
  if (not FHandshakeCompleted) or (ACount <= 0) then
    Exit;
  if QueryContextAttributesW(@FCtx, SECPKG_ATTR_STREAM_SIZES, @Sizes) <> SEC_E_OK then
    Exit;
  Offset := 0;
  while Offset < ACount do
  begin
    Chunk := ACount - Offset;
    if Chunk > Integer(Sizes.cbMaximumMessage) then
      Chunk := Integer(Sizes.cbMaximumMessage);
    SetLength(Packet, Integer(Sizes.cbHeader) + Chunk + Integer(Sizes.cbTrailer));
    Move(PByte(ABuffer)[Offset], Packet[Sizes.cbHeader], Chunk);
    FillChar(Buffers, SizeOf(Buffers), 0);
    Buffers[0].BufferType := SECBUFFER_STREAM_HEADER;
    Buffers[0].pvBuffer := @Packet[0];
    Buffers[0].cbBuffer := Sizes.cbHeader;
    Buffers[1].BufferType := SECBUFFER_DATA;
    Buffers[1].pvBuffer := @Packet[Sizes.cbHeader];
    Buffers[1].cbBuffer := Chunk;
    Buffers[2].BufferType := SECBUFFER_STREAM_TRAILER;
    Buffers[2].pvBuffer := @Packet[Integer(Sizes.cbHeader) + Chunk];
    Buffers[2].cbBuffer := Sizes.cbTrailer;
    Buffers[3].BufferType := SECBUFFER_EMPTY;
    Desc.ulVersion := SECBUFFER_VERSION;
    Desc.cBuffers := 4;
    Desc.pBuffers := @Buffers[0];
    Status := EncryptMessage(@FCtx, 0, @Desc, 0);
    if Status <> SEC_E_OK then
    begin
      FLastError := NativeUInt(Status);
      FLastIOStatus := tlsIOError;
      Exit(Result);
    end;
    AppendBytes(FOutgoing, @Packet[0],
      Integer(Buffers[0].cbBuffer + Buffers[1].cbBuffer + Buffers[2].cbBuffer));
    Inc(Offset, Chunk);
    Inc(Result, Chunk);
  end;
end;

function TDextSchannelTLSEngine.EncryptedOutgoing(const ABuffer: Pointer;
  ACount: Integer): Integer;
var
  Avail: Integer;
begin
  Avail := Length(FOutgoing) - FOutgoingStart;
  if Avail <= 0 then
    Exit(0);
  if ACount < Avail then
    Result := ACount
  else
    Result := Avail;
  Move(FOutgoing[FOutgoingStart], ABuffer^, Result);
  Inc(FOutgoingStart, Result);
  if FOutgoingStart >= Length(FOutgoing) then
  begin
    FOutgoing := nil;
    FOutgoingStart := 0;
  end;
end;

function TDextSchannelTLSEngine.DoHandshake: TDextTLSEngineStatus;
var
  InBuffers: array[0..1] of TSecBuffer;
  OutBuffers: array[0..1] of TSecBuffer;
  InDesc, OutDesc: TSecBufferDesc;
  Status: HRESULT;
  Attr: ULONG;
  Expiry: TTimeStamp;
  CtxPtr: PSecHandle;
  Extra: Integer;
  I: Integer;
begin
  if FHandshakeCompleted then
  begin
    if not DecryptAvailable then
      Exit(tlsError);
    Exit(tlsHandshakeCompleted);
  end;
  if Length(FIncoming) = 0 then
    Exit(tlsHandshakeNeedRead);

  FillChar(InBuffers, SizeOf(InBuffers), 0);
  InBuffers[0].BufferType := SECBUFFER_TOKEN;
  InBuffers[0].pvBuffer := @FIncoming[0];
  InBuffers[0].cbBuffer := Length(FIncoming);
  InBuffers[1].BufferType := SECBUFFER_EMPTY;
  InDesc.ulVersion := SECBUFFER_VERSION;
  InDesc.cBuffers := 2;
  InDesc.pBuffers := @InBuffers[0];

  FillChar(OutBuffers, SizeOf(OutBuffers), 0);
  OutBuffers[0].BufferType := SECBUFFER_TOKEN;
  OutBuffers[1].BufferType := SECBUFFER_EMPTY;
  OutDesc.ulVersion := SECBUFFER_VERSION;
  OutDesc.cBuffers := 2;
  OutDesc.pBuffers := @OutBuffers[0];

  if FCtxValid then
    CtxPtr := @FCtx
  else
    CtxPtr := nil;
  Attr := 0;
  Status := AcceptSecurityContext(@FCred, CtxPtr, @InDesc,
    ASC_REQ_SEQUENCE_DETECT or ASC_REQ_REPLAY_DETECT or ASC_REQ_CONFIDENTIALITY or
    ASC_REQ_EXTENDED_ERROR or ASC_REQ_ALLOCATE_MEMORY or ASC_REQ_STREAM,
    SECURITY_NATIVE_DREP, @FCtx, @OutDesc, @Attr, @Expiry);
  FCtxValid := True;

  if (OutBuffers[0].cbBuffer > 0) and (OutBuffers[0].pvBuffer <> nil) then
  begin
    AppendBytes(FOutgoing, OutBuffers[0].pvBuffer, OutBuffers[0].cbBuffer);
    FreeContextBuffer(OutBuffers[0].pvBuffer);
  end;

  if Status = SEC_E_INCOMPLETE_MESSAGE then
    Exit(tlsHandshakeNeedRead);

  Extra := 0;
  for I := 0 to 1 do
    if InBuffers[I].BufferType = SECBUFFER_EXTRA then
      Extra := InBuffers[I].cbBuffer;
  if Extra > 0 then
  begin
    Move(FIncoming[Length(FIncoming) - Extra], FIncoming[0], Extra);
    SetLength(FIncoming, Extra);
  end
  else if Status <> SEC_E_INCOMPLETE_MESSAGE then
    FIncoming := nil;

  if Status = SEC_I_CONTINUE_NEEDED then
  begin
    if Length(FOutgoing) > FOutgoingStart then
      Exit(tlsHandshakeNeedWrite);
    Exit(tlsHandshakeNeedRead);
  end;
  if Status <> SEC_E_OK then
  begin
    FLastError := NativeUInt(Status);
    Exit(tlsError);
  end;

  FHandshakeCompleted := True;
  CaptureNegotiated;
  if not DecryptAvailable then
    Exit(tlsError);
  Result := tlsHandshakeCompleted;
end;

function TDextSchannelTLSEngine.IsHandshakeCompleted: Boolean;
begin
  Result := FHandshakeCompleted;
end;

function TDextSchannelTLSEngine.GetNegotiatedALPN: string;
begin
  Result := '';
end;

function TDextSchannelTLSEngine.GetNegotiatedVersion: string;
begin
  Result := FVersion;
end;

function TDextSchannelTLSEngine.GetNegotiatedCipher: string;
begin
  Result := FCipher;
end;

function TDextSchannelTLSEngine.GetNegotiatedGroup: string;
begin
  Result := FGroup;
end;

function TDextSchannelTLSEngine.GetLastIOStatus: TDextTLSIOStatus;
begin
  Result := FLastIOStatus;
end;

function TDextSchannelTLSEngine.GetLastErrorCode: NativeUInt;
begin
  Result := FLastError;
end;

function TDextSchannelTLSEngine.GetPendingEncryptedBytes: NativeInt;
begin
  Result := Length(FOutgoing) - FOutgoingStart;
end;

function TDextSchannelTLSEngine.Shutdown: TDextTLSIOStatus;
begin
  Result := tlsIOClosed;
end;

{$ENDIF}

end.
