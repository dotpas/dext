{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2025 Cesar Romero & Dext Contributors             }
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
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-06-17                                                      }
{                                                                           }
{  High-performance Windows IOCP socket engine implementation.              }
{                                                                           }
{***************************************************************************}
unit Dext.Server.Iocp;

interface

{$IFDEF MSWINDOWS}
uses
  System.Classes,
  System.SysUtils,
  System.SyncObjs,
  System.Generics.Defaults,
  Winapi.Windows,
  Winapi.WinSock2,
  Dext.Threading.ProcessorGroups,
  Dext.Server.Engine.Types,
  Dext.Server.Engine.Interfaces,
  Dext.Server.Iocp.HttpParser,
  Dext.Collections.Dict,
  Dext.Core.Span,
  Dext.Http.Safety,
  Dext.Net.Security,
  Dext.Net.Security.Schannel,
  Dext.Server.RequestTimeouts;


type
  TDextIocpEngine = class;

  /// <summary>
  ///   Raw connection implementation wrapper for IOCP sockets.
  /// </summary>
  /// <summary>
  ///   Raw connection implementation wrapper for IOCP sockets.
  /// </summary>
  TDextIocpConnection = class(TInterfacedObject, IDextServerConnection,
    IDextTransportConnection, IDextTlsInfo)
  private
    FConnectionId: UInt64;
    FSocket: TSocket;
    FRemoteAddress: string;
    FRemotePort: Word;
    FLocalPort: Word;
    FTLS: IDextTLSEngine;
  public
    /// <summary>Initializes a new IOCP connection wrapper.</summary>
    /// <param name="ASocket">The raw socket descriptor.</param>
    /// <param name="ARemoteAddress">The client IP address.</param>
    /// <param name="ARemotePort">The client port.</param>
    /// <param name="ALocalPort">The local server listening port.</param>
    constructor Create(ASocket: TSocket; const ARemoteAddress: string; ARemotePort, ALocalPort: Word);
    procedure Init(ASocket: TSocket; const ARemoteAddress: string; ARemotePort, ALocalPort: Word);
    /// <summary>Cleans up connection resources.</summary>
    destructor Destroy; override;
    
    /// <summary>Returns the unique connection identifier.</summary>
    function GetConnectionId: UInt64;
    /// <summary>Returns the remote client's IP address.</summary>
    function GetRemoteAddress: string;
    /// <summary>Returns the remote client's port.</summary>
    function GetRemotePort: Word;
    /// <summary>Returns the local listening port.</summary>
    function GetLocalPort: Word;
    /// <summary>Indicates if the connection is encrypted (SSL/TLS).</summary>
    function IsSecure: Boolean;
    /// <summary>True while the client socket is still open.</summary>
    function IsConnected: Boolean;
    /// <summary>Negotiated TLS version, or empty when the socket is plain.</summary>
    function GetTlsVersion: string;
    /// <summary>Negotiated TLS cipher, or empty when the socket is plain.</summary>
    function GetTlsCipher: string;
    /// <summary>Negotiated group or key-exchange strength, or empty when unavailable.</summary>
    function GetTlsGroup: string;
    /// <summary>Attaches the Schannel engine after the handshake starts.</summary>
    procedure SetTls(const ATls: IDextTLSEngine);
    /// <summary>Closes the connection.</summary>
    procedure Close;

    /// <summary>Sends a byte array to the client.</summary>
    procedure Send(const ABuffer: TBytes); overload;
    /// <summary>Sends a span of bytes to the client.</summary>
    procedure Send(const ASpan: TByteSpan); overload;

    /// <summary>Checks if connection upgrade is supported.</summary>
    function SupportsUpgrade: Boolean;
    /// <summary>Upgrades the active connection to WebSockets.</summary>
    function UpgradeToWebSocket: IDextWebSocketConnection;
  end;

  TDextReadOnlyBytesStream = class(TCustomMemoryStream)
  public
    constructor Create(const ABytes: TBytes; AOffset, ALen: Integer);
    procedure Init(const ABytes: TBytes; AOffset, ALen: Integer);
  end;

  /// <summary>
  ///   Raw request implementation wrapper for IOCP socket connection.
  /// </summary>
  TDextIocpRequest = class(TInterfacedObject, IDextRawRequest)
  private
    FMethod: string;
    FPath: string;
    FQuery: string;
    FBuffer: TBytes;
    FHeaderSegments: THeaderSegments;
    FResolvedHeaders: TDictionary<string, string>;
    FHeaderCacheKeys: array[0..7] of string;
    FHeaderCacheValues: array[0..7] of string;
    FHeaderCacheCount: Integer;
    FBodyStream: TCustomMemoryStream;
    FContentLength: Int64;
    function GetMethod: string;
    function GetPath: string;
    function GetQueryString: string;
    function GetHeader(const AName: string): string;
    procedure PopulateHeaders(ADict: TDictionary<string, string>);
    function GetContentLength: Int64;
    function GetBodyStream: TStream;
    function ResolveHeader(const AName: string): string;
  public
    /// <summary>Initializes the raw IOCP request wrapper.</summary>
    /// <param name="AMethod">The HTTP method.</param>
    /// <param name="APath">The request path.</param>
    /// <param name="AQuery">The raw query string.</param>
    /// <param name="AHeaderSegments">The header segments array.</param>
    /// <param name="ABody">The raw body buffer.</param>
    /// <param name="ABodyOffset">Offset in the buffer where the body starts.</param>
    /// <param name="ABodyLen">Length of the body data in the buffer.</param>
    /// <param name="AContentLength">The content length header value.</param>
    constructor Create(
      const AMethod, APath, AQuery: string;
      const AHeaderSegments: THeaderSegments;
      ABody: TBytes;
      ABodyOffset, ABodyLen: Integer;
      AContentLength: Int64
    );
    procedure Init(
      const AMethod, APath, AQuery: string;
      const AHeaderSegments: THeaderSegments;
      ABody: TBytes;
      ABodyOffset, ABodyLen: Integer;
      AContentLength: Int64
    );
    /// <summary>Cleans up request resources.</summary>
    destructor Destroy; override;
  end;

  TDextIocpSession = class;

  /// <summary>
  ///   Raw response implementation wrapper for IOCP socket connection.
  /// </summary>
  TDextIocpResponse = class(TInterfacedObject, IDextRawResponse)
  private
    FSocket: TSocket;
    FSession: TDextIocpSession;
    FHeadersSent: Boolean;
    FFailed: Boolean;
    FStatusCode: Integer;
    FReason: string;
    FHeaders: TDictionary<string, string>;
    FHeaderBuffer: TBytes;
    FBuffer: TBytes;
    FSkip: Boolean;    // the socket completes immediate successes inline (no IOCP packet)
    procedure InternalSend(const AData: TBytes);
    procedure InternalSendParts(AHeaderLen: Integer);
  public
    /// <summary>Initializes a new IOCP response wrapper.</summary>
    /// <param name="ASocket">The raw socket descriptor.</param>
    constructor Create(ASocket: TSocket);
    procedure Init(ASocket: TSocket);
    procedure BindSession(ASession: TDextIocpSession);
    /// <summary>Cleans up response resources.</summary>
    destructor Destroy; override;

    /// <summary>Sets the HTTP status code and optional reason phrase.</summary>
    /// <param name="ACode">The HTTP status code (e.g., 200, 404).</param>
    /// <param name="AReason">Optional HTTP reason phrase.</param>
    procedure SetStatus(ACode: Integer; const AReason: string = '');
    /// <summary>Sets the value of a specific HTTP response header.</summary>
    /// <param name="AName">The name of the header.</param>
    /// <param name="AValue">The value of the header.</param>
    procedure SetHeader(const AName, AValue: string);
    /// <summary>Forces sending of response headers to the client.</summary>
    procedure SendHeaders;
    /// <summary>Writes raw bytes into the response body stream.</summary>
    /// <param name="ABuffer">The byte array buffer containing data to write.</param>
    /// <param name="AOffset">The zero-based byte offset in ABuffer from which to begin writing.</param>
    /// <param name="ACount">The number of bytes to write.</param>
    procedure Write(const ABuffer: TBytes; AOffset, ACount: Integer);
    /// <summary>Writes a file directly to the response socket using zero-copy transmission.</summary>
    /// <param name="APath">The path to the file to serve.</param>
    /// <param name="AOffset">The byte offset from where to start reading the file.</param>
    /// <param name="ACount">The number of bytes to send. If <= 0, serves until the end of the file.</param>
    procedure WriteFile(const APath: string; AOffset, ACount: Int64);
    /// <summary>Flushes any buffered response data to the network.</summary>
    procedure Flush;
    /// <summary>Closes the response stream and connection.</summary>
    procedure Close;
  end;

  /// <summary>
  ///   Winsock Extension functions types.
  /// </summary>
  TAcceptEx = function(sListenSocket, sAcceptSocket: TSocket; lpOutputBuffer: Pointer;
    dwReceiveDataLength, dwLocalAddressLength, dwRemoteAddressLength: DWORD;
    var lpdwBytesReceived: DWORD; lpOverlapped: POverlapped): BOOL; stdcall;

  TGetAcceptExSockaddrs = procedure(lpOutputBuffer: Pointer;
    dwReceiveDataLength, dwLocalAddressLength, dwRemoteAddressLength: DWORD;
    var LocalSockaddr: PSockAddr; var LocalSockaddrLength: Integer;
    var RemoteSockaddr: PSockAddr; var RemoteSockaddrLength: Integer); stdcall;

  /// <summary>
  ///   IOCP overlapped operation key.
  /// </summary>
  TIocpOpType = (ioAccept, ioRead, ioWrite);

  PIocpOverlapped = ^TIocpOverlapped;
  TIocpOverlapped = record
    Overlapped: TOverlapped;
    OpType: TIocpOpType;
    Socket: TSocket;
    // The local and remote address written by AcceptEx (no data is received
    // with the accept). Reads go straight into the session's accumulator.
    AddrBuffer: array[0..2 * (SizeOf(TSockAddrIn) + 16) - 1] of Byte;
    BytesTransferred: DWORD;
    Connection: Pointer;
    Data: PByte;       // Heap send buffer, owned by this overlapped, freed on ioWrite
    DataLen: Integer;
    BodyRef: Pointer;  // A TBytes held by reference until the write completes (body sent without a copy)
  end;

  /// <summary>
  ///   Maintains per-client connection state, accumulated read buffer and async I/O.
  /// </summary>
  TDextIocpSession = class
  private
    FEngine: TDextIocpEngine;
    FSocket: TSocket;
    FRemoteAddress: string;
    FRemotePort: Word;
    FLocalPort: Word;
    FOverlapped: PIocpOverlapped;
    FAccum: TBytes;
    FAccumLen: Integer;  // bytes of FAccum in use; a read writes right after them
    FSkip: Boolean;      // FILE_SKIP_COMPLETION_PORT_ON_SUCCESS set on the socket
    // The request and response objects are kept for reuse by the next request
    // on this connection, and the body of a request points into FAccum. A
    // handler must not keep the request (or its body stream) after it
    // returns: the next request on the connection overwrites them.
    FReqObj: TDextIocpRequest;
    FReqIntf: IDextRawRequest;
    FRespObj: TDextIocpResponse;
    FRespIntf: IDextRawResponse;
    FConnIntf: IDextServerConnection;
    FClosed: Boolean;
    FClosing: Boolean;       // FIN sent after the last response: the rest is discarded
    FContinueSent: Boolean;  // 100 Continue already sent for the current request
    FDecodedBody: TBytes;    // chunked TE decoded entity (owned by session)
    FClock: TDextRequestClock;
    FTLS: IDextTLSEngine;
    FTlsRecv: TBytes;
    FTlsPlain: TBytes;
    procedure SendRaw(const AText: string);
    function FeedTls: Boolean;
    procedure FlushTls;
    function EncryptPlain(const AData: TBytes): TBytes;
    procedure Reject(AResult: TDextHttpParseResult; AStatus: Integer = 0);
    procedure BeginClose;
  public
    constructor Create(
      AEngine: TDextIocpEngine;
      ASocket: TSocket;
      const ARemoteAddress: string;
      ARemotePort, ALocalPort: Word;
      AOverlapped: PIocpOverlapped
    );
    destructor Destroy; override;

    function PostRecv: Boolean;
    procedure CloseSession;

    property Socket: TSocket read FSocket;
    property RemoteAddress: string read FRemoteAddress;
    property RemotePort: Word read FRemotePort;
    property LocalPort: Word read FLocalPort;
    property Accum: TBytes read FAccum write FAccum;
    property ConnIntf: IDextServerConnection read FConnIntf;
    property IsClosed: Boolean read FClosed;
    property Clock: TDextRequestClock read FClock;
    function TimedOut(ANowTick: UInt64): Boolean;
  end;

  /// <summary>
  ///   Worker thread running GetQueuedCompletionStatus event loop.
  /// </summary>
  TDextIocpWorker = class(TThread)
  private
    FEngine: TDextIocpEngine;
    FIocp: THandle;
    FAffinity: TDextProcessorGroupAffinity;
  protected
    procedure Execute; override;
  public
    /// <summary>Initializes a new IOCP worker thread.</summary>
    /// <param name="AEngine">The IOCP engine instance.</param>
    /// <param name="AIocp">The IOCP port handle.</param>
    constructor Create(AEngine: TDextIocpEngine; AIocp: THandle; const AAffinity: TDextProcessorGroupAffinity);
  end;

  /// <summary>
  ///   Native Windows raw IOCP socket server engine.
  /// </summary>
  TDextIocpEngine = class(TInterfacedObject, IDextServerEngine)
  private
    FOptions: TServerEngineOptions;
    FListenSocket: TSocket;
    FIocp: THandle;
    FRunning: Boolean;
    FListeningPort: Word;
    FAddress: string;
    
    FAcceptEx: TAcceptEx;
    FGetAcceptExSockaddrs: TGetAcceptExSockaddrs;

    FOnConnection: TConnectionEventHandler;
    FOnDisconnection: TConnectionEventHandler;
    FOnRequest: TRequestEventHandler;
    FOnUpgrade: TUpgradeEventHandler;
    FConnectionHandler: IConnectionHandler;

    FActiveConnections: Integer;
    FTotalRequests: Int64;

    FWorkers: TList;
    FSessions: TList;
    FSessionLock: TCriticalSection;
    FTLSProvider: IDextTLSContextProvider;
    procedure LoadExtensions;
    procedure QueueAccept;
    procedure RegisterSession(ASession: TDextIocpSession);
    procedure UnregisterSession(ASession: TDextIocpSession);
    procedure SweepTimeouts;
  public
    /// <summary>Initializes a new IOCP server engine.</summary>
    /// <param name="AOptions">The engine configuration options.</param>
    constructor Create(const AOptions: TServerEngineOptions);
    /// <summary>Destroys the engine and releases resources.</summary>
    destructor Destroy; override;

    /// <summary>Binds the engine to the specified address and port.</summary>
    /// <param name="AAddress">IP address to bind to.</param>
    /// <param name="APort">Port to listen on.</param>
    procedure Bind(const AAddress: string; APort: Word);
    /// <summary>Starts the IOCP listener port and worker threads loop.</summary>
    procedure Start;
    /// <summary>Stops the engine and socket listener.</summary>
    /// <param name="AGracefulTimeoutMs">Timeout in milliseconds for graceful shutdown.</param>
    procedure Stop(AGracefulTimeoutMs: Integer = 5000);
    
    /// <summary>Returns the port the engine is currently listening on.</summary>
    function GetListenPort: Word;
    /// <summary>Returns the count of active client connections.</summary>
    function GetActiveConnections: Integer;
    /// <summary>Returns the total number of processed requests.</summary>
    function GetTotalRequests: Int64;

    /// <summary>Sets the connection event handler.</summary>
    procedure SetOnConnection(const AHandler: TConnectionEventHandler);
    /// <summary>Sets the disconnection event handler.</summary>
    procedure SetOnDisconnection(const AHandler: TConnectionEventHandler);
    /// <summary>Sets the request event handler.</summary>
    procedure SetOnRequest(const AHandler: TRequestEventHandler);
    /// <summary>Sets the socket upgrade event handler.</summary>
    procedure SetOnUpgrade(const AHandler: TUpgradeEventHandler);
    /// <summary>Sets the custom connection handler.</summary>
    procedure SetConnectionHandler(const AHandler: IConnectionHandler);
  end;
{$ENDIF}

implementation

{$IFDEF MSWINDOWS}
const
  // MSDN WSAID_ACCEPTEX / WSAID_GETACCEPTEXSOCKADDRS (mswsock.h)
  WSAID_ACCEPTEX: TGUID = '{b5367df1-cbac-11cf-95ca-00805f48a192}';
  WSAID_GETACCEPTEXSOCKADDRS: TGUID = '{b5367df2-cbac-11cf-95ca-00805f48a192}';
  SIO_GET_EXTENSION_FUNCTION_POINTER = $C8000006;

threadvar
  GDateSecond: Int64;
  GDateText: string;

/// <summary>
///   The HTTP Date header value (RFC 9110 IMF-fixdate, e.g.
///   'Wed, 05 Nov 2026 08:00:00 GMT'), built once per second per thread.
/// </summary>
function HttpDateNow: string;
const
  Days: array[0..6] of string = ('Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat');
  Months: array[1..12] of string = ('Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec');
var
  FT: TFileTime;
  ST: TSystemTime;
  Second: Int64;
begin
  GetSystemTimeAsFileTime(FT);
  Second := ((Int64(FT.dwHighDateTime) shl 32) or FT.dwLowDateTime) div 10000000;
  if (Second <> GDateSecond) or (GDateText = '') then
  begin
    FileTimeToSystemTime(FT, ST);
    GDateText := Format('%s, %.2d %s %.4d %.2d:%.2d:%.2d GMT',
      [Days[ST.wDayOfWeek], ST.wDay, Months[ST.wMonth], ST.wYear,
       ST.wHour, ST.wMinute, ST.wSecond]);
    GDateSecond := Second;
  end;
  Result := GDateText;
end;

const
  // The accumulator of a connection starts at IOCP_RECV_INITIAL bytes and a
  // read always has at least IOCP_RECV_MIN_FREE bytes to write into (it
  // doubles otherwise). An idle keep-alive connection keeps only this.
  IOCP_RECV_INITIAL = 8192;
  IOCP_RECV_MIN_FREE = 4096;

const
  // mswsock.h: an AcceptEx socket inherits the listening socket's properties
  // only with this option; without it shutdown, getpeername and getsockname
  // fail with WSAENOTCONN.
  SO_UPDATE_ACCEPT_CONTEXT = $700B;
  FILE_SKIP_COMPLETION_PORT_ON_SUCCESS = $1;
  FILE_SKIP_SET_EVENT_ON_HANDLE = $2;

function SetFileCompletionNotificationModes(FileHandle: THandle; Flags: UCHAR): BOOL; stdcall;
  external kernel32 name 'SetFileCompletionNotificationModes';

function SetSkipCompletionPortOnSuccess(ASocket: TSocket): Boolean;
var
  Info: WSAPROTOCOL_INFOW;
  Len: Integer;
begin
  // Only on a socket of an IFS provider: with a layered (non-IFS) service
  // provider a completion packet is still queued for an immediate success,
  // and the inline finish would then run twice for the same operation.
  Result := False;
  Len := SizeOf(Info);
  FillChar(Info, SizeOf(Info), 0);
  if getsockopt(ASocket, SOL_SOCKET, SO_PROTOCOL_INFOW, PAnsiChar(@Info), Len) <> 0 then
    Exit;
  if (Info.dwServiceFlags1 and XP1_IFS_HANDLES) = 0 then
    Exit;
  Result := SetFileCompletionNotificationModes(THandle(ASocket),
    FILE_SKIP_COMPLETION_PORT_ON_SUCCESS or FILE_SKIP_SET_EVENT_ON_HANDLE);
end;

procedure FreeWriteOverlapped(O: PIocpOverlapped);
begin
  if Assigned(O^.Data) then
  begin
    FreeMem(O^.Data);
    O^.Data := nil;
  end;
  if O^.BodyRef <> nil then
    TBytes(O^.BodyRef) := nil;
  Dispose(O);
end;

{ TDextIocpConnection }

constructor TDextIocpConnection.Create(ASocket: TSocket; const ARemoteAddress: string; ARemotePort, ALocalPort: Word);
begin
  inherited Create;
  Init(ASocket, ARemoteAddress, ARemotePort, ALocalPort);
end;

procedure TDextIocpConnection.Init(ASocket: TSocket; const ARemoteAddress: string; ARemotePort, ALocalPort: Word);
begin
  FSocket := ASocket;
  FRemoteAddress := ARemoteAddress;
  FRemotePort := ARemotePort;
  FLocalPort := ALocalPort;
  FConnectionId := UInt64(ASocket);
  FTLS := nil;
end;

procedure TDextIocpConnection.SetTls(const ATls: IDextTLSEngine);
begin
  FTLS := ATls;
end;

destructor TDextIocpConnection.Destroy;
begin
  Close;
  inherited;
end;

procedure TDextIocpConnection.Close;
begin
  if FSocket <> INVALID_SOCKET then
  begin
    closesocket(FSocket);
    FSocket := INVALID_SOCKET;
  end;
end;

procedure TDextIocpConnection.Send(const ABuffer: TBytes);
begin
  if Length(ABuffer) > 0 then
    Winapi.WinSock2.send(FSocket, ABuffer[0], Length(ABuffer), 0);
end;

procedure TDextIocpConnection.Send(const ASpan: TByteSpan);
begin
  if ASpan.Length > 0 then
    Winapi.WinSock2.send(FSocket, ASpan.Data^, ASpan.Length, 0);
end;

function TDextIocpConnection.GetConnectionId: UInt64;
begin
  Result := FConnectionId;
end;

function TDextIocpConnection.GetLocalPort: Word;
begin
  Result := FLocalPort;
end;

function TDextIocpConnection.GetRemoteAddress: string;
begin
  Result := FRemoteAddress;
end;

function TDextIocpConnection.GetRemotePort: Word;
begin
  Result := FRemotePort;
end;

function TDextIocpConnection.IsSecure: Boolean;
begin
  Result := FTLS <> nil;
end;

function TDextIocpConnection.IsConnected: Boolean;
var
  Buf: Byte;
  Received: Integer;
  ReadSet: TFDSet;
  Timeout: TTimeVal;
begin
  Result := False;
  if FSocket = INVALID_SOCKET then
    Exit;
  if (FTLS <> nil) and (FTLS.GetLastIOStatus = tlsIOClosed) then
    Exit;
  FD_ZERO(ReadSet);
  _FD_SET(FSocket, ReadSet);
  Timeout.tv_sec := 0;
  Timeout.tv_usec := 0;
  if Winapi.WinSock2.select(0, @ReadSet, nil, nil, @Timeout) <= 0 then
    Exit(True);
  Received := Winapi.WinSock2.recv(FSocket, Buf, 1, MSG_PEEK);
  if Received = 0 then
    Exit;
  if (FTLS <> nil) and (FTLS.GetLastIOStatus = tlsIOClosed) then
    Exit;
  Result := Received > 0;
end;

function TDextIocpConnection.GetTlsVersion: string;
begin
  if FTLS <> nil then
    Result := FTLS.GetNegotiatedVersion
  else
    Result := '';
end;

function TDextIocpConnection.GetTlsCipher: string;
begin
  if FTLS <> nil then
    Result := FTLS.GetNegotiatedCipher
  else
    Result := '';
end;

function TDextIocpConnection.GetTlsGroup: string;
begin
  if FTLS <> nil then
    Result := FTLS.GetNegotiatedGroup
  else
    Result := '';
end;

function TDextIocpConnection.SupportsUpgrade: Boolean;
begin
  Result := True;
end;

function TDextIocpConnection.UpgradeToWebSocket: IDextWebSocketConnection;
begin
  Result := nil; // WebSocket upgrade handled in S40
end;

{ TDextReadOnlyBytesStream }

constructor TDextReadOnlyBytesStream.Create(const ABytes: TBytes; AOffset, ALen: Integer);
begin
  inherited Create;
  Init(ABytes, AOffset, ALen);
end;

procedure TDextReadOnlyBytesStream.Init(const ABytes: TBytes; AOffset, ALen: Integer);
begin
  if ALen > 0 then
    SetPointer(@ABytes[AOffset], ALen)
  else
    SetPointer(nil, 0);
end;

{ TDextIocpRequest }

constructor TDextIocpRequest.Create(
  const AMethod, APath, AQuery: string;
  const AHeaderSegments: THeaderSegments;
  ABody: TBytes;
  ABodyOffset, ABodyLen: Integer;
  AContentLength: Int64
);
begin
  inherited Create;
  Init(AMethod, APath, AQuery, AHeaderSegments, ABody, ABodyOffset, ABodyLen, AContentLength);
end;

procedure TDextIocpRequest.Init(
  const AMethod, APath, AQuery: string;
  const AHeaderSegments: THeaderSegments;
  ABody: TBytes;
  ABodyOffset, ABodyLen: Integer;
  AContentLength: Int64
);
begin
  FMethod := AMethod;
  FPath := APath;
  FQuery := AQuery;
  FHeaderSegments := AHeaderSegments;
  FContentLength := AContentLength;
  FHeaderCacheCount := 0;
  FBuffer := ABody;

  if FResolvedHeaders = nil then
    FResolvedHeaders := TDictionary<string, string>.Create(True, False, 0)
  else
    FResolvedHeaders.Clear;

  if FBodyStream = nil then
    FBodyStream := TDextReadOnlyBytesStream.Create(FBuffer, ABodyOffset, ABodyLen)
  else
    TDextReadOnlyBytesStream(FBodyStream).Init(FBuffer, ABodyOffset, ABodyLen);
end;

destructor TDextIocpRequest.Destroy;
begin
  FResolvedHeaders.Free;
  FBodyStream.Free;
  inherited;
end;

function TDextIocpRequest.GetBodyStream: TStream;
begin
  Result := FBodyStream;
end;

function TDextIocpRequest.GetContentLength: Int64;
begin
  Result := FContentLength;
end;

function TDextIocpRequest.ResolveHeader(const AName: string): string;
var
  i: Integer;
  Seg: THeaderSegment;
  ValStart: Integer;
  ValLen: Integer;
begin
  for i := 0 to FHeaderCacheCount - 1 do
  begin
    if FHeaderCacheKeys[i] = AName then
    begin
      Result := FHeaderCacheValues[i];
      Exit;
    end;
  end;

  for i := 0 to FHeaderCacheCount - 1 do
  begin
    if SameText(FHeaderCacheKeys[i], AName) then
    begin
      Result := FHeaderCacheValues[i];
      Exit;
    end;
  end;

  for i := 0 to Length(FHeaderSegments) - 1 do
  begin
    Seg := FHeaderSegments[i];
    if TDextIocpHttpParser.CompareBytesCI(FBuffer, Seg.KeyStart, Seg.KeyLen, AName) then
    begin
      ValStart := Seg.ValueStart;
      ValLen := Seg.ValueLen;
      while (ValLen > 0) and ((FBuffer[ValStart] = 32) or (FBuffer[ValStart] = 9)) do
      begin
        Inc(ValStart);
        Dec(ValLen);
      end;
      while (ValLen > 0) and ((FBuffer[ValStart + ValLen - 1] = 32) or (FBuffer[ValStart + ValLen - 1] = 9)) do
        Dec(ValLen);

      Result := TEncoding.UTF8.GetString(FBuffer, ValStart, ValLen);
      if FHeaderCacheCount < Length(FHeaderCacheKeys) then
      begin
        FHeaderCacheKeys[FHeaderCacheCount] := AName;
        FHeaderCacheValues[FHeaderCacheCount] := Result;
        Inc(FHeaderCacheCount);
      end;
      Exit;
    end;
  end;

  Result := '';
  if FHeaderCacheCount < Length(FHeaderCacheKeys) then
  begin
    FHeaderCacheKeys[FHeaderCacheCount] := AName;
    FHeaderCacheValues[FHeaderCacheCount] := '';
    Inc(FHeaderCacheCount);
  end;
end;

function TDextIocpRequest.GetHeader(const AName: string): string;
begin
  Result := ResolveHeader(AName);
end;

procedure TDextIocpRequest.PopulateHeaders(ADict: TDictionary<string, string>);
var
  i: Integer;
  Seg: THeaderSegment;
  Key, Value: string;
  KeyStart, KeyLen: Integer;
  ValStart, ValLen: Integer;
begin
  for i := 0 to Length(FHeaderSegments) - 1 do
  begin
    Seg := FHeaderSegments[i];

    KeyStart := Seg.KeyStart;
    KeyLen := Seg.KeyLen;
    while (KeyLen > 0) and ((FBuffer[KeyStart] = 32) or (FBuffer[KeyStart] = 9)) do
    begin
      Inc(KeyStart);
      Dec(KeyLen);
    end;
    while (KeyLen > 0) and ((FBuffer[KeyStart + KeyLen - 1] = 32) or (FBuffer[KeyStart + KeyLen - 1] = 9)) do
      Dec(KeyLen);

    ValStart := Seg.ValueStart;
    ValLen := Seg.ValueLen;
    while (ValLen > 0) and ((FBuffer[ValStart] = 32) or (FBuffer[ValStart] = 9)) do
    begin
      Inc(ValStart);
      Dec(ValLen);
    end;
    while (ValLen > 0) and ((FBuffer[ValStart + ValLen - 1] = 32) or (FBuffer[ValStart + ValLen - 1] = 9)) do
      Dec(ValLen);

    Key := TEncoding.UTF8.GetString(FBuffer, KeyStart, KeyLen);
    Value := TEncoding.UTF8.GetString(FBuffer, ValStart, ValLen);
    ADict.AddOrSetValue(Key, Value);
  end;
end;

function TDextIocpRequest.GetMethod: string;
begin
  Result := FMethod;
end;

function TDextIocpRequest.GetPath: string;
begin
  Result := FPath;
end;

function TDextIocpRequest.GetQueryString: string;
begin
  Result := FQuery;
end;

{ TDextIocpResponse }

constructor TDextIocpResponse.Create(ASocket: TSocket);
begin
  inherited Create;
  Init(ASocket);
end;

procedure TDextIocpResponse.Init(ASocket: TSocket);
begin
  FSocket := ASocket;
  FSession := nil;
  FHeadersSent := False;
  FFailed := False;
  FStatusCode := 200;
  FReason := 'OK';
  FBuffer := nil;
  FHeaderBuffer := nil;
  if FHeaders = nil then
    FHeaders := TDictionary<string, string>.Create
  else
    FHeaders.Clear;
end;

procedure TDextIocpResponse.BindSession(ASession: TDextIocpSession);
begin
  FSession := ASession;
end;

destructor TDextIocpResponse.Destroy;
begin
  FHeaders.Free;
  inherited;
end;

procedure TDextIocpResponse.InternalSend(const AData: TBytes);
var
  O: PIocpOverlapped;
  WsaBuf: TWsaBuf;
  Bytes: DWORD;
  Ret: Integer;
  Encrypted: TBytes;
begin
  if FFailed or (Length(AData) = 0) then Exit;
  if FSocket = INVALID_SOCKET then
  begin
    FFailed := True;
    Exit;
  end;

  New(O);
  FillChar(O^, SizeOf(TIocpOverlapped), 0);
  if (FSession <> nil) and (FSession.FTLS <> nil) then
  begin
    Encrypted := FSession.EncryptPlain(AData);
    if Length(Encrypted) = 0 then
    begin
      FFailed := True;
      Exit;
    end;
    GetMem(O^.Data, Length(Encrypted));
    Move(Encrypted[0], O^.Data^, Length(Encrypted));
    O^.DataLen := Length(Encrypted);
  end
  else
  begin
    GetMem(O^.Data, Length(AData));
    Move(AData[0], O^.Data^, Length(AData));
    O^.DataLen := Length(AData);
  end;
  O^.OpType := ioWrite;
  O^.Socket := FSocket;
  O^.Connection := nil;

  WsaBuf.buf := PAnsiChar(O^.Data);
  WsaBuf.len := O^.DataLen;
  Bytes := 0;

  {$IF CompilerVersion > 35.0}
  Ret := WSASend(FSocket, @WsaBuf, 1, @Bytes, 0, LPWSAOVERLAPPED(@O^.Overlapped), nil);
  {$ELSE}
  Ret := WSASend(FSocket, @WsaBuf, 1, Bytes, 0, LPWSAOVERLAPPED(@O^.Overlapped), nil);
  {$IFEND}

  if Ret = 0 then
  begin
    // Completed at once: with FILE_SKIP_COMPLETION_PORT_ON_SUCCESS no packet
    // will be queued, so the buffer is released here.
    if FSkip then
      FreeWriteOverlapped(O);
  end
  else if WSAGetLastError <> WSA_IO_PENDING then
  begin
    FreeWriteOverlapped(O);
    FFailed := True;
  end;
end;

procedure TDextIocpResponse.InternalSendParts(AHeaderLen: Integer);
var
  O: PIocpOverlapped;
  WsaBufs: array[0..1] of TWsaBuf;
  Count: DWORD;
  Bytes: DWORD;
  Ret: Integer;
  Plain: TBytes;
begin
  if FFailed or (AHeaderLen = 0) then Exit;
  if FSocket = INVALID_SOCKET then
  begin
    FFailed := True;
    Exit;
  end;

  if (FSession <> nil) and (FSession.FTLS <> nil) then
  begin
    SetLength(Plain, AHeaderLen + Length(FBuffer));
    Move(FHeaderBuffer[0], Plain[0], AHeaderLen);
    if Length(FBuffer) > 0 then
      Move(FBuffer[0], Plain[AHeaderLen], Length(FBuffer));
    InternalSend(Plain);
    Exit;
  end;

  New(O);
  FillChar(O^, SizeOf(TIocpOverlapped), 0);
  // The headers are small: copied. The body is held by reference until done.
  GetMem(O^.Data, AHeaderLen);
  Move(FHeaderBuffer[0], O^.Data^, AHeaderLen);
  O^.DataLen := AHeaderLen;
  O^.OpType := ioWrite;
  O^.Socket := FSocket;
  O^.Connection := nil;

  WsaBufs[0].buf := PAnsiChar(O^.Data);
  WsaBufs[0].len := AHeaderLen;
  Count := 1;
  if Length(FBuffer) > 0 then
  begin
    TBytes(O^.BodyRef) := FBuffer;
    WsaBufs[1].buf := PAnsiChar(@FBuffer[0]);
    WsaBufs[1].len := Length(FBuffer);
    Count := 2;
  end;
  Bytes := 0;

  {$IF CompilerVersion > 35.0}
  Ret := WSASend(FSocket, @WsaBufs[0], Count, @Bytes, 0, LPWSAOVERLAPPED(@O^.Overlapped), nil);
  {$ELSE}
  Ret := WSASend(FSocket, @WsaBufs[0], Count, Bytes, 0, LPWSAOVERLAPPED(@O^.Overlapped), nil);
  {$IFEND}

  if Ret = 0 then
  begin
    if FSkip then
      FreeWriteOverlapped(O);
  end
  else if WSAGetLastError <> WSA_IO_PENDING then
  begin
    FreeWriteOverlapped(O);
    FFailed := True;
  end;
end;

procedure TDextIocpResponse.Close;
var
  Pair: TPair<string, string>;
  BufferOffset: Integer;
  HeaderLen: Integer;

  procedure EnsureCapacity(ARequired: Integer);
  var
    NewCapacity: Integer;
  begin
    if ARequired <= Length(FHeaderBuffer) then
      Exit;
    NewCapacity := Length(FHeaderBuffer);
    if NewCapacity < 512 then
      NewCapacity := 512;
    while NewCapacity < ARequired do
      NewCapacity := NewCapacity * 2;
    SetLength(FHeaderBuffer, NewCapacity);
  end;

  procedure AppendStr(const AStr: string; var AOffset: Integer);
  var
    i: Integer;
    StrLen: Integer;
  begin
    StrLen := Length(AStr);
    if StrLen = 0 then
      Exit;
    EnsureCapacity(AOffset + StrLen);
    for i := 1 to StrLen do
    begin
      FHeaderBuffer[AOffset] := Byte(AStr[i]);
      Inc(AOffset);
    end;
  end;

begin
  Flush;
  if FFailed then Exit;

  if not FHeaders.ContainsKey('Content-Type') then
    FHeaders.Add('Content-Type', 'text/plain');
  if not FHeaders.ContainsKey('Content-Length') then
    FHeaders.AddOrSetValue('Content-Length', IntToStr(Length(FBuffer)));
  // HTTP/1.1 requires an origin server with a clock to send Date (RFC 9110 6.6.1).
  if not FHeaders.ContainsKey('Date') then
    FHeaders.Add('Date', HttpDateNow);

  BufferOffset := 0;
  EnsureCapacity(512);
  AppendStr('HTTP/1.1 ', BufferOffset);
  AppendStr(IntToStr(FStatusCode), BufferOffset);
  AppendStr(' ', BufferOffset);
  AppendStr(FReason, BufferOffset);
  AppendStr(#13#10, BufferOffset);

  for Pair in FHeaders do
  begin
    AppendStr(Pair.Key, BufferOffset);
    AppendStr(': ', BufferOffset);
    AppendStr(Pair.Value, BufferOffset);
    AppendStr(#13#10, BufferOffset);
  end;

  AppendStr(#13#10, BufferOffset);

  HeaderLen := BufferOffset;
  // Headers and body go out as two buffers; the body is held by reference
  // until the send completes (no copies).
  InternalSendParts(HeaderLen);
  FBuffer := nil;
  FHeaderBuffer := nil;
  // Connection remains open for HTTP/1.1 keep-alive
end;

procedure TDextIocpResponse.Flush;
begin
  if not FHeadersSent then
    FHeadersSent := True;
end;

procedure TDextIocpResponse.SendHeaders;
begin
  if FHeadersSent then Exit;
  FHeadersSent := True;
end;

procedure TDextIocpResponse.SetHeader(const AName, AValue: string);
begin
  if FHeadersSent then
    raise EInvalidOp.Create('Headers already sent');
  if HeaderHasCtl(AName, AValue) then
    Exit;
  FHeaders.AddOrSetValue(AName, AValue);
end;

procedure TDextIocpResponse.SetStatus(ACode: Integer; const AReason: string);
begin
  if FHeadersSent then
    raise EInvalidOp.Create('Headers already sent');
  FStatusCode := ACode;
  if AReason <> '' then
    FReason := StripHeaderCtl(AReason)
  else
    FReason := 'OK';
  if FReason = '' then
    FReason := 'OK';
end;

procedure TDextIocpResponse.Write(const ABuffer: TBytes; AOffset, ACount: Integer);
var
  OldLen: Integer;
begin
  if (ACount <= 0) or FFailed then Exit;
  OldLen := Length(FBuffer);
  SetLength(FBuffer, OldLen + ACount);
  Move(ABuffer[AOffset], FBuffer[OldLen], ACount);
end;

procedure TDextIocpResponse.WriteFile(const APath: string; AOffset, ACount: Int64);
var
  FileStream: TFileStream;
  Remaining: Int64;
  OldLen: Integer;
begin
  if FFailed then Exit;
  FileStream := TFileStream.Create(APath, fmOpenRead or fmShareDenyWrite);
  try
    FileStream.Position := AOffset;
    Remaining := ACount;
    if Remaining <= 0 then
      Remaining := FileStream.Size - AOffset;
    if Remaining <= 0 then Exit;

    OldLen := Length(FBuffer);
    SetLength(FBuffer, OldLen + Remaining);
    FileStream.ReadBuffer(FBuffer[OldLen], Remaining);
  finally
    FileStream.Free;
  end;
end;

{ TDextIocpSession }

constructor TDextIocpSession.Create(
  AEngine: TDextIocpEngine;
  ASocket: TSocket;
  const ARemoteAddress: string;
  ARemotePort, ALocalPort: Word;
  AOverlapped: PIocpOverlapped
);
begin
  inherited Create;
  FEngine := AEngine;
  FSocket := ASocket;
  FRemoteAddress := ARemoteAddress;
  FRemotePort := ARemotePort;
  FLocalPort := ALocalPort;
  FOverlapped := AOverlapped;
  FOverlapped^.Connection := Self;
  FAccum := nil;
  FClosed := False;
  FClock.Reset;
  FClock.NoteHeadersStarted(GetTickCount64);
  FConnIntf := TDextIocpConnection.Create(FSocket, FRemoteAddress, FRemotePort, FLocalPort);
  if AEngine.FTLSProvider <> nil then
  begin
    FTLS := AEngine.FTLSProvider.CreateEngine(tlsmServer);
    TDextIocpConnection(FConnIntf).SetTls(FTLS);
    SetLength(FTlsRecv, 16 * 1024);
  end;
  AEngine.RegisterSession(Self);
end;

destructor TDextIocpSession.Destroy;
begin
  if Assigned(FEngine) then
    FEngine.UnregisterSession(Self);
  CloseSession;
  FReqIntf := nil;
  FRespIntf := nil;
  FConnIntf := nil;
  FAccum := nil;
  inherited;
end;

procedure TDextIocpSession.CloseSession;
begin
  if not FClosed then
  begin
    FClosed := True;
    if FSocket <> INVALID_SOCKET then
    begin
      closesocket(FSocket);
      FSocket := INVALID_SOCKET;
    end;
    if Assigned(FEngine) then
    begin
      TInterlocked.Decrement(FEngine.FActiveConnections);
      if Assigned(FEngine.FOnDisconnection) and Assigned(FConnIntf) then
      begin
        try
          FEngine.FOnDisconnection(FConnIntf);
        except
        end;
      end;
      if (FEngine.FOptions.MaxConnections > 0) and FEngine.FRunning then
        FEngine.QueueAccept;
    end;
  end;
end;

function TDextIocpSession.PostRecv: Boolean;
var
  WsaBuf: TWsaBuf;
  Bytes, Flags: DWORD;
  Ret, NewLen: Integer;
begin
  if FClosed or (FSocket = INVALID_SOCKET) or (not FEngine.FRunning) then
  begin
    Result := False;
    Exit;
  end;

  FillChar(FOverlapped^.Overlapped, SizeOf(TOverlapped), 0);
  FOverlapped^.OpType := ioRead;
  FOverlapped^.Socket := FSocket;
  FOverlapped^.Connection := Self;

  // Plain sockets read straight into the accumulator. TLS sockets read the
  // encrypted bytes into FTlsRecv and decrypt them into the accumulator.
  if FTLS <> nil then
  begin
    if Length(FTlsRecv) < IOCP_RECV_INITIAL then
      SetLength(FTlsRecv, IOCP_RECV_INITIAL);
    WsaBuf.buf := PAnsiChar(@FTlsRecv[0]);
    WsaBuf.len := Length(FTlsRecv);
  end
  else
  begin
    if Length(FAccum) - FAccumLen < IOCP_RECV_MIN_FREE then
    begin
      NewLen := Length(FAccum) * 2;
      if NewLen < IOCP_RECV_INITIAL then
        NewLen := IOCP_RECV_INITIAL;
      while NewLen - FAccumLen < IOCP_RECV_MIN_FREE do
        NewLen := NewLen * 2;
      SetLength(FAccum, NewLen);
    end;
    WsaBuf.buf := PAnsiChar(@FAccum[FAccumLen]);
    WsaBuf.len := Length(FAccum) - FAccumLen;
  end;
  Bytes := 0;
  Flags := 0;

  Ret := WSARecv(FSocket, @WsaBuf, 1, Bytes, Flags, LPWSAOVERLAPPED(@FOverlapped^.Overlapped), nil);
  if (Ret = 0) and FSkip then
  begin
    // Data already there: with FILE_SKIP_COMPLETION_PORT_ON_SUCCESS no packet is
    // queued, so it is queued here and handled by the usual read path.
    Result := PostQueuedCompletionStatus(FEngine.FIocp, Bytes, 0, POverlapped(FOverlapped));
    if not Result then
      CloseSession;
  end
  else if (Ret <> 0) and (WSAGetLastError <> WSA_IO_PENDING) then
  begin
    CloseSession;
    Result := False;
  end
  else
    Result := True;
end;

function TDextIocpSession.TimedOut(ANowTick: UInt64): Boolean;
begin
  Result := (not FClosed) and SocketRequestExpired(FClock, FEngine.FOptions, ANowTick);
end;

procedure TDextIocpSession.FlushTls;
var
  Temp: array[0..8191] of Byte;
  Written: Integer;
  Sent: Integer;
  Offset: Integer;
begin
  if FTLS = nil then
    Exit;
  repeat
    Written := FTLS.EncryptedOutgoing(@Temp[0], Length(Temp));
    if Written <= 0 then
      Break;
    Offset := 0;
    while Offset < Written do
    begin
      Sent := Winapi.WinSock2.send(FSocket, Temp[Offset], Written - Offset, 0);
      if Sent <= 0 then
        Exit;
      Inc(Offset, Sent);
    end;
  until Written < Length(Temp);
end;

function TDextIocpSession.FeedTls: Boolean;
var
  Status: TDextTLSEngineStatus;
  ReadCount: Integer;
begin
  Result := False;
  if FTLS = nil then
    Exit(True);
  Status := FTLS.DoHandshake;
  FlushTls;
  if Status = tlsError then
    Exit;
  if not FTLS.IsHandshakeCompleted then
    Exit(True);
  TDextIocpConnection(FConnIntf).SetTls(FTLS);
  repeat
    if Length(FTlsPlain) < 8192 then
      SetLength(FTlsPlain, 8192);
    ReadCount := FTLS.PlaintextRead(@FTlsPlain[0], Length(FTlsPlain));
    if ReadCount > 0 then
    begin
      if Length(FAccum) < FAccumLen + ReadCount then
        SetLength(FAccum, FAccumLen + ReadCount + IOCP_RECV_MIN_FREE);
      Move(FTlsPlain[0], FAccum[FAccumLen], ReadCount);
      Inc(FAccumLen, ReadCount);
    end;
  until ReadCount <= 0;
  Result := True;
end;

function TDextIocpSession.EncryptPlain(const AData: TBytes): TBytes;
var
  Temp: array[0..8191] of Byte;
  Written, Offset, Total: Integer;
begin
  Result := nil;
  if (FTLS = nil) or (Length(AData) = 0) then
    Exit(AData);
  Offset := 0;
  while Offset < Length(AData) do
  begin
    Written := FTLS.PlaintextWrite(@AData[Offset], Length(AData) - Offset);
    if Written <= 0 then
      Exit(nil);
    Inc(Offset, Written);
  end;
  Total := 0;
  repeat
    Written := FTLS.EncryptedOutgoing(@Temp[0], Length(Temp));
    if Written <= 0 then
      Break;
    SetLength(Result, Total + Written);
    Move(Temp[0], Result[Total], Written);
    Inc(Total, Written);
  until Written < Length(Temp);
end;

procedure TDextIocpSession.SendRaw(const AText: string);
var
  Resp: TDextIocpResponse;
begin
  Resp := TDextIocpResponse.Create(FSocket);
  try
    Resp.FSkip := FSkip;
    Resp.BindSession(Self);
    Resp.InternalSend(TEncoding.ASCII.GetBytes(AText));
  finally
    Resp.Free;
  end;
end;

procedure TDextIocpSession.BeginClose;
begin
  // FIN after the data already queued; the socket is closed when the peer
  // closes its side (the read completes with 0 bytes).
  FClosing := True;
  FAccumLen := 0;
  if FSocket <> INVALID_SOCKET then
    shutdown(FSocket, SD_SEND);
end;

procedure TDextIocpSession.Reject(AResult: TDextHttpParseResult; AStatus: Integer);
var
  Resp: TDextIocpResponse;
begin
  if AStatus = 0 then
    case AResult of
      hprHeadersTooLarge: AStatus := 431;
      hprVersionNotSupported: AStatus := 505;
      hprNotImplemented: AStatus := 501;
    else
      AStatus := 400;
    end;
  Resp := TDextIocpResponse.Create(FSocket);
  try
    Resp.FSkip := FSkip;
    case AStatus of
      413: Resp.SetStatus(413, 'Content Too Large');
      431: Resp.SetStatus(431, 'Request Header Fields Too Large');
      501: Resp.SetStatus(501, 'Not Implemented');
      505: Resp.SetStatus(505, 'HTTP Version Not Supported');
    else
      Resp.SetStatus(400, 'Bad Request');
    end;
    Resp.SetHeader('Connection', 'close');
    Resp.Close;
  finally
    Resp.Free;
  end;
  BeginClose;
end;

{ TDextIocpWorker }

constructor TDextIocpWorker.Create(AEngine: TDextIocpEngine; AIocp: THandle; const AAffinity: TDextProcessorGroupAffinity);
begin
  inherited Create(True);
  FEngine := AEngine;
  FIocp := AIocp;
  FAffinity := AAffinity;
  FreeOnTerminate := False;
end;

procedure TDextIocpWorker.Execute;
var
  BytesTransferred: DWORD;
  CompletionKey: ULONG_PTR;
  IocpOverlapped: PIocpOverlapped;
  Ret: BOOL;
  LocalAddr, RemoteAddr: PSockAddr;
  LocalAddrLen, RemoteAddrLen: Integer;
  RemoteAddress: string;
  LocalPort, RemotePort: Word;
  Method, Path, Query: string;
  HeaderSegments: THeaderSegments;
  BodyOffset: Integer;
  ContentLength: Int64;
  ReqBodyLen: Integer;
  ConsumeLen: Integer;
  RawRequest: IDextRawRequest;
  RawResponse: IDextRawResponse;
  Session: TDextIocpSession;
  DataLen: Integer;
  // The idle hook (DextWorkerIdle), read once: nil = wait as before.
  Idle: TDextWorkerIdleProc;
  WaitMs: Cardinal;
  // Work handled since the last call of the idle hook.
  Worked: Boolean;
  ReqObj: TDextIocpRequest;
  RespObj: TDextIocpResponse;
  Parse: TDextHttpParseResult;
  Info: TDextHttpRequestInfo;
  CloseAfter: Boolean;
  MaxHeader: Integer;
  MaxBody: Int64;
begin
  ApplyGroupAffinityToThread(GetCurrentThread, FAffinity);
  Idle := DextWorkerIdle;
  // Wake once a second so header, body, and rate timeouts can close a slow request.
  WaitMs := 1000;
  if Assigned(Idle) and (DextWorkerIdleMs > 0) and (DextWorkerIdleMs < WaitMs) then
    WaitMs := DextWorkerIdleMs;
  Worked := False;

  // The limits of the engine options (0 = none).
  MaxHeader := FEngine.FOptions.MaxRequestHeaderSize;
  MaxBody := FEngine.FOptions.MaxRequestBodySize;

  IocpOverlapped := nil;

  while not Terminated do
  begin
    BytesTransferred := 0;
    CompletionKey := 0;
    IocpOverlapped := nil;

    Ret := GetQueuedCompletionStatus(
      FIocp,
      BytesTransferred,
      CompletionKey,
      POverlapped(IocpOverlapped),
      WaitMs
    );

    // The wait ran out with nothing dequeued (only with the idle hook: the
    // wait is INFINITE otherwise).
    if (not Ret) and (IocpOverlapped = nil) and (GetLastError = WAIT_TIMEOUT) then
    begin
      FEngine.SweepTimeouts;
      if Assigned(Idle) and Worked then
      begin
        Worked := False;
        try
          Idle;
        except
          // An exception from the hook must not end the worker.
        end;
      end;
      Continue;
    end;
    Worked := True;

    if (not Ret) or (IocpOverlapped = nil) then
    begin
      if IocpOverlapped = nil then
        Break; // Sentinel sent by Stop() to terminate thread

      case IocpOverlapped.OpType of
        ioAccept:
        begin
          if IocpOverlapped.Socket <> INVALID_SOCKET then
            closesocket(IocpOverlapped.Socket);
          Dispose(IocpOverlapped);
        end;
        ioWrite:
          FreeWriteOverlapped(IocpOverlapped);
        ioRead:
        begin
          Session := TDextIocpSession(IocpOverlapped.Connection);
          if Session <> nil then
          begin
            Session.CloseSession;
            Session.Free;
          end;
          Dispose(IocpOverlapped);
        end;
      end;
      Continue;
    end;

    case IocpOverlapped.OpType of
      ioAccept:
      begin
        if not FEngine.FRunning then
        begin
          closesocket(IocpOverlapped.Socket);
          Dispose(IocpOverlapped);
          Continue;
        end;

        // Process new client socket accepted
        // Load local/remote address info
        FEngine.FGetAcceptExSockaddrs(
          @IocpOverlapped.AddrBuffer[0],
          0,
          SizeOf(TSockAddrIn) + 16,
          SizeOf(TSockAddrIn) + 16,
          LocalAddr,
          LocalAddrLen,
          RemoteAddr,
          RemoteAddrLen
        );

        RemoteAddress := string(AnsiString(inet_ntoa(PSockAddrIn(RemoteAddr).sin_addr)));
        RemotePort := ntohs(PSockAddrIn(RemoteAddr).sin_port);
        LocalPort := ntohs(PSockAddrIn(LocalAddr).sin_port);

        if Assigned(FEngine.FOptions.OnAcceptConnection) and
           (not FEngine.FOptions.OnAcceptConnection(RemoteAddress, RemotePort)) then
        begin
          closesocket(IocpOverlapped.Socket);
          Dispose(IocpOverlapped);
          FEngine.QueueAccept;
          Continue;
        end;

        setsockopt(IocpOverlapped.Socket, SOL_SOCKET, SO_UPDATE_ACCEPT_CONTEXT,
          PAnsiChar(@FEngine.FListenSocket), SizeOf(FEngine.FListenSocket));

        // Associate accepted client socket with IOCP port
        if CreateIoCompletionPort(IocpOverlapped.Socket, FIocp, 0, 0) = 0 then
        begin
          closesocket(IocpOverlapped.Socket);
          Dispose(IocpOverlapped);
          FEngine.QueueAccept;
          Continue;
        end;

        TInterlocked.Increment(FEngine.FActiveConnections);

        // Replenish the accept pool immediately
        FEngine.QueueAccept;

        Session := TDextIocpSession.Create(
          FEngine,
          IocpOverlapped.Socket,
          RemoteAddress,
          RemotePort,
          LocalPort,
          IocpOverlapped
        );
        // A send that completes at once queues no packet: it is finished
        // inline instead of waking a worker for it (IFS providers only).
        Session.FSkip := SetSkipCompletionPortOnSuccess(Session.Socket);

        if Assigned(FEngine.FOnConnection) then
        begin
          try
            FEngine.FOnConnection(Session.ConnIntf);
          except
          end;
        end;

        if not Session.PostRecv then
        begin
          Session.Free;
          Dispose(IocpOverlapped);
        end;
      end;

      ioRead:
      begin
        Session := TDextIocpSession(IocpOverlapped.Connection);
        if Session = nil then
        begin
          Dispose(IocpOverlapped);
          Continue;
        end;

        if BytesTransferred = 0 then
        begin
          // Graceful peer close
          Session.CloseSession;
          Session.Free;
          Dispose(IocpOverlapped);
          Continue;
        end;

        DataLen := Integer(BytesTransferred);
        if Session.FTLS <> nil then
        begin
          // The read filled FTlsRecv. FeedTls decrypts into the accumulator.
          if Session.FTLS.EncryptedIncoming(@Session.FTlsRecv[0], DataLen) < 0 then
          begin
            Session.CloseSession;
            Session.Free;
            Dispose(IocpOverlapped);
            Continue;
          end;
          if not Session.FeedTls then
          begin
            Session.CloseSession;
            Session.Free;
            Dispose(IocpOverlapped);
            Continue;
          end;
          if Session.FAccumLen = 0 then
          begin
            if not Session.PostRecv then
            begin
              Session.Free;
              Dispose(IocpOverlapped);
            end;
            Continue;
          end;
        end
        else
          // The read wrote straight into the accumulator (PostRecv), after the
          // bytes already there.
          Inc(Session.FAccumLen, DataLen);

        if Assigned(FEngine.FConnectionHandler) then
        begin
          try
            FEngine.FConnectionHandler.OnData(
              Session.ConnIntf as IDextTransportConnection,
              TByteSpan.Create(@Session.FAccum[Session.FAccumLen - DataLen], DataLen)
            );
          except
            on E: Exception do
              FEngine.FConnectionHandler.OnError(Session.ConnIntf as IDextTransportConnection, E);
          end;
          // The handler got the bytes as a span: the space is free again.
          Session.FAccumLen := 0;
        end
        else
        begin
          // HTTP handling loop for pipelining or partial requests
          while Session.FAccumLen > 0 do
          begin
            if Session.FClosing then
            begin
              // The connection is closing: what the peer still sends is dropped.
              Session.FAccumLen := 0;
              Break;
            end;

            Parse := TDextIocpHttpParser.TryParseRequestEx(
              Session.Accum,
              Session.FAccumLen,
              MaxHeader,
              Method,
              Path,
              Query,
              HeaderSegments,
              BodyOffset,
              ContentLength,
              Info
            );
            if Parse = hprIncomplete then
            begin
              Session.FClock.NoteHeadersStarted(GetTickCount64);
              Break; // Need more data to complete HTTP headers
            end;
            if Parse <> hprOk then
            begin
              Session.Reject(Parse);
              Break;
            end;
            if (MaxBody > 0) and (ContentLength > MaxBody) then
            begin
              Session.Reject(hprOk, 413);
              Break;
            end;

            Session.FClock.NoteHeadersDone(GetTickCount64, Session.FAccumLen - BodyOffset);
            if Session.TimedOut(GetTickCount64) then
            begin
              Session.CloseSession;
              Break;
            end;

            if Info.Chunked then
            begin
              case TDextHttpChunked.TryDecode(Session.Accum, BodyOffset, Session.FAccumLen,
                Session.FDecodedBody, ConsumeLen) of
                hcrIncomplete:
                  begin
                    Session.FClock.NoteBodyBytes(Session.FAccumLen - BodyOffset);
                    if Info.ExpectContinue and not Session.FContinueSent then
                    begin
                      Session.SendRaw('HTTP/1.1 100 Continue'#13#10#13#10);
                      Session.FContinueSent := True;
                    end;
                    Break;
                  end;
                hcrBadRequest:
                  begin
                    Session.Reject(hprBadRequest);
                    Break;
                  end;
              end;
              Session.FContinueSent := False;
              ContentLength := Length(Session.FDecodedBody);
              if (MaxBody > 0) and (ContentLength > MaxBody) then
              begin
                Session.Reject(hprOk, 413);
                Break;
              end;
              BodyOffset := 0;
              ReqBodyLen := ContentLength;
            end
            else
            begin
              if (ContentLength > 0) and ((Session.FAccumLen - BodyOffset) < ContentLength) then
              begin
                // Need more data for the body; a client that asked for it waits
                // for 100 Continue before sending it (RFC 9110 10.1.1).
                Session.FClock.NoteBodyBytes(Session.FAccumLen - BodyOffset);
                if Info.ExpectContinue and not Session.FContinueSent then
                begin
                  Session.SendRaw('HTTP/1.1 100 Continue'#13#10#13#10);
                  Session.FContinueSent := True;
                end;
                Break;
              end;
              Session.FContinueSent := False;
              ReqBodyLen := Session.FAccumLen - BodyOffset;
              if (ContentLength >= 0) and (ReqBodyLen > ContentLength) then
                ReqBodyLen := ContentLength;
              ConsumeLen := 0; // filled below for non-chunked
            end;

            // Close after this response: asked by the client, HTTP/1.0 without
            // keep-alive, or keep-alive turned off in the options.
            CloseAfter := Info.ConnectionClose or (Info.Http10 and not Info.ConnectionKeepAlive) or
              not FEngine.FOptions.KeepAlive;

            TInterlocked.Increment(FEngine.FTotalRequests);

            // The request and response objects of the connection are reused
            // (their Init methods) when only the session still holds them.
            if (Session.FReqObj <> nil) and (Session.FReqObj.RefCount = 1) then
            begin
              // Only the session holds it: the previous request is over.
              if Info.Chunked then
                Session.FReqObj.Init(Method, Path, Query, HeaderSegments,
                  Session.FDecodedBody, 0, ReqBodyLen, ContentLength)
              else
                Session.FReqObj.Init(Method, Path, Query, HeaderSegments,
                  Session.Accum, BodyOffset, ReqBodyLen, ContentLength);
              RawRequest := Session.FReqIntf;
            end
            else
            begin
              if Info.Chunked then
                ReqObj := TDextIocpRequest.Create(
                  Method, Path, Query, HeaderSegments,
                  Session.FDecodedBody, 0, ReqBodyLen, ContentLength)
              else
                ReqObj := TDextIocpRequest.Create(
                  Method, Path, Query, HeaderSegments,
                  Session.Accum, BodyOffset, ReqBodyLen, ContentLength
                );
              RawRequest := ReqObj;
              Session.FReqObj := ReqObj;
              Session.FReqIntf := RawRequest;
            end;
            if (Session.FRespObj <> nil) and (Session.FRespObj.RefCount = 1) then
            begin
              Session.FRespObj.Init(Session.Socket);
              Session.FRespObj.BindSession(Session);
              RespObj := Session.FRespObj;
              RawResponse := Session.FRespIntf;
            end
            else
            begin
              RespObj := TDextIocpResponse.Create(Session.Socket);
              RespObj.BindSession(Session);
              RawResponse := RespObj;
              Session.FRespObj := RespObj;
              Session.FRespIntf := RawResponse;
            end;
            RespObj.FSkip := Session.FSkip;
            if CloseAfter then
              RespObj.SetHeader('Connection', 'close')
            else if Info.Http10 then
              RespObj.SetHeader('Connection', 'keep-alive');
            try
              if Assigned(FEngine.FOnRequest) then
                FEngine.FOnRequest(Session.ConnIntf, RawRequest, RawResponse);
            finally
              RawResponse.Close;
              RawResponse := nil;
              RawRequest := nil;
            end;

            if CloseAfter then
            begin
              Session.BeginClose;
              Break;
            end;

            if not Info.Chunked then
            begin
              ConsumeLen := BodyOffset;
              if ContentLength > 0 then
                Inc(ConsumeLen, Integer(ContentLength));
            end;
            // else ConsumeLen already set to FramingEnd by TryDecode

            Session.FClock.Reset;
            if ConsumeLen >= Session.FAccumLen then
            begin
              Session.FAccumLen := 0;
              // Kept for the next request, unless a large body made it grow.
              if Length(Session.FAccum) > 65536 then
                Session.Accum := nil;
              Break;
            end
            else
            begin
              Move(Session.FAccum[ConsumeLen], Session.FAccum[0], Session.FAccumLen - ConsumeLen);
              Dec(Session.FAccumLen, ConsumeLen);
              Session.FClock.NoteHeadersStarted(GetTickCount64);
            end;
          end;
        end;

        // Keep-alive: post next async read on this connection
        if not Session.PostRecv then
        begin
          Session.Free;
          Dispose(IocpOverlapped);
        end;
      end;

      ioWrite:
      begin
        FreeWriteOverlapped(IocpOverlapped);
        Continue;
      end;
    end;
  end;
end;

{ TDextIocpEngine }

constructor TDextIocpEngine.Create(const AOptions: TServerEngineOptions);
var
  WsaData: TWsaData;
begin
  inherited Create;
  FOptions := AOptions;
  FListenSocket := INVALID_SOCKET;
  FIocp := 0;
  FRunning := False;
  FWorkers := TList.Create;
  FSessions := TList.Create;
  FSessionLock := TCriticalSection.Create;
  FTLSProvider := nil;
  if AOptions.UseHttps then
  begin
    var TLSOptions: TDextTLSOptions;
    TLSOptions := TDextTLSOptions.DefaultServer(AOptions.SslCertFile, AOptions.SslKeyFile);
    TLSOptions.CertHash := AOptions.SslCertHash;
    TLSOptions.StoreName := AOptions.SslCertStoreName;
    TLSOptions.Provider := 'Schannel';
    FTLSProvider := TDextSchannelContextProvider.Create(TLSOptions);
  end;

  if WSAStartup($0202, WsaData) <> 0 then
    raise EOSError.Create('WSAStartup failed');
end;

destructor TDextIocpEngine.Destroy;
begin
  Stop;
  FWorkers.Free;
  FSessions.Free;
  FSessionLock.Free;
  WSACleanup;
  inherited;
end;

procedure TDextIocpEngine.RegisterSession(ASession: TDextIocpSession);
begin
  FSessionLock.Enter;
  try
    FSessions.Add(ASession);
  finally
    FSessionLock.Leave;
  end;
end;

procedure TDextIocpEngine.UnregisterSession(ASession: TDextIocpSession);
begin
  FSessionLock.Enter;
  try
    FSessions.Remove(ASession);
  finally
    FSessionLock.Leave;
  end;
end;

procedure TDextIocpEngine.SweepTimeouts;
var
  I: Integer;
  Session: TDextIocpSession;
  NowTick: UInt64;
  Expired: TList;
begin
  NowTick := GetTickCount64;
  Expired := TList.Create;
  try
    FSessionLock.Enter;
    try
      for I := 0 to FSessions.Count - 1 do
      begin
        Session := TDextIocpSession(FSessions[I]);
        if Session.TimedOut(NowTick) then
          Expired.Add(Session);
      end;
    finally
      FSessionLock.Leave;
    end;
    for I := 0 to Expired.Count - 1 do
      TDextIocpSession(Expired[I]).CloseSession;
  finally
    Expired.Free;
  end;
end;

procedure TDextIocpEngine.Bind(const AAddress: string; APort: Word);
begin
  FAddress := AAddress;
  FListeningPort := APort;
end;

procedure TDextIocpEngine.LoadExtensions;
var
  Socket: TSocket;
  Bytes: DWORD;
  GuidAcceptEx: TGUID;
  GuidGetSockAddrs: TGUID;
  PtrAcceptEx: Pointer;
  PtrGetSockAddrs: Pointer;
begin
  Socket := WSASocket(AF_INET, SOCK_STREAM, IPPROTO_TCP, nil, 0, WSA_FLAG_OVERLAPPED);
  if Socket = INVALID_SOCKET then
    raise EOSError.Create('Failed to create temporary socket: ' + IntToStr(WSAGetLastError));

  try
    GuidAcceptEx := WSAID_ACCEPTEX;
    PtrAcceptEx := nil;
    if WSAIoctl(Socket, SIO_GET_EXTENSION_FUNCTION_POINTER, @GuidAcceptEx,
      SizeOf(GuidAcceptEx), @PtrAcceptEx, SizeOf(PtrAcceptEx), Bytes, nil, nil) <> 0 then
      raise EOSError.Create('WSAIoctl(WSAID_ACCEPTEX) failed with error code: ' +
        IntToStr(WSAGetLastError));

    GuidGetSockAddrs := WSAID_GETACCEPTEXSOCKADDRS;
    PtrGetSockAddrs := nil;
    if WSAIoctl(Socket, SIO_GET_EXTENSION_FUNCTION_POINTER, @GuidGetSockAddrs,
      SizeOf(GuidGetSockAddrs), @PtrGetSockAddrs, SizeOf(PtrGetSockAddrs), Bytes, nil, nil) <> 0 then
      raise EOSError.Create('WSAIoctl(WSAID_GETACCEPTEXSOCKADDRS) failed with error code: ' +
        IntToStr(WSAGetLastError));

    FAcceptEx := TAcceptEx(PtrAcceptEx);
    FGetAcceptExSockaddrs := TGetAcceptExSockaddrs(PtrGetSockAddrs);
  finally
    closesocket(Socket);
  end;

  if not Assigned(FAcceptEx) or not Assigned(FGetAcceptExSockaddrs) then
    raise EOSError.Create('Failed to load AcceptEx extension function pointers');
end;

procedure TDextIocpEngine.QueueAccept;
var
  AcceptSocket: TSocket;
  Overlapped: PIocpOverlapped;
  BytesReceived: DWORD;
  Ret: BOOL;
  Attempt: Integer;
begin
  if not FRunning then Exit;

  // Backpressure check against MaxConnections option
  if (FOptions.MaxConnections > 0) and (FActiveConnections >= FOptions.MaxConnections) then
    Exit;

  for Attempt := 1 to 50 do
  begin
    if not FRunning then Exit;

    AcceptSocket := WSASocket(AF_INET, SOCK_STREAM, IPPROTO_TCP, nil, 0, WSA_FLAG_OVERLAPPED);
    if AcceptSocket = INVALID_SOCKET then
    begin
      Sleep(1);
      Continue;
    end;

    New(Overlapped);
    FillChar(Overlapped^, SizeOf(TIocpOverlapped), 0);
    Overlapped.OpType := ioAccept;
    Overlapped.Socket := AcceptSocket;

    Ret := FAcceptEx(
      FListenSocket,
      AcceptSocket,
      @Overlapped.AddrBuffer[0],
      0,
      SizeOf(TSockAddrIn) + 16,
      SizeOf(TSockAddrIn) + 16,
      BytesReceived,
      POverlapped(Overlapped)
    );

    if Ret or (WSAGetLastError = WSA_IO_PENDING) then
      Exit;

    Dispose(Overlapped);
    closesocket(AcceptSocket);
    Sleep(1);
  end;
end;

procedure TDextIocpEngine.Start;
var
  Addr: TSockAddrIn;
  i: Integer;
  ThreadCount: Integer;
  InitialAccepts: Integer;
  Worker: TDextIocpWorker;
  Affinity: TDextProcessorGroupAffinity;
begin
  if FRunning then Exit;

  LoadExtensions;

  FIocp := CreateIoCompletionPort(INVALID_HANDLE_VALUE, 0, 0, 0);
  if FIocp = 0 then
    raise EOSError.Create('Failed to create completion port');

  FListenSocket := WSASocket(AF_INET, SOCK_STREAM, IPPROTO_TCP, nil, 0, WSA_FLAG_OVERLAPPED);
  if FListenSocket = INVALID_SOCKET then
    raise EOSError.Create('Failed to create listen socket');

  FillChar(Addr, SizeOf(Addr), 0);
  Addr.sin_family := AF_INET;
  Addr.sin_port := htons(FListeningPort);
  if (FAddress = '') or (FAddress = '0.0.0.0') then
    Addr.sin_addr.S_addr := INADDR_ANY
  else if SameText(FAddress, 'localhost') or (FAddress = '127.0.0.1') then
    Addr.sin_addr.S_addr := inet_addr('127.0.0.1')
  else
    Addr.sin_addr.S_addr := inet_addr(PAnsiChar(AnsiString(FAddress)));

  if Winapi.WinSock2.bind(FListenSocket, PSockAddr(@Addr)^, SizeOf(Addr)) = SOCKET_ERROR then
    raise EOSError.Create('Socket bind failed');

  if listen(FListenSocket, SOMAXCONN) = SOCKET_ERROR then
    raise EOSError.Create('Socket listen failed');

  // Associate listen socket with IOCP
  CreateIoCompletionPort(FListenSocket, FIocp, 0, 0);

  FRunning := True;

  // Queue initial accept operations
  InitialAccepts := 1024;
  if (FOptions.MaxConnections > 0) and (InitialAccepts > FOptions.MaxConnections) then
    InitialAccepts := FOptions.MaxConnections;

  for i := 1 to InitialAccepts do
    QueueAccept;

  // Start Worker Threads
  ThreadCount := FOptions.IoThreadCount;
  if ThreadCount <= 0 then
    ThreadCount := GetSystemLogicalProcessorCount;

  for i := 0 to ThreadCount - 1 do
  begin
    GetProcessorGroupAffinityForWorker(i, Affinity);
    Worker := TDextIocpWorker.Create(Self, FIocp, Affinity);
    FWorkers.Add(Worker);
    Worker.Start;
  end;
end;

procedure TDextIocpEngine.Stop(AGracefulTimeoutMs: Integer);
var
  I: Integer;
  Worker: TDextIocpWorker;
  BytesTransferred: DWORD;
  CompletionKey: ULONG_PTR;
  IocpOverlapped: PIocpOverlapped;
begin
  if not FRunning then Exit;

  FRunning := False;

  if FListenSocket <> INVALID_SOCKET then
  begin
    closesocket(FListenSocket);
    FListenSocket := INVALID_SOCKET;
  end;

  // Signal termination to all workers
  for I := 0 to FWorkers.Count - 1 do
  begin
    Worker := TDextIocpWorker(FWorkers[I]);
    Worker.Terminate;
  end;

  if FIocp <> 0 then
  begin
    // Post sentinels to wake up and terminate all worker threads
    for I := 0 to FWorkers.Count - 1 do
      PostQueuedCompletionStatus(FIocp, 0, 0, nil);
  end;

  for I := 0 to FWorkers.Count - 1 do
  begin
    Worker := TDextIocpWorker(FWorkers[I]);
    Worker.WaitFor;
    Worker.Free;
  end;
  FWorkers.Clear;

  if FIocp <> 0 then
  begin
    // Drain any remaining completions in the port (such as cancelled AcceptEx requests)
    repeat
      BytesTransferred := 0;
      CompletionKey := 0;
      IocpOverlapped := nil;
      GetQueuedCompletionStatus(FIocp, BytesTransferred, CompletionKey, POverlapped(IocpOverlapped), 0);
      if IocpOverlapped <> nil then
      begin
        case IocpOverlapped.OpType of
          ioAccept:
          begin
            if IocpOverlapped.Socket <> INVALID_SOCKET then
              closesocket(IocpOverlapped.Socket);
            Dispose(IocpOverlapped);
          end;
          ioWrite:
          begin
            if Assigned(IocpOverlapped.Data) then
              FreeMem(IocpOverlapped.Data);
            Dispose(IocpOverlapped);
          end;
          ioRead:
          begin
            Dispose(IocpOverlapped);
          end;
        end;
      end;
    until IocpOverlapped = nil;

    CloseHandle(FIocp);
    FIocp := 0;
  end;
end;

function TDextIocpEngine.GetActiveConnections: Integer;
begin
  Result := FActiveConnections;
end;

function TDextIocpEngine.GetListenPort: Word;
begin
  Result := FListeningPort;
end;

function TDextIocpEngine.GetTotalRequests: Int64;
begin
  Result := FTotalRequests;
end;

procedure TDextIocpEngine.SetOnConnection(const AHandler: TConnectionEventHandler);
begin
  FOnConnection := AHandler;
end;

procedure TDextIocpEngine.SetOnDisconnection(const AHandler: TConnectionEventHandler);
begin
  FOnDisconnection := AHandler;
end;

procedure TDextIocpEngine.SetOnRequest(const AHandler: TRequestEventHandler);
begin
  FOnRequest := AHandler;
end;

procedure TDextIocpEngine.SetOnUpgrade(const AHandler: TUpgradeEventHandler);
begin
  FOnUpgrade := AHandler;
end;

procedure TDextIocpEngine.SetConnectionHandler(const AHandler: IConnectionHandler);
begin
  FConnectionHandler := AHandler;
end;

{$ENDIF}

end.
