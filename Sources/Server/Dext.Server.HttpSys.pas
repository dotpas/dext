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
{  Windows HTTP Server (http.sys) driver implementation.                    }
{***************************************************************************}
unit Dext.Server.HttpSys;

interface

{$IFDEF MSWINDOWS}
uses
  System.Classes,
  System.SysUtils,
  System.SyncObjs,
  System.NetEncoding,
  Winapi.Windows,
  Winapi.Winsock2,
  Dext.Collections.Dict,
  Dext.Collections,
  Dext.Threading.ProcessorGroups,
  Dext.Server.Engine.Types,
  Dext.Server.Engine.Interfaces,
  Dext.Server.HttpSys.Api,
  Dext.WebSocket.Compression,
  Dext.Web.Interfaces,
  Dext.DI.Interfaces,
  Dext.Web.ResponseWriter;


type
  TDextHttpSysEngine = class;
  TDextHttpSysRequest = class;
  TDextHttpSysResponse = class;
  TDextHttpSysConnection = class;
  TDextHttpSysContext = class;

  TDextHttpSysOperationKind = (
    hokReceiveRequest,
    hokReceiveBody,
    hokSendHeaders,
    hokSendBody,
    hokWebSocketReceive,
    hokWebSocketSend
  );

  TDextHttpSysOperation = record
    Overlapped: TOverlapped;
    Kind: TDextHttpSysOperationKind;
    Context: Pointer;
    Generation: Cardinal;
  end;
  PDextHttpSysOperation = ^TDextHttpSysOperation;

  TDextHttpSysContext = class
  public
    FReceiveOp: TDextHttpSysOperation;
    FBodyOp: TDextHttpSysOperation;
    FBuffer: TBytes;
    FBufferCapacity: Cardinal;
    FGeneration: Cardinal;
    FRequestId: HTTP_REQUEST_ID;
    FRequest: TDextHttpSysRequest;
    FResponse: TDextHttpSysResponse;
    FResponseIntf: IDextRawResponse;
    // Set by Destroy: a request or response released while its context is
    // being destroyed must not hand the context back to a pool.
    FDestroying: Boolean;
    // The engine that owns the context. Read from here, not from FRequest or
    // FResponse: those are recycled (and freed when their pool is full) before
    // the context is told that their reference is gone.
    FEngine: TDextHttpSysEngine;
    FRequestIntf: IDextRawRequest;
    FConnection: TDextHttpSysConnection;
    FRefCount: Integer;
    FBodyEvent: TEvent;
    FBodyBytesReceived: DWORD;
    FBodyError: DWORD;
    FBodyBuffer: TBytes;
    FPrefetchedBody: TMemoryStream;
    constructor Create;
    destructor Destroy; override;
    procedure Reset;
    procedure ReleaseRequestReference;
    procedure ReleaseResponseReference;
  end;

  /// <summary>
  ///   Thread-safe, zero-allocation memory stream pool for http.sys responses.
  /// </summary>
  TDextHttpSysBufferPool = class
  private
    FPool: TList;
    FLock: TSpinLock;
    FMaxPoolSize: Integer;
  public
    constructor Create(AMaxPoolSize: Integer = 64);
    destructor Destroy; override;
    function Acquire: TMemoryStream;
    procedure Release(ABuffer: TMemoryStream);
  end;

  /// <summary>
  ///   Raw request implementation wrapper for Windows http.sys.
  /// </summary>
  TDextHttpSysRequest = class(TInterfacedObject, IDextRawRequest)
  private
    FEngine: TDextHttpSysEngine;
    FReqQueue: THandle;
    FRequest: PHTTP_REQUEST;
    FBodyStream: TCustomMemoryStream;
    FEntityBodyBuffer: TMemoryStream;
    FBodyRead: Boolean;
    FContext: TDextHttpSysContext;
    function GetMethod: string;
    function GetPath: string;
    function GetQueryString: string;
    function GetHeader(const AName: string): string;
    procedure PopulateHeaders(ADict: TDictionary<string, string>);
    function GetContentLength: Int64;
    function GetBodyStream: TStream;
    function _Release: Integer; stdcall;
  public
    /// <summary>Initializes a raw http.sys request wrapper.</summary>
    /// <param name="ARequest">Pointer to the native HTTP_REQUEST structure.</param>
    constructor Create(ARequest: PHTTP_REQUEST);
    /// <summary>Cleans up the request resources.</summary>
    destructor Destroy; override;
    procedure Init(AEngine: TDextHttpSysEngine; ARequest: PHTTP_REQUEST;
      AContext: TDextHttpSysContext = nil);
  end;

  /// <summary>
  ///   Raw response implementation wrapper for Windows http.sys.
  /// </summary>
  TDextHttpSysResponse = class(TInterfacedObject, IDextRawResponse,
    IDextRawResponseSink)
  private
    FEngine: TDextHttpSysEngine;
    FReqQueue: THandle;
    FRequestId: HTTP_REQUEST_ID;
    FHeadersSent: Boolean;
    FResponseComplete: Boolean;
    /// Set by Flush when the length is not known: the parts after it go in
    /// chunked framing (HTTP/1.1) ...
    FChunked: Boolean;
    /// ... or the response ends with the connection (HTTP/1.0).
    FCloseAtEnd: Boolean;
    /// The size line of the chunk sent by Close (kept until it completes).
    FChunkHead: array[0..19] of AnsiChar;
    /// True once the request was upgraded to a WebSocket: the 101 has gone
    /// out, the WebSocket connection owns the request from then on, and
    /// Flush and Close send nothing.
    FDetached: Boolean;
    FStatusCode: USHORT;
    FHeaderData: array[0..4095] of AnsiChar;
    FHeaderDataLen: Integer;
    FHeaderValues: array[0..29] of record
      Offset: Integer;
      Length: Integer;
    end;
    FReasonBuffer: array[0..127] of AnsiChar;
    FReasonLen: Integer;
    FResponseWriter: TDextResponseWriter;
    FUnknownHeaders: array[0..31] of HTTP_UNKNOWN_HEADER;
    FUnknownHeadersCount: Integer;
    FLastUnknownHeadersCount: Integer;
    FContext: TDextHttpSysContext;
    FSendOp: TDextHttpSysOperation;
    FNativeResponse: HTTP_RESPONSE;
    FChunks: TArray<HTTP_DATA_CHUNK>;
    // Buffers that merge several writer segments when the body has more
    // segments than one http.sys call accepts (see BuildEntityChunks). They
    // live exactly as long as the writer segments: released where the writer
    // is reset.
    FCoalesced: TArray<TBytes>;
    /// <summary>Fills FChunks with the writer segments and returns how many
    ///   chunks to pass to http.sys. Above MaxEntityChunks segments, consecutive
    ///   segments are copied into larger buffers so that the count stays within
    ///   the limit.</summary>
    function BuildEntityChunks(AReserve: Integer = 0): Integer;
    function FrameEntityChunks(ACount: Integer; ALast: Boolean): Integer;
    procedure ChooseBodyFraming;
    procedure SendBodyPart(AData: Pointer; ALength: Integer);
    function BufferedLength: Int64;
    /// <summary>Releases the segments and the merged buffers.</summary>
    procedure ResetBody;
    /// <summary>A send failed: cancel the request so that the client gets a
    ///   reset instead of waiting until its own timeout.</summary>
    procedure CancelRequest;
    procedure ResetUnknownHeaders;
    procedure SendHeadersInternal(AMoreData: Boolean);
    function _Release: Integer; stdcall;
    procedure SetHeaderInt(AIndex: Integer; AValue: Int64);
  public
    /// <summary>Initializes a new http.sys response wrapper.</summary>
    /// <param name="AEngine">The http.sys engine reference.</param>
    /// <param name="AReqQueue">Handle to the request queue.</param>
    /// <param name="ARequestId">The unique ID of the request to respond to.</param>
    constructor Create(AEngine: TDextHttpSysEngine; AReqQueue: THandle; ARequestId: HTTP_REQUEST_ID);
    /// <summary>Cleans up the response resources.</summary>
    destructor Destroy; override;
    procedure Init(AEngine: TDextHttpSysEngine; AReqQueue: THandle;
      ARequestId: HTTP_REQUEST_ID; AContext: TDextHttpSysContext = nil);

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
    /// <summary>Writes a raw byte span into response-owned segments.</summary>
    procedure WriteBytes(AData: Pointer; ALength: Integer);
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
  ///   Thread-safe, zero-allocation request pool for http.sys requests.
  /// </summary>
  TDextHttpSysRequestPool = class
  private
    FPool: TList;
    FLock: TSpinLock;
    FMaxPoolSize: Integer;
  public
    constructor Create(AMaxPoolSize: Integer = 64);
    destructor Destroy; override;
    function Acquire(AEngine: TDextHttpSysEngine; ARequest: PHTTP_REQUEST;
      AContext: TDextHttpSysContext = nil): TDextHttpSysRequest;
    procedure Release(ARequest: TDextHttpSysRequest);
  end;

  /// <summary>
  ///   Thread-safe, zero-allocation response pool for http.sys responses.
  /// </summary>
  TDextHttpSysResponsePool = class
  private
    FPool: TList;
    FLock: TSpinLock;
    FMaxPoolSize: Integer;
  public
    constructor Create(AMaxPoolSize: Integer = 64);
    destructor Destroy; override;
    function Acquire(AEngine: TDextHttpSysEngine; AReqQueue: THandle;
      ARequestId: HTTP_REQUEST_ID;
      AContext: TDextHttpSysContext = nil): TDextHttpSysResponse;
    procedure Release(AResponse: TDextHttpSysResponse);
  end;

  TDextHttpSysWebSocketConnection = class(TInterfacedObject,
    IDextWebSocketConnection, IDextAsyncWebSocketConnection,
    IDextWebSocketQueueMetrics, IDextCompressedWebSocketConnection)
  private
    FEngine: TDextHttpSysEngine;
    FConnectionId: UInt64;
    FReqQueue: THandle;
    FRequestId: HTTP_REQUEST_ID;
    FClosed: Boolean;
    FClosing: Boolean;
    FClosedNotified: Boolean;
    FAsyncMode: Boolean;
    FReceiveActive: Boolean;
    FSendActive: Boolean;
    FReceiveOp: TDextHttpSysOperation;
    FSendOp: TDextHttpSysOperation;
    FReceiveBuffer: TBytes;
    FCurrentSend: TBytes;
    FSendChunk: HTTP_DATA_CHUNK_INMEMORY;
    FCurrentDisconnect: Boolean;
    FSendQueue: IQueue<TBytes>;
    FQueuedBytes: NativeInt;
    FPeakQueuedBytes: NativeInt;
    FRejectedSendCount: Int64;
    FCompressionEnabled: Boolean;
    FLock: TCriticalSection;
    FOnData: TWebSocketDataEvent;
    FOnClosed: TWebSocketClosedEvent;
    procedure SendFrameSync(const AFrame: TBytes);
    procedure PostReceive;
    procedure PostNextSend;
    procedure CompleteReceive(ATransferred, AError: DWORD);
    procedure CompleteSend(ATransferred, AError: DWORD);
    procedure NotifyClosed;
  public
    constructor Create(AEngine: TDextHttpSysEngine; AConnectionId: UInt64;
      AReqQueue: THandle; ARequestId: HTTP_REQUEST_ID;
      const ASecWebSocketKey, ASecWebSocketExtensions: string);
    destructor Destroy; override;
    
    function GetConnectionId: UInt64;
    procedure SendText(const AText: string);
    procedure SendBinary(const AData: TBytes);
    procedure SendFrame(const AFrame: TBytes);
    procedure Close(AStatusCode: Word = 1000; const AReason: string = '');
    function Receive(var ABuffer: TBytes; AOffset, ACount: Integer): Integer;
    procedure SetOnData(const AHandler: TWebSocketDataEvent);
    procedure SetOnClosed(const AHandler: TWebSocketClosedEvent);
    procedure StartReceive;
    function GetPendingSendBytes: NativeInt;
    function GetPeakPendingSendBytes: NativeInt;
    function GetRejectedSendCount: Int64;
    function IsCompressionEnabled: Boolean;
    function CompressMessage(const AData: TBytes): TBytes;
    function DecompressMessage(const AData: TBytes): TBytes;
  end;

  /// <summary>
  ///   Raw connection implementation wrapper for Windows http.sys.
  /// </summary>
  TDextHttpSysConnection = class(TInterfacedObject, IDextServerConnection, IDextTlsInfo)
  private
    FConnectionId: HTTP_CONNECTION_ID;
    FSecure: Boolean;
    FTlsVersion: string;
    FTlsCipher: string;
    FTlsGroup: string;
    FLocalPort: Word;
    FRemotePort: Word;
    FRemoteAddress: string;
    FReqQueue: THandle;
    FRequestId: HTTP_REQUEST_ID;
    FSecWebSocketKey: string;
    FSecWebSocketExtensions: string;
    FEngine: TDextHttpSysEngine;
    /// The response of the same request (set by the worker): detached by
    /// UpgradeToWebSocket.
    FResponse: TDextHttpSysResponse;
  public
    /// <summary>Initializes a new http.sys connection wrapper.</summary>
    /// <param name="ARequest">The native HTTP_REQUEST structure of the connection.</param>
    constructor Create(AEngine: TDextHttpSysEngine;
      const ARequest: HTTP_REQUEST; AReqQueue: THandle);
    procedure Init(AEngine: TDextHttpSysEngine;
      const ARequest: HTTP_REQUEST; AReqQueue: THandle);
    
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
    /// <summary>True while the client connection is still open.</summary>
    function IsConnected: Boolean;
    /// <summary>TLS version reported by Http.sys, or empty when the OS did not report it.</summary>
    function GetTlsVersion: string;
    /// <summary>TLS cipher reported by Http.sys, or empty when the OS did not report it.</summary>
    function GetTlsCipher: string;
    /// <summary>TLS group reported by Http.sys, or empty when the OS did not report it.</summary>
    function GetTlsGroup: string;
    /// <summary>Closes the connection.</summary>
    procedure Close;

    /// <summary>Checks if connection upgrade is supported.</summary>
    function SupportsUpgrade: Boolean;
    /// <summary>Upgrades the active connection to WebSockets.</summary>
    function UpgradeToWebSocket: IDextWebSocketConnection;
  end;

  /// <summary>
  ///   Worker thread for processing request queue events.
  /// </summary>
  TDextHttpSysWorker = class(TThread)
  private
    FEngine: TDextHttpSysEngine;
    FReqQueue: THandle;
    FAffinity: TDextProcessorGroupAffinity;
    FRequestCache: TDextHttpSysRequest;
    FResponseCache: TDextHttpSysResponse;
    FConnectionCache: TDextHttpSysConnection;
    procedure DispatchRequest(AContext: TDextHttpSysContext);
    procedure PostBodyReceive(AContext: TDextHttpSysContext);
    procedure RejectPayloadTooLarge(AContext: TDextHttpSysContext);
  protected
    procedure Execute; override;
  public
    /// <summary>Initializes the http.sys worker thread.</summary>
    /// <param name="AEngine">The http.sys engine instance.</param>
    /// <param name="AReqQueue">Handle to the request queue.</param>
    constructor Create(AEngine: TDextHttpSysEngine; AReqQueue: THandle; const AAffinity: TDextProcessorGroupAffinity);
    destructor Destroy; override;
  end;

  /// <summary>
  ///   Native Windows kernel-mode http.sys Dext server engine.
  /// </summary>
  TDextHttpSysEngine = class(TInterfacedObject, IDextServerEngine)
  private
    FOptions: TServerEngineOptions;
    FServerSessionId: HTTP_SERVER_SESSION_ID;
    FUrlGroupId: HTTP_URL_GROUP_ID;
    FReqQueue: THandle;
    FRunning: Boolean;
    FListeningPort: Word;
    FAddress: string;
    
    FOnConnection: TConnectionEventHandler;
    FOnDisconnection: TConnectionEventHandler;
    FOnRequest: TRequestEventHandler;
    FOnUpgrade: TUpgradeEventHandler;

    FActiveConnections: Integer;
    FTotalRequests: Int64;

    FIocp: THandle;
    FContextPool: TList;
    FAllContexts: TList;
    FContextPoolLock: TSpinLock;
    FWorkers: TList;
    FBufferPool: TDextHttpSysBufferPool;
    FRequestPool: TDextHttpSysRequestPool;
    FResponsePool: TDextHttpSysResponsePool;
    // FILE_SKIP_COMPLETION_PORT_ON_SUCCESS is set on the request queue (only
    // with the SkipIocpOnSuccess option, and only if Windows accepts it).
    FSkipIocpOnSuccess: Boolean;
    procedure RegisterSslBinding;
    procedure InitializeHttpSys;
    procedure ConfigureTimeouts;
    procedure ConfigureLimits;
    procedure RecycleRequest(ARequest: TDextHttpSysRequest);
    procedure RecycleResponse(AResponse: TDextHttpSysResponse);
    function AcquireContext: TDextHttpSysContext;
    procedure ReleaseContext(AContext: TDextHttpSysContext);
    procedure PostReceiveRequest(AContext: TDextHttpSysContext);
  public
    /// <summary>Initializes a new http.sys server engine.</summary>
    /// <param name="AOptions">The engine configuration options.</param>
    constructor Create(const AOptions: TServerEngineOptions);
    /// <summary>Destroys the engine and releases resources.</summary>
    destructor Destroy; override;

    /// <summary>Binds the engine to the specified address and port.</summary>
    /// <param name="AAddress">IP address to bind to.</param>
    /// <param name="APort">Port to listen on.</param>
    procedure Bind(const AAddress: string; APort: Word);
    /// <summary>Starts the http.sys request queue listener and worker threads.</summary>
    procedure Start;
    /// <summary>Stops the engine and closes the request queue.</summary>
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
    /// <summary>Sets the custom connection handler (unsupported for HTTP.sys).</summary>
    procedure SetConnectionHandler(const AHandler: IConnectionHandler);

    /// <summary>Static factory method for creating and registering the http.sys web host.</summary>
    class function Factory(Port: Integer; Pipeline: TRequestDelegate; Services: IServiceProvider): IWebHost; static;
    property BufferPool: TDextHttpSysBufferPool read FBufferPool;
  end;

/// <summary>
///   The worker threads the engine starts: IoThreadCount, or four per logical
///   processor when it is 0.
/// </summary>
function HttpSysWorkerCount(const AOptions: TServerEngineOptions): Integer;

/// <summary>
///   The receives the engine keeps posted for AWorkers workers:
///   OutstandingReceives when set; otherwise AWorkers x OutstandingReceiveDepth
///   (1..8) when IoThreadCount is set, as before; otherwise (the default) one
///   per logical processor, and OutstandingReceiveDepth is not used.
/// </summary>
function HttpSysReceiveCount(const AOptions: TServerEngineOptions;
  AWorkers: Integer): Integer;
{$ENDIF}

implementation

{$IFDEF MSWINDOWS}
uses
  System.SysConst,
  Dext.WebSocket.Handshake,
  Dext.WebSocket.Protocol,
  Dext.Core.Span,
  Dext.Utils,
  Dext.Http.Safety;

const
  FILE_SKIP_COMPLETION_PORT_ON_SUCCESS = $1;
  FILE_SKIP_SET_EVENT_ON_HANDLE = $2;

function SetFileCompletionNotificationModes(FileHandle: THandle;
  Flags: UCHAR): BOOL; stdcall; external kernel32
  name 'SetFileCompletionNotificationModes';

const
  // Handlers wait on databases and remote calls: the extra workers take
  // requests while the others wait, and only run then.
  HttpSysWorkersPerProcessor = 4;

function HttpSysWorkerCount(const AOptions: TServerEngineOptions): Integer;
begin
  Result := AOptions.IoThreadCount;
  if Result <= 0 then
    Result := HttpSysWorkersPerProcessor * GetSystemLogicalProcessorCount;
end;

// The depth as Start always clamped it.
function ClampedReceiveDepth(const AOptions: TServerEngineOptions): Integer;
begin
  Result := AOptions.OutstandingReceiveDepth;
  if Result < 1 then
    Result := 2
  else if Result > 8 then
    Result := 8;
end;

function HttpSysReceiveCount(const AOptions: TServerEngineOptions;
  AWorkers: Integer): Integer;
begin
  Result := AOptions.OutstandingReceives;
  if Result > 0 then
    Exit;
  if AOptions.IoThreadCount > 0 then
    Exit(AWorkers * ClampedReceiveDepth(AOptions));
  // The default: one receive per logical processor, however many workers.
  // More posted receives only crowd the completion port.
  Result := GetSystemLogicalProcessorCount;
end;

var
  KnownRequestHeadersMapGlobal: TDictionary<string, Integer>;
  KnownResponseHeadersMapGlobal: TDictionary<string, Integer>;

threadvar
  FLocalContextPool: TList;
  FLocalRequestPool: TList;
  FLocalResponsePool: TList;

/// <summary>Frees the calling thread's lock-free pools.</summary>
/// <remarks>
///   These are threadvars, so only the owning thread can release them, and any
///   thread that touches Acquire/Release creates them lazily. Worker threads do
///   it when their loop ends -- but so must the thread that calls Start, which
///   pre-posts the initial receives from there
///   (PostReceiveRequest(AcquireContext)) and so ends up owning a pool nobody
///   was freeing. The lists hold pointers to objects the engine owns, so
///   freeing the list is all that belongs here.
/// </remarks>
procedure ReleaseThreadLocalPools;
begin
  FreeAndNil(FLocalContextPool);
  FreeAndNil(FLocalRequestPool);
  FreeAndNil(FLocalResponsePool);
end;

{ TDextHttpSysContext }

constructor TDextHttpSysContext.Create;
begin
  inherited Create;
  FReceiveOp.Kind := hokReceiveRequest;
  FReceiveOp.Context := Self;
  FBodyOp.Kind := hokReceiveBody;
  FBodyOp.Context := Self;
  FBodyEvent := TEvent.Create(nil, False, False, '');
  // FBodyBuffer (64 KB) is allocated by PostBodyReceive, the first time a body
  // has to be received apart: most requests never need it.
  FPrefetchedBody := TMemoryStream.Create;
  FBufferCapacity := 16384;
  SetLength(FBuffer, FBufferCapacity);
  FGeneration := 1;
  FRequestId := 0;
  FRequest := nil;
  FResponse := nil;
  FConnection := nil;
  FBodyBytesReceived := 0;
  FBodyError := 0;
end;

destructor TDextHttpSysContext.Destroy;
begin
  // Let go of the request and the response while the context is still whole.
  // Releasing the last response reference used to call ReleaseContext on this
  // very context, after its streams were freed (Reset then touched a freed
  // TMemoryStream) and into the thread-local pool of the destroying thread
  // (the next Start on that thread took a dead context from it).
  FDestroying := True;
  FResponseIntf := nil;
  FRequestIntf := nil;
  FPrefetchedBody.Free;
  FBodyEvent.Free;
  inherited;
end;

procedure TDextHttpSysContext.Reset;
begin
  Inc(FGeneration);
  if FGeneration = 0 then
    FGeneration := 1;
  FRequestId := 0;
  FRequest := nil;
  FResponse := nil;
  FResponseIntf := nil;
  FRequestIntf := nil;
  FConnection := nil;
  FillChar(FReceiveOp.Overlapped, SizeOf(TOverlapped), 0);
  FillChar(FBodyOp.Overlapped, SizeOf(TOverlapped), 0);
  FBodyEvent.ResetEvent;
  FBodyBytesReceived := 0;
  FBodyError := ERROR_SUCCESS;
  FPrefetchedBody.Size := 0;
  FPrefetchedBody.Position := 0;
end;

procedure TDextHttpSysContext.ReleaseRequestReference;
begin
  if (TInterlocked.Decrement(FRefCount) = 0) and not FDestroying then
    FEngine.ReleaseContext(Self);
end;

procedure TDextHttpSysContext.ReleaseResponseReference;
begin
  if (TInterlocked.Decrement(FRefCount) = 0) and not FDestroying then
    FEngine.ReleaseContext(Self);
end;

{ TDextHttpSysEngine Context helpers }

function TDextHttpSysEngine.AcquireContext: TDextHttpSysContext;
begin
  if FLocalContextPool = nil then
    FLocalContextPool := TList.Create;

  if FLocalContextPool.Count > 0 then
  begin
    Result := TDextHttpSysContext(FLocalContextPool.Last);
    FLocalContextPool.Delete(FLocalContextPool.Count - 1);
  end
  else
  begin
    FContextPoolLock.Enter;
    try
      if FContextPool.Count > 0 then
      begin
        Result := TDextHttpSysContext(FContextPool.Last);
        FContextPool.Delete(FContextPool.Count - 1);
      end
      else
      begin
        Result := TDextHttpSysContext.Create;
        Result.FEngine := Self;
        FAllContexts.Add(Result);
      end;
    finally
      FContextPoolLock.Exit;
    end;
  end;
end;

procedure TDextHttpSysEngine.ReleaseContext(AContext: TDextHttpSysContext);
var
  LocalMax: Integer;
begin
  AContext.Reset;
  if FLocalContextPool = nil then
    FLocalContextPool := TList.Create;

  LocalMax := FOptions.HttpSysContextsPerThread;
  if LocalMax <= 0 then
    LocalMax := DefaultHttpSysContextsPerThread;
  if FLocalContextPool.Count < LocalMax then
  begin
    FLocalContextPool.Add(AContext);
  end
  else
  begin
    FContextPoolLock.Enter;
    try
      FContextPool.Add(AContext);
    finally
      FContextPoolLock.Exit;
    end;
  end;
end;

function RequeueIfCompletedInline(AEngine: TDextHttpSysEngine;
  AResult, ABytes: ULONG; AOverlapped: POverlapped): ULONG;
begin
  // With FILE_SKIP_COMPLETION_PORT_ON_SUCCESS an immediate success queues no
  // packet: post it, so that the worker loop sees the operation as before.
  // Every other case (no engine, the mode off, a pending or failed call) is
  // returned unchanged. If the packet cannot be posted (the port is gone: the
  // engine is stopping) the error is returned, so the caller takes its error
  // path and releases what it holds: otherwise the completion would be lost
  // and the context never released.
  Result := AResult;
  if (AEngine = nil) or not AEngine.FSkipIocpOnSuccess or
     (AResult <> ERROR_SUCCESS) then
    Exit;
  if not PostQueuedCompletionStatus(AEngine.FIocp, ABytes, 1, AOverlapped) then
  begin
    Result := GetLastError;
    if (Result = ERROR_SUCCESS) or (Result = ERROR_IO_PENDING) then
      Result := ERROR_INVALID_HANDLE;
  end;
end;

procedure TDextHttpSysEngine.PostReceiveRequest(AContext: TDextHttpSysContext);
var
  Ret: ULONG;
  BytesReturned: ULONG;
  Request: PHTTP_REQUEST;
begin
  BytesReturned := 0;
  if AContext.FRequestId = 0 then
    AContext.Reset
  else
    FillChar(AContext.FReceiveOp.Overlapped, SizeOf(TOverlapped), 0);
  AContext.FReceiveOp.Generation := AContext.FGeneration;
  
  Ret := HttpReceiveHttpRequest(
    FReqQueue,
    AContext.FRequestId,
    HTTP_RECEIVE_REQUEST_FLAG_COPY_BODY,
    PHTTP_REQUEST(@AContext.FBuffer[0]),
    AContext.FBufferCapacity,
    BytesReturned,
    @AContext.FReceiveOp.Overlapped
  );
  Ret := RequeueIfCompletedInline(Self, Ret, BytesReturned,
    @AContext.FReceiveOp.Overlapped);

  if (Ret <> ERROR_SUCCESS) and (Ret <> ERROR_IO_PENDING) then
  begin
    if Ret = ERROR_MORE_DATA then
    begin
      if (FOptions.MaxRequestHeaderSize > 0) and
         (BytesReturned > Cardinal(FOptions.MaxRequestHeaderSize)) then
      begin
        ReleaseContext(AContext);
        Exit;
      end;
      Request := PHTTP_REQUEST(@AContext.FBuffer[0]);
      AContext.FRequestId := Request.RequestId;
      AContext.FBufferCapacity := BytesReturned;
      SetLength(AContext.FBuffer, AContext.FBufferCapacity);
      PostReceiveRequest(AContext);
    end
    else
      ReleaseContext(AContext);
  end;
end;

{ TDextHttpSysBufferPool }

constructor TDextHttpSysBufferPool.Create(AMaxPoolSize: Integer);
begin
  inherited Create;
  // A zeroed TSpinLock has thread tracking on; the pools do not need it.
  FLock := TSpinLock.Create(False);
  FPool := TList.Create;
  FMaxPoolSize := AMaxPoolSize;
end;

destructor TDextHttpSysBufferPool.Destroy;
var
  Item: Pointer;
begin
  FLock.Enter;
  try
    for Item in FPool do
      TMemoryStream(Item).Free;
    FPool.Free;
  finally
    FLock.Exit;
  end;
  inherited;
end;

function TDextHttpSysBufferPool.Acquire: TMemoryStream;
begin
  Result := nil;
  FLock.Enter;
  try
    if FPool.Count > 0 then
    begin
      Result := TMemoryStream(FPool.Last);
      FPool.Delete(FPool.Count - 1);
    end;
  finally
    FLock.Exit;
  end;
  if Result = nil then
  begin
    Result := TMemoryStream.Create;
    Result.Size := 65536; // Pre-allocated 64KB initial buffer
    Result.Position := 0;
  end;
end;

procedure TDextHttpSysBufferPool.Release(ABuffer: TMemoryStream);
var
  Pooled: Boolean;
begin
  if ABuffer = nil then Exit;

  Pooled := False;
  FLock.Enter;
  try
    if FPool.Count < FMaxPoolSize then
    begin
      ABuffer.Position := 0;
      if ABuffer.Size > 65536 then
        ABuffer.Size := 65536;
      FPool.Add(ABuffer);
      Pooled := True;
    end;
  finally
    FLock.Exit;
  end;
  // A full pool frees the buffer outside the lock
  if not Pooled then
    ABuffer.Free;
end;

{ TDextHttpSysRequest }

constructor TDextHttpSysRequest.Create(ARequest: PHTTP_REQUEST);
begin
  inherited Create;
  FRequest := ARequest;
  FBodyStream := nil;
  FEntityBodyBuffer := TMemoryStream.Create;
  FEngine := nil;
  FReqQueue := 0;
  FBodyRead := False;
end;

destructor TDextHttpSysRequest.Destroy;
begin
  if Assigned(FEntityBodyBuffer) then
    FEntityBodyBuffer.Free;
  if Assigned(FBodyStream) then
    FBodyStream.Free;
  inherited;
end;

procedure TDextHttpSysRequest.Init(AEngine: TDextHttpSysEngine; ARequest: PHTTP_REQUEST;
  AContext: TDextHttpSysContext = nil);
begin
  FEngine := AEngine;
  if Assigned(AEngine) then
    FReqQueue := AEngine.FReqQueue
  else
    FReqQueue := 0;
  FRequest := ARequest;
  FContext := AContext;
  FBodyRead := False;
  if Assigned(FBodyStream) then
  begin
    FBodyStream.Size := 0;
    FBodyStream.Position := 0;
  end;
  if Assigned(FEntityBodyBuffer) then
  begin
    FEntityBodyBuffer.Size := 0;
    FEntityBodyBuffer.Position := 0;
  end;
end;

function TDextHttpSysRequest._Release: Integer;
var
  LContext: TDextHttpSysContext;
begin
  Result := TInterlocked.Decrement(FRefCount);
  if Result = 0 then
  begin
    LContext := FContext;
    if Assigned(FEngine) then
      FEngine.RecycleRequest(Self)
    else
      Destroy;
    if LContext <> nil then
      LContext.ReleaseRequestReference;
  end;
end;

function TDextHttpSysRequest.GetBodyStream: TStream;
begin
  if FContext <> nil then
  begin
    FContext.FPrefetchedBody.Position := 0;
    FBodyRead := True;
    Exit(FContext.FPrefetchedBody);
  end;

  if FBodyStream = nil then
    FBodyStream := TMemoryStream.Create;
  FBodyRead := True;
  FBodyStream.Position := 0;
  Result := FBodyStream;
end;

function TDextHttpSysRequest.GetContentLength: Int64;
var
  Header: HTTP_KNOWN_HEADER;
  P: PAnsiChar;
  i: Integer;
  Digit: Integer;
begin
  Result := 0;
  Header := FRequest.Headers.KnownHeaders[11];
  if (Header.RawValueLength = 0) or (Header.pRawValue = nil) then
    Exit;

  P := PAnsiChar(Header.pRawValue);
  for i := 0 to Header.RawValueLength - 1 do
  begin
    Digit := Ord(P[i]) - Ord('0');
    if (Digit < 0) or (Digit > 9) then
      Exit(0);
    Result := (Result * 10) + Digit;
  end;
end;

const
  HTTP_KNOWN_REQUEST_HEADERS: array[0..40] of string = (
    'Cache-Control', 'Connection', 'Date', 'Keep-Alive', 'Pragma', 'Trailer',
    'Transfer-Encoding', 'Upgrade', 'Via', 'Warning', 'Allow', 'Content-Length',
    'Content-Type', 'Content-Encoding', 'Content-Language', 'Content-Location',
    'Content-MD5', 'Content-Range', 'Expires', 'Last-Modified', 'Accept',
    'Accept-Charset', 'Accept-Encoding', 'Accept-Language', 'Authorization',
    'Cookie', 'Expect', 'From', 'Host', 'If-Match', 'If-Modified-Since',
    'If-None-Match', 'If-Range', 'If-Unmodified-Since', 'Max-Forwards',
    'Proxy-Authorization', 'Referer', 'Range', 'TE', 'Translate', 'User-Agent'
  );

  HTTP_KNOWN_RESPONSE_HEADERS: array[0..29] of string = (
    'Cache-Control', 'Connection', 'Date', 'Keep-Alive', 'Pragma', 'Trailer',
    'Transfer-Encoding', 'Upgrade', 'Via', 'Warning', 'Allow', 'Content-Length',
    'Content-Type', 'Content-Encoding', 'Content-Language', 'Content-Location',
    'Content-MD5', 'Content-Range', 'Expires', 'Last-Modified', 'Accept-Ranges',
    'Age', 'ETag', 'Location', 'Proxy-Authenticate', 'Retry-After', 'Server',
    'Set-Cookie', 'Vary', 'Www-Authenticate'
  );

function TryGetCommonKnownRequestHeaderIndex(const AName: string;
  out AIndex: Integer): Boolean;
begin
  Result := True;
  case Length(AName) of
    4:
      if AName = 'Host' then
        AIndex := 28
      else
        Result := False;
    6:
      if AName = 'Cookie' then
        AIndex := 25
      else
        Result := False;
    10:
      if AName = 'Connection' then
        AIndex := 1
      else
        Result := False;
    12:
      if AName = 'Content-Type' then
        AIndex := 12
      else
        Result := False;
    14:
      if AName = 'Content-Length' then
        AIndex := 11
      else
        Result := False;
    15:
      if AName = 'Accept-Encoding' then
        AIndex := 22
      else
        Result := False;
  else
    Result := False;
  end;
end;

function TDextHttpSysRequest.GetHeader(const AName: string): string;
var
  Index: Integer;
  I: Integer;
  UnknownName: string;
begin
  Result := '';
  // Check known headers. Common framework lookups avoid dictionary hashing.
  if TryGetCommonKnownRequestHeaderIndex(AName, Index) or
     KnownRequestHeadersMapGlobal.TryGetValue(AName, Index) then
  begin
    if FRequest.Headers.KnownHeaders[Index].RawValueLength > 0 then
    begin
      SetString(Result, PAnsiChar(FRequest.Headers.KnownHeaders[Index].pRawValue), FRequest.Headers.KnownHeaders[Index].RawValueLength);
      Exit;
    end;
  end;

  // Check unknown headers
  if (FRequest.Headers.UnknownHeaderCount > 0) and (FRequest.Headers.pUnknownHeaders <> nil) then
  begin
    for I := 0 to FRequest.Headers.UnknownHeaderCount - 1 do
    begin
      SetString(UnknownName, PAnsiChar(PHTTP_UNKNOWN_HEADER_ARRAY(FRequest.Headers.pUnknownHeaders)^[I].pName), PHTTP_UNKNOWN_HEADER_ARRAY(FRequest.Headers.pUnknownHeaders)^[I].NameLength);
      if SameText(UnknownName, AName) then
      begin
        SetString(Result, PAnsiChar(PHTTP_UNKNOWN_HEADER_ARRAY(FRequest.Headers.pUnknownHeaders)^[I].pRawValue), PHTTP_UNKNOWN_HEADER_ARRAY(FRequest.Headers.pUnknownHeaders)^[I].RawValueLength);
        Exit;
      end;
    end;
  end;
end;

procedure TDextHttpSysRequest.PopulateHeaders(ADict: TDictionary<string, string>);
var
  I: Integer;
  Val: string;
  UnknownName: string;
begin
  for I := 0 to 40 do
  begin
    if FRequest.Headers.KnownHeaders[I].RawValueLength > 0 then
    begin
      SetString(Val, PAnsiChar(FRequest.Headers.KnownHeaders[I].pRawValue), FRequest.Headers.KnownHeaders[I].RawValueLength);
      ADict.AddOrSetValue(HTTP_KNOWN_REQUEST_HEADERS[I], Val);
    end;
  end;

  if (FRequest.Headers.UnknownHeaderCount > 0) and (FRequest.Headers.pUnknownHeaders <> nil) then
  begin
    for I := 0 to FRequest.Headers.UnknownHeaderCount - 1 do
    begin
      SetString(UnknownName, PAnsiChar(PHTTP_UNKNOWN_HEADER_ARRAY(FRequest.Headers.pUnknownHeaders)^[I].pName), PHTTP_UNKNOWN_HEADER_ARRAY(FRequest.Headers.pUnknownHeaders)^[I].NameLength);
      SetString(Val, PAnsiChar(PHTTP_UNKNOWN_HEADER_ARRAY(FRequest.Headers.pUnknownHeaders)^[I].pRawValue), PHTTP_UNKNOWN_HEADER_ARRAY(FRequest.Headers.pUnknownHeaders)^[I].RawValueLength);
      ADict.AddOrSetValue(UnknownName, Val);
    end;
  end;
end;

function TDextHttpSysRequest.GetMethod: string;
begin
  case FRequest.Verb of
    HttpVerbGET: Result := 'GET';
    HttpVerbPOST: Result := 'POST';
    HttpVerbPUT: Result := 'PUT';
    HttpVerbDELETE: Result := 'DELETE';
    HttpVerbOPTIONS: Result := 'OPTIONS';
    HttpVerbHEAD: Result := 'HEAD';
    HttpVerbTRACE: Result := 'TRACE';
    HttpVerbCONNECT: Result := 'CONNECT';
  else
    if FRequest.pUnknownVerb <> nil then
      SetString(Result, PAnsiChar(FRequest.pUnknownVerb), FRequest.UnknownVerbLength)
    else
      Result := 'GET';
  end;
end;

function TDextHttpSysRequest.GetPath: string;
begin
  if FRequest.CookedUrl.pAbsPath <> nil then
    SetString(Result, FRequest.CookedUrl.pAbsPath, FRequest.CookedUrl.AbsPathLength div SizeOf(WideChar))
  else
    Result := '/';
end;

// Forward request implementation properties
function TDextHttpSysRequest.GetQueryString: string;
begin
  if FRequest.CookedUrl.pQueryString <> nil then
    SetString(Result, FRequest.CookedUrl.pQueryString, FRequest.CookedUrl.QueryStringLength div SizeOf(WideChar))
  else
    Result := '';
end;

{ TDextHttpSysResponse }

constructor TDextHttpSysResponse.Create(AEngine: TDextHttpSysEngine; AReqQueue: THandle; ARequestId: HTTP_REQUEST_ID);
begin
  inherited Create;
  FEngine := AEngine;
  FReqQueue := AReqQueue;
  FRequestId := ARequestId;
  FHeadersSent := False;
  FResponseComplete := False;
  FChunked := False;
  FCloseAtEnd := False;
  FDetached := False;
  FStatusCode := 200;

  FReasonBuffer[0] := 'O';
  FReasonBuffer[1] := 'K';
  FReasonBuffer[2] := #0;
  FReasonLen := 2;

  FHeaderDataLen := 0;
  FillChar(FHeaderValues, SizeOf(FHeaderValues), 0);
  FUnknownHeadersCount := 0;
  FLastUnknownHeadersCount := 0;
  FillChar(FUnknownHeaders, SizeOf(FUnknownHeaders), 0);

  FResponseWriter.Init;
end;

destructor TDextHttpSysResponse.Destroy;
begin
  // Reset releases response buffers; Clear also releases the dynamically
  // grown segment table allocated by GrowSegments.
  FResponseWriter.Clear;
  inherited;
end;

procedure TDextHttpSysResponse.Init(AEngine: TDextHttpSysEngine; AReqQueue: THandle;
  ARequestId: HTTP_REQUEST_ID; AContext: TDextHttpSysContext = nil);
begin
  FEngine := AEngine;
  FReqQueue := AReqQueue;
  FRequestId := ARequestId;
  FContext := AContext;
  FHeadersSent := False;
  FResponseComplete := False;
  FChunked := False;
  FCloseAtEnd := False;
  FDetached := False;
  FStatusCode := 200;

  FReasonBuffer[0] := 'O';
  FReasonBuffer[1] := 'K';
  FReasonBuffer[2] := #0;
  FReasonLen := 2;

  FHeaderDataLen := 0;
  FillChar(FHeaderValues, SizeOf(FHeaderValues), 0);
  ResetUnknownHeaders;

  // Clear, not Reset: Reset returns the segments but keeps the segment table
  // grown by GrowSegments, and Init then overwrites the pointer to it. The
  // table of every reused response larger than 32 segments was lost. Clear
  // releases it, as the destructor does.
  FResponseWriter.Clear;
  FResponseWriter.Init;
  FCoalesced := nil;

  FSendOp.Kind := hokSendBody;
  FSendOp.Context := AContext;
  if AContext <> nil then
    FSendOp.Generation := AContext.FGeneration;
end;

function TDextHttpSysResponse._Release: Integer;
var
  LContext: TDextHttpSysContext;
begin
  Result := TInterlocked.Decrement(FRefCount);
  if Result = 0 then
  begin
    LContext := FContext;
    if Assigned(FEngine) then
      FEngine.RecycleResponse(Self)
    else
      Destroy;
    if LContext <> nil then
      LContext.ReleaseResponseReference;
  end;
end;

procedure TDextHttpSysResponse.SetHeaderInt(AIndex: Integer; AValue: Int64);
var
  Temp: array[0..31] of AnsiChar;
  P: PAnsiChar;
  Val: Int64;
  Len: Integer;
begin
  if FHeadersSent then
    raise EInvalidOp.Create('Headers already sent');

  Val := AValue;
  P := @Temp[31];
  P^ := #0;
  Len := 0;
  if Val = 0 then
  begin
    Dec(P);
    P^ := '0';
    Inc(Len);
  end
  else
  begin
    while Val > 0 do
    begin
      Dec(P);
      P^ := AnsiChar(Ord('0') + (Val mod 10));
      Val := Val div 10;
      Inc(Len);
    end;
  end;

  if FHeaderDataLen + Len >= SizeOf(FHeaderData) then
    Exit;

  Move(P^, FHeaderData[FHeaderDataLen], Len);
  FHeaderData[FHeaderDataLen + Len] := #0;
  
  FHeaderValues[AIndex].Offset := FHeaderDataLen;
  FHeaderValues[AIndex].Length := Len;
  FHeaderDataLen := FHeaderDataLen + Len + 1;
end;

procedure TDextHttpSysResponse.Close;
var
  I: Integer;
  ChunkCount: Integer;
  Ret: ULONG;
  BytesSent: ULONG;
  Context: TDextHttpSysContext;
  Flags: ULONG;
begin
  if FContext.FGeneration <> FSendOp.Generation then Exit;
  if FResponseComplete then Exit;
  FResponseComplete := True;
  // Upgraded to a WebSocket: the request belongs to the WebSocket connection
  if FDetached then Exit;

  // Retain context interface references to keep this response alive during async IOCP
  FContext.FResponseIntf := Self;
  FContext.FRequestIntf := FContext.FRequest;

  try
    if not FHeadersSent then
    begin
      FillChar(FNativeResponse, SizeOf(FNativeResponse), 0);
      FNativeResponse.StatusCode := FStatusCode;
      FNativeResponse.ReasonLength := FReasonLen;
      FNativeResponse.pReason := @FReasonBuffer[0];
      FNativeResponse.Version.MajorVersion := 1;
      FNativeResponse.Version.MinorVersion := 1;

      if FHeaderValues[11].Length = 0 then
        SetHeaderInt(11, BufferedLength);

      for I := 0 to 29 do
      begin
        if FHeaderValues[I].Length > 0 then
        begin
          FNativeResponse.Headers.KnownHeaders[I].pRawValue :=
            @FHeaderData[FHeaderValues[I].Offset];
          FNativeResponse.Headers.KnownHeaders[I].RawValueLength :=
            FHeaderValues[I].Length;
        end;
      end;

      if FUnknownHeadersCount > 0 then
      begin
        FNativeResponse.Headers.UnknownHeaderCount := FUnknownHeadersCount;
        FNativeResponse.Headers.pUnknownHeaders := @FUnknownHeaders[0];
      end;

      ChunkCount := BuildEntityChunks;
      if ChunkCount > 0 then
      begin
        FNativeResponse.EntityChunkCount := ChunkCount;
        FNativeResponse.pEntityChunks := @FChunks[0];
      end;

      FillChar(FSendOp.Overlapped, SizeOf(TOverlapped), 0);
      FSendOp.Generation := FContext.FGeneration;

      Ret := HttpSendHttpResponse(
        FReqQueue,
        FRequestId,
        0,
        @FNativeResponse,
        nil,
        BytesSent,
        nil,
        0,
        @FSendOp.Overlapped,
        nil
      );
      if (Ret <> ERROR_SUCCESS) and (Ret <> ERROR_IO_PENDING) then
      begin
        CancelRequest;
        raise EOSError.Create('HttpSendHttpResponse failed with error code: ' + IntToStr(Ret));
      end;

      FHeadersSent := True;
    end
    else
    begin
      // The headers went with Flush (or WriteFile): this is the last part.
      // Chunked: the remaining body as one chunk, then the last chunk.
      ChunkCount := BuildEntityChunks(3);
      if FChunked then
        ChunkCount := FrameEntityChunks(ChunkCount, True);
      // HTTP/1.0 without a length: the end of the response is the end of
      // the connection
      if FCloseAtEnd then
        Flags := HTTP_SEND_RESPONSE_FLAG_DISCONNECT
      else
        Flags := 0;
      FillChar(FSendOp.Overlapped, SizeOf(TOverlapped), 0);
      FSendOp.Generation := FContext.FGeneration;

      if ChunkCount > 0 then
      begin
        Ret := HttpSendResponseEntityBody(
          FReqQueue,
          FRequestId,
          Flags,
          ChunkCount,
          @FChunks[0],
          BytesSent,
          nil,
          nil,
          @FSendOp.Overlapped,
          nil
        );
      end
      else
      begin
        Ret := HttpSendResponseEntityBody(
          FReqQueue,
          FRequestId,
          Flags,
          0,
          nil,
          BytesSent,
          nil,
          nil,
          @FSendOp.Overlapped,
          nil
        );
      end;

      if (Ret <> ERROR_SUCCESS) and (Ret <> ERROR_IO_PENDING) then
      begin
        CancelRequest;
        raise EOSError.Create('HttpSendResponseEntityBody failed with error code: ' + IntToStr(Ret));
      end;
    end;
  except
    on E: Exception do
    begin
      FContext.FResponseIntf := nil;
      FContext.FRequestIntf := nil;
      ResetBody;
      raise;
    end;
  end;

  // The send completed at once and no packet was queued (see
  // FSkipIocpOnSuccess): finish here what the worker loop does for
  // hokSendHeaders/hokSendBody. The caller still holds a reference to this
  // response, so releasing the context references cannot free it here.
  if (FEngine <> nil) and FEngine.FSkipIocpOnSuccess and
     (Ret = ERROR_SUCCESS) then
  begin
    Context := FContext;
    ResetBody;
    Context.FResponseIntf := nil;
    Context.FRequestIntf := nil;
  end;
end;

const
  // At most 9,999 entity chunks per call. The documentation of
  // HttpSendResponseEntityBody states this limit; on HttpSendHttpResponse it
  // was measured: 9,999 chunks are sent, 10,000 fail with
  // ERROR_INVALID_PARAMETER (87). EntityChunkCount is also a USHORT, so the
  // count must never go above 65,535 anyway.
  MaxEntityChunks = 9999;

function TDextHttpSysResponse.BuildEntityChunks(AReserve: Integer): Integer;
var
  SegCount, PerChunk, Chunk, First, Last, I, MaxChunks: Integer;
  Seg: PDextBufferSegment;
  Size, Offset: NativeInt;
begin
  // AReserve: entity chunks the caller adds around the body (chunked framing)
  MaxChunks := MaxEntityChunks - AReserve;
  SegCount := FResponseWriter.SegmentCount;
  if SegCount = 0 then
    Exit(0);
  Seg := FResponseWriter.Segments;
  if SegCount <= MaxChunks then
  begin
    // The common case: one chunk per segment, no copy.
    SetLength(FChunks, SegCount);
    for I := 0 to SegCount - 1 do
    begin
      FillChar(FChunks[I], SizeOf(HTTP_DATA_CHUNK), 0);
      FChunks[I].DataChunkType := hctFromMemory;
      FChunks[I].pBuffer := Seg^.Data;
      FChunks[I].BufferLength := Seg^.Length;
      Inc(Seg);
    end;
    Exit(SegCount);
  end;

  // Too many segments for one call (a body of about 40 MB or more with 4 KB
  // segments): copy each run of PerChunk consecutive segments into one buffer.
  // The copy happens only here, so smaller responses are sent as before.
  PerChunk := (SegCount + MaxChunks - 1) div MaxChunks;
  Result := (SegCount + PerChunk - 1) div PerChunk;
  SetLength(FChunks, Result);
  SetLength(FCoalesced, Result);
  for Chunk := 0 to Result - 1 do
  begin
    First := Chunk * PerChunk;
    Last := First + PerChunk - 1;
    if Last > SegCount - 1 then
      Last := SegCount - 1;
    Size := 0;
    Seg := FResponseWriter.Segments;
    Inc(Seg, First);
    for I := First to Last do
    begin
      Inc(Size, Seg^.Length);
      Inc(Seg);
    end;
    SetLength(FCoalesced[Chunk], Size);
    Offset := 0;
    Seg := FResponseWriter.Segments;
    Inc(Seg, First);
    for I := First to Last do
    begin
      if Seg^.Length > 0 then
        Move(Seg^.Data^, FCoalesced[Chunk][Offset], Seg^.Length);
      Inc(Offset, Seg^.Length);
      Inc(Seg);
    end;
    FillChar(FChunks[Chunk], SizeOf(HTTP_DATA_CHUNK), 0);
    FChunks[Chunk].DataChunkType := hctFromMemory;
    if Size > 0 then
      FChunks[Chunk].pBuffer := @FCoalesced[Chunk][0];
    FChunks[Chunk].BufferLength := Size;
  end;
end;

const
  ChunkCrLf: array[0..1] of AnsiChar = (#13, #10);
  ChunkLast: array[0..4] of AnsiChar = ('0', #13, #10, #13, #10);

procedure SetMemoryChunk(var AChunk: HTTP_DATA_CHUNK; AData: Pointer;
  ALength: Integer);
begin
  FillChar(AChunk, SizeOf(HTTP_DATA_CHUNK), 0);
  AChunk.DataChunkType := hctFromMemory;
  AChunk.pBuffer := AData;
  AChunk.BufferLength := ALength;
end;

/// Writes the size line of a chunk (hex digits and CRLF) into ABuffer, which
/// has room for 20 characters; returns its length.
function FormatChunkSize(ASize: Int64; ABuffer: PAnsiChar): Integer;
const
  Digits: array[0..15] of AnsiChar = '0123456789ABCDEF';
var
  Temp: array[0..15] of AnsiChar;
  N, I: Integer;
begin
  N := 0;
  repeat
    Temp[N] := Digits[Integer(ASize and $F)];
    ASize := ASize shr 4;
    Inc(N);
  until ASize = 0;
  for I := 0 to N - 1 do
    ABuffer[I] := Temp[N - 1 - I];
  ABuffer[N] := #13;
  ABuffer[N + 1] := #10;
  Result := N + 2;
end;

/// Chunked framing around the ACount entity chunks of FChunks (one chunk
/// with their total size), plus the last chunk when ALast. Returns the new
/// count. BuildEntityChunks(3) leaves room for the three added here.
function TDextHttpSysResponse.FrameEntityChunks(ACount: Integer;
  ALast: Boolean): Integer;
var
  Total: Int64;
  I: Integer;
begin
  Result := 0;
  if ACount > 0 then
  begin
    Total := 0;
    for I := 0 to ACount - 1 do
      Inc(Total, FChunks[I].BufferLength);
    SetLength(FChunks, ACount + 3);
    Move(FChunks[0], FChunks[1], ACount * SizeOf(HTTP_DATA_CHUNK));
    SetMemoryChunk(FChunks[0], @FChunkHead[0],
      FormatChunkSize(Total, @FChunkHead[0]));
    SetMemoryChunk(FChunks[ACount + 1], @ChunkCrLf[0], Length(ChunkCrLf));
    Result := ACount + 2;
  end;
  if ALast then
  begin
    if Length(FChunks) < Result + 1 then
      SetLength(FChunks, Result + 1);
    SetMemoryChunk(FChunks[Result], @ChunkLast[0], Length(ChunkLast));
    Inc(Result);
  end;
end;

/// Called by Flush, before the headers go: when the handler gave neither a
/// Content-Length nor a Transfer-Encoding and the response has a body, the
/// client needs another way to find its end. http.sys adds none by itself
/// (with MORE_DATA and no length the headers go out bare).
procedure TDextHttpSysResponse.ChooseBodyFraming;
var
  Req: PHTTP_REQUEST;
begin
  FChunked := False;
  FCloseAtEnd := False;
  if (FHeaderValues[11].Length > 0) or (FHeaderValues[6].Length > 0) then
    Exit; // Content-Length or Transfer-Encoding from the handler
  if (FStatusCode < 200) or (FStatusCode = 204) or (FStatusCode = 304) then
    Exit; // no body
  Req := nil;
  if (FContext <> nil) and (FContext.FRequest <> nil) then
    Req := FContext.FRequest.FRequest;
  if Req = nil then
    Exit;
  if Req^.Verb = HttpVerbHEAD then
    Exit; // no body
  if Req^.Version.MajorVersion <> 1 then
    Exit; // HTTP/2: the stream has its own framing
  if Req^.Version.MinorVersion >= 1 then
  begin
    SetHeader('Transfer-Encoding', 'chunked');
    FChunked := True;
  end
  else
  begin
    // HTTP/1.0 has no chunked encoding
    SetHeader('Connection', 'close');
    FCloseAtEnd := True;
  end;
end;

/// A part of the body after the headers (Flush): MORE_DATA, because Close
/// sends the last part; in a chunk of its own when chunked.
procedure TDextHttpSysResponse.SendBodyPart(AData: Pointer; ALength: Integer);
var
  Chunks: array[0..2] of HTTP_DATA_CHUNK;
  Head: array[0..19] of AnsiChar;
  Count: Integer;
  BytesSent: ULONG;
  Ret: ULONG;
begin
  if FChunked then
  begin
    SetMemoryChunk(Chunks[0], @Head[0], FormatChunkSize(ALength, @Head[0]));
    SetMemoryChunk(Chunks[1], AData, ALength);
    SetMemoryChunk(Chunks[2], @ChunkCrLf[0], Length(ChunkCrLf));
    Count := 3;
  end
  else
  begin
    SetMemoryChunk(Chunks[0], AData, ALength);
    Count := 1;
  end;
  Ret := HttpSendResponseEntityBody(FReqQueue, FRequestId,
    HTTP_SEND_RESPONSE_FLAG_MORE_DATA, Count, @Chunks[0], BytesSent, nil, nil,
    nil, nil);
  if Ret <> ERROR_SUCCESS then
    raise EOSError.Create('HttpSendResponseEntityBody failed with error code: '
      + IntToStr(Ret));
end;

/// The length of the body written and not yet sent.
function TDextHttpSysResponse.BufferedLength: Int64;
var
  I: Integer;
  Seg: PDextBufferSegment;
begin
  Result := 0;
  Seg := FResponseWriter.Segments;
  for I := 0 to FResponseWriter.SegmentCount - 1 do
  begin
    Inc(Result, Seg^.Length);
    Inc(Seg);
  end;
end;

procedure TDextHttpSysResponse.ResetBody;
begin
  FResponseWriter.Reset;
  FCoalesced := nil;
end;

procedure TDextHttpSysResponse.CancelRequest;
begin
  // Without this the request stays open after a failed send: no response and
  // no reset reach the client, which waits until its own timeout.
  HttpCancelHttpRequest(FReqQueue, FRequestId, nil);
end;

procedure TDextHttpSysResponse.Flush;
var
  I: Integer;
  ChunkCount: Integer;
  Ret: ULONG;
  BytesSent: ULONG;
begin
  if FContext.FGeneration <> FSendOp.Generation then Exit;
  if FHeadersSent then Exit;
  if FDetached then Exit;

  // Chunked (HTTP/1.1) or the end of the connection (HTTP/1.0) when the
  // length is not known
  ChooseBodyFraming;

  try
    FillChar(FNativeResponse, SizeOf(FNativeResponse), 0);
    FNativeResponse.StatusCode := FStatusCode;
    FNativeResponse.ReasonLength := FReasonLen;
    FNativeResponse.pReason := @FReasonBuffer[0];
    FNativeResponse.Version.MajorVersion := 1;
    FNativeResponse.Version.MinorVersion := 1;

    for I := 0 to 29 do
    begin
      if FHeaderValues[I].Length > 0 then
      begin
        FNativeResponse.Headers.KnownHeaders[I].pRawValue :=
          @FHeaderData[FHeaderValues[I].Offset];
        FNativeResponse.Headers.KnownHeaders[I].RawValueLength :=
          FHeaderValues[I].Length;
      end;
    end;

    if FUnknownHeadersCount > 0 then
    begin
      FNativeResponse.Headers.UnknownHeaderCount := FUnknownHeadersCount;
      FNativeResponse.Headers.pUnknownHeaders := @FUnknownHeaders[0];
    end;

    ChunkCount := BuildEntityChunks(3);
    if FChunked then
      ChunkCount := FrameEntityChunks(ChunkCount, False);
    if ChunkCount > 0 then
    begin
      FNativeResponse.EntityChunkCount := ChunkCount;
      FNativeResponse.pEntityChunks := @FChunks[0];
    end;

    // Synchronous, like the Write calls after it: the body written so far
    // is released here, so Close does not send it again, and no overlapped
    // send of this response is pending when the next one starts.
    Ret := HttpSendHttpResponse(
      FReqQueue,
      FRequestId,
      HTTP_SEND_RESPONSE_FLAG_MORE_DATA,
      @FNativeResponse,
      nil,
      BytesSent,
      nil,
      0,
      nil,
      nil
    );
    if Ret <> ERROR_SUCCESS then
    begin
      CancelRequest;
      raise EOSError.Create('HttpSendHttpResponse failed with error code: ' + IntToStr(Ret));
    end;

    FHeadersSent := True;
  finally
    ResetBody;
  end;
end;
procedure TDextHttpSysResponse.SendHeaders;
begin
  SendHeadersInternal(False);
end;

procedure TDextHttpSysResponse.SendHeadersInternal(AMoreData: Boolean);
var
  Response: HTTP_RESPONSE;
  BytesSent: ULONG;
  Ret: ULONG;
  Flags: ULONG;
  I: Integer;
begin
  if FHeadersSent then Exit;

  FillChar(Response, SizeOf(Response), 0);
  Response.StatusCode := FStatusCode;
  Response.ReasonLength := FReasonLen;
  Response.pReason := @FReasonBuffer[0];
  Response.Version.MajorVersion := 1;
  Response.Version.MinorVersion := 1;

  for I := 0 to 29 do
  begin
    if FHeaderValues[I].Length > 0 then
    begin
      Response.Headers.KnownHeaders[I].pRawValue := @FHeaderData[FHeaderValues[I].Offset];
      Response.Headers.KnownHeaders[I].RawValueLength := FHeaderValues[I].Length;
    end;
  end;

  if FUnknownHeadersCount > 0 then
  begin
    Response.Headers.UnknownHeaderCount := FUnknownHeadersCount;
    Response.Headers.pUnknownHeaders := @FUnknownHeaders[0];
  end;

  if AMoreData then
    Flags := HTTP_SEND_RESPONSE_FLAG_MORE_DATA
  else
    Flags := 0;

  Ret := HttpSendHttpResponse(
    FReqQueue,
    FRequestId,
    Flags,
    @Response,
    nil,
    BytesSent,
    nil,
    0,
    nil,
    nil
  );

  if Ret <> ERROR_SUCCESS then
    raise EOSError.Create('HttpSendHttpResponse failed with error code: ' + IntToStr(Ret));

  FHeadersSent := True;
end;

procedure TDextHttpSysResponse.SetHeader(const AName, AValue: string);
var
  Index: Integer;
  Written: Integer;
  WName: Integer;
begin
  if FHeadersSent then
    raise EInvalidOp.Create('Headers already sent');
  if HeaderHasCtl(AName, AValue) then
    Exit;

  if (not SameText(AName, 'Set-Cookie')) and
     KnownResponseHeadersMapGlobal.TryGetValue(AName, Index) then
  begin
    if FHeaderDataLen + Length(AValue) * 3 + 1 >= SizeOf(FHeaderData) then
      Exit;

    Written := WideCharToMultiByte(
      CP_UTF8, 0, PChar(AValue), Length(AValue),
      @FHeaderData[FHeaderDataLen],
      SizeOf(FHeaderData) - FHeaderDataLen - 1, nil, nil
    );
    if Written > 0 then
    begin
      FHeaderData[FHeaderDataLen + Written] := #0;
      FHeaderValues[Index].Offset := FHeaderDataLen;
      FHeaderValues[Index].Length := Written;
      FHeaderDataLen := FHeaderDataLen + Written + 1;
    end;
    Exit;
  end;

  if FUnknownHeadersCount >= Length(FUnknownHeaders) then
    Exit;

  if FHeaderDataLen + (Length(AName) + Length(AValue)) * 3 + 2 >=
     SizeOf(FHeaderData) then
    Exit;

  WName := WideCharToMultiByte(
    CP_UTF8, 0, PChar(AName), Length(AName),
    @FHeaderData[FHeaderDataLen],
    SizeOf(FHeaderData) - FHeaderDataLen - 1, nil, nil
  );
  if WName <= 0 then
    Exit;

  FHeaderData[FHeaderDataLen + WName] := #0;
  FUnknownHeaders[FUnknownHeadersCount].pName := @FHeaderData[FHeaderDataLen];
  FUnknownHeaders[FUnknownHeadersCount].NameLength := WName;
  FHeaderDataLen := FHeaderDataLen + WName + 1;

  Written := WideCharToMultiByte(
    CP_UTF8, 0, PChar(AValue), Length(AValue),
    @FHeaderData[FHeaderDataLen],
    SizeOf(FHeaderData) - FHeaderDataLen - 1, nil, nil
  );
  if Written > 0 then
  begin
    FHeaderData[FHeaderDataLen + Written] := #0;
    FUnknownHeaders[FUnknownHeadersCount].pRawValue :=
      @FHeaderData[FHeaderDataLen];
    FUnknownHeaders[FUnknownHeadersCount].RawValueLength := Written;
    FHeaderDataLen := FHeaderDataLen + Written + 1;
  end
  else
  begin
    FHeaderData[FHeaderDataLen] := #0;
    FUnknownHeaders[FUnknownHeadersCount].pRawValue :=
      @FHeaderData[FHeaderDataLen];
    FUnknownHeaders[FUnknownHeadersCount].RawValueLength := 0;
    FHeaderDataLen := FHeaderDataLen + 1;
  end;

  Inc(FUnknownHeadersCount);
  if FUnknownHeadersCount > FLastUnknownHeadersCount then
    FLastUnknownHeadersCount := FUnknownHeadersCount;
end;

procedure TDextHttpSysResponse.ResetUnknownHeaders;
var
  i: Integer;
begin
  for i := 0 to FLastUnknownHeadersCount - 1 do
    FillChar(FUnknownHeaders[i], SizeOf(HTTP_UNKNOWN_HEADER), 0);
  FUnknownHeadersCount := 0;
  FLastUnknownHeadersCount := 0;
end;

procedure TDextHttpSysResponse.SetStatus(ACode: Integer; const AReason: string);
var
  ReasonStr: string;
begin
  if FHeadersSent then
    raise EInvalidOp.Create('Headers already sent');
  FStatusCode := ACode;
  if AReason <> '' then
    ReasonStr := StripHeaderCtl(AReason)
  else
    ReasonStr := 'OK';
  if ReasonStr = '' then
    ReasonStr := 'OK';

  FReasonLen := WideCharToMultiByte(CP_UTF8, 0, PChar(ReasonStr), Length(ReasonStr), @FReasonBuffer[0], SizeOf(FReasonBuffer) - 1, nil, nil);
  FReasonBuffer[FReasonLen] := #0;
end;

procedure TDextHttpSysResponse.Write(const ABuffer: TBytes; AOffset, ACount: Integer);
begin
  if ACount <= 0 then Exit;

  if FHeadersSent then
    SendBodyPart(@ABuffer[AOffset], ACount)
  else
  begin
    FResponseWriter.Write(TByteSpan.Create(@ABuffer[AOffset], ACount));
  end;
end;

procedure TDextHttpSysResponse.WriteFile(const APath: string; AOffset, ACount: Int64);
var
  FileHandle: THandle;
  Chunks: array[0..2] of HTTP_DATA_CHUNK;
  Head: array[0..19] of AnsiChar;
  Count: Integer;
  Ret: ULONG;
  BytesSent: ULONG;
  Remaining: Int64;
  FileSizeVal: Int64;
begin
  FileHandle := CreateFileW(
    PWideChar(APath),
    GENERIC_READ,
    FILE_SHARE_READ or FILE_SHARE_WRITE or FILE_SHARE_DELETE,
    nil,
    OPEN_EXISTING,
    FILE_ATTRIBUTE_NORMAL,
    0
  );
  if FileHandle = INVALID_HANDLE_VALUE then
    raise EOSError.Create('Failed to open file: ' + APath);

  try
    Remaining := ACount;
    if Remaining <= 0 then
    begin
      if GetFileSizeEx(FileHandle, FileSizeVal) then
        Remaining := FileSizeVal - AOffset
      else
        Remaining := 0;
    end;

    if not FHeadersSent then
    begin
      // The body written so far goes before the file: Flush sends it with
      // the headers. Without a length from the handler, the length is that
      // body plus the file.
      if (FHeaderValues[11].Length = 0) and (FHeaderValues[6].Length = 0) then
        SetHeaderInt(11, BufferedLength + Remaining);
      Flush;
      if not FHeadersSent then
        Exit; // upgraded to a WebSocket, or a response no longer current
    end;

    // Chunked (after a Flush without a length): the file goes in a chunk of
    // its own, like the Write calls. An empty chunk would end the body.
    if Remaining <= 0 then
      Exit;
    Count := 0;
    if FChunked then
    begin
      SetMemoryChunk(Chunks[0], @Head[0], FormatChunkSize(Remaining, @Head[0]));
      Count := 1;
    end;
    FillChar(Chunks[Count], SizeOf(HTTP_DATA_CHUNK), 0);
    Chunks[Count].DataChunkType := hctFromFileHandle;
    Chunks[Count].ByteRange.StartingOffset.QuadPart := AOffset;
    Chunks[Count].ByteRange.Length.QuadPart := Remaining;
    Chunks[Count].FileHandle := FileHandle;
    Inc(Count);
    if FChunked then
    begin
      SetMemoryChunk(Chunks[Count], @ChunkCrLf[0], Length(ChunkCrLf));
      Inc(Count);
    end;

    Ret := HttpSendResponseEntityBody(
      FReqQueue,
      FRequestId,
      HTTP_SEND_RESPONSE_FLAG_MORE_DATA,
      Count,
      @Chunks[0],
      BytesSent,
      nil,
      nil,
      nil,
      nil
    );
    if Ret <> ERROR_SUCCESS then
      raise EOSError.Create('HttpSendResponseEntityBody (File) failed with error: ' + IntToStr(Ret));
  finally
    CloseHandle(FileHandle);
  end;
end;



{ TDextHttpSysWebSocketConnection }

constructor TDextHttpSysWebSocketConnection.Create(AEngine: TDextHttpSysEngine;
  AConnectionId: UInt64; AReqQueue: THandle; ARequestId: HTTP_REQUEST_ID;
  const ASecWebSocketKey, ASecWebSocketExtensions: string);
var
  Response: HTTP_RESPONSE;
  AcceptKey: string;
  AcceptKeyAnsi: AnsiString;
  UpgradeAnsi: AnsiString;
  ConnectionAnsi: AnsiString;
  SecWebSocketAcceptNameAnsi: AnsiString;
  SecWebSocketExtensionsNameAnsi: AnsiString;
  SecWebSocketExtensionsValueAnsi: AnsiString;
  UnknownHeaders: array[0..1] of HTTP_UNKNOWN_HEADER;
  UnknownHeaderCount: Integer;
  BytesSent: ULONG;
  Ret: ULONG;
  ReasonStrAnsi: AnsiString;
  NegotiatedExtensions: string;
begin
  inherited Create;
  FEngine := AEngine;
  FConnectionId := AConnectionId;
  FReqQueue := AReqQueue;
  FRequestId := ARequestId;
  FClosed := False;
  FClosing := False;
  FClosedNotified := False;
  FAsyncMode := False;
  FReceiveActive := False;
  FSendActive := False;
  FLock := TCriticalSection.Create;
  FCompressionEnabled := TWebSocketHandshake.TryNegotiatePermessageDeflate(
    ASecWebSocketExtensions, NegotiatedExtensions);
  FSendQueue := TCollections.CreateQueue<TBytes>;
  SetLength(FReceiveBuffer, 8 * 1024);
  FillChar(FReceiveOp, SizeOf(FReceiveOp), 0);
  FReceiveOp.Kind := hokWebSocketReceive;
  FReceiveOp.Context := Self;
  FillChar(FSendOp, SizeOf(FSendOp), 0);
  FSendOp.Kind := hokWebSocketSend;
  FSendOp.Context := Self;

  if ASecWebSocketKey <> '' then
  begin
    AcceptKey := TWebSocketHandshake.ComputeAcceptKey(ASecWebSocketKey);
    AcceptKeyAnsi := AnsiString(AcceptKey);
    UpgradeAnsi := 'websocket';
    ConnectionAnsi := 'Upgrade';
    SecWebSocketAcceptNameAnsi := 'Sec-WebSocket-Accept';
    SecWebSocketExtensionsNameAnsi := 'Sec-WebSocket-Extensions';
    SecWebSocketExtensionsValueAnsi := AnsiString(NegotiatedExtensions);
    ReasonStrAnsi := 'Switching Protocols';

    FillChar(Response, SizeOf(Response), 0);
    Response.StatusCode := 101;
    Response.ReasonLength := Length(ReasonStrAnsi);
    Response.pReason := PAnsiChar(ReasonStrAnsi);
    Response.Version.MajorVersion := 1;
    Response.Version.MinorVersion := 1;

    // Set known header 'Upgrade' (index 7)
    Response.Headers.KnownHeaders[7].pRawValue := PAnsiChar(UpgradeAnsi);
    Response.Headers.KnownHeaders[7].RawValueLength := Length(UpgradeAnsi);

    // Set known header 'Connection' (index 1)
    Response.Headers.KnownHeaders[1].pRawValue := PAnsiChar(ConnectionAnsi);
    Response.Headers.KnownHeaders[1].RawValueLength := Length(ConnectionAnsi);

    // Set unknown header 'Sec-WebSocket-Accept'
    FillChar(UnknownHeaders, SizeOf(UnknownHeaders), 0);
    UnknownHeaders[0].NameLength := Length(SecWebSocketAcceptNameAnsi);
    UnknownHeaders[0].RawValueLength := Length(AcceptKeyAnsi);
    UnknownHeaders[0].pName := PAnsiChar(SecWebSocketAcceptNameAnsi);
    UnknownHeaders[0].pRawValue := PAnsiChar(AcceptKeyAnsi);
    UnknownHeaderCount := 1;
    if FCompressionEnabled then
    begin
      UnknownHeaders[1].NameLength := Length(SecWebSocketExtensionsNameAnsi);
      UnknownHeaders[1].RawValueLength := Length(SecWebSocketExtensionsValueAnsi);
      UnknownHeaders[1].pName := PAnsiChar(SecWebSocketExtensionsNameAnsi);
      UnknownHeaders[1].pRawValue := PAnsiChar(SecWebSocketExtensionsValueAnsi);
      Inc(UnknownHeaderCount);
    end;

    Response.Headers.UnknownHeaderCount := UnknownHeaderCount;
    Response.Headers.pUnknownHeaders := @UnknownHeaders[0];

    Ret := HttpSendHttpResponse(
      FReqQueue,
      FRequestId,
      // OPAQUE alone fails with ERROR_INVALID_PARAMETER (87): the response
      // goes on as opaque data, so MORE_DATA is needed too
      HTTP_SEND_RESPONSE_FLAG_OPAQUE or HTTP_SEND_RESPONSE_FLAG_MORE_DATA,
      @Response,
      nil,
      BytesSent,
      nil,
      0,
      nil,
      nil
    );
    if Ret <> ERROR_SUCCESS then
      raise EOSError.Create('HttpSendHttpResponse (Opaque Upgrade) failed with error: ' + IntToStr(Ret));
  end;
end;

destructor TDextHttpSysWebSocketConnection.Destroy;
begin
  if not FClosed then
    Close(1000);
  FSendQueue := nil;
  FLock.Free;
  inherited;
end;

function TDextHttpSysWebSocketConnection.GetConnectionId: UInt64;
begin
  Result := FConnectionId;
end;

procedure TDextHttpSysWebSocketConnection.SendText(const AText: string);
var
  Payload: TBytes;
  FrameBytes: TBytes;
  Frame: TWebSocketFrame;
begin
  if FClosed then Exit;
  Payload := TEncoding.UTF8.GetBytes(AText);
  Frame := Default(TWebSocketFrame);
  Frame.FIN := True;
  Frame.Opcode := wsText;
  Frame.RSV1 := FCompressionEnabled;
  if Frame.RSV1 then
    Frame.Payload := CompressMessage(Payload)
  else
    Frame.Payload := Payload;
  Frame.PayloadLength := Length(Frame.Payload);
  FrameBytes := TWebSocketFrameCodec.Encode(Frame);
  SendFrame(FrameBytes);
end;

procedure TDextHttpSysWebSocketConnection.SendBinary(const AData: TBytes);
var
  Payload: TBytes;
  FrameBytes: TBytes;
  Frame: TWebSocketFrame;
begin
  Frame := Default(TWebSocketFrame);
  Frame.FIN := True;
  Frame.Opcode := wsBinary;
  Frame.RSV1 := FCompressionEnabled;
  if Frame.RSV1 then
    Payload := CompressMessage(AData)
  else
    Payload := AData;
  Frame.Payload := Payload;
  Frame.PayloadLength := Length(Frame.Payload);
  FrameBytes := TWebSocketFrameCodec.Encode(Frame);
  SendFrame(FrameBytes);
end;

function TDextHttpSysWebSocketConnection.IsCompressionEnabled: Boolean;
begin
  Result := FCompressionEnabled;
end;

function TDextHttpSysWebSocketConnection.CompressMessage(
  const AData: TBytes): TBytes;
begin
  if not FCompressionEnabled then Exit(AData);
  var Context := TWebSocketDeflatePool.Acquire;
  try
    Result := Context.Compress(AData);
  finally
    TWebSocketDeflatePool.Release(Context);
  end;
end;

function TDextHttpSysWebSocketConnection.DecompressMessage(
  const AData: TBytes): TBytes;
begin
  if not FCompressionEnabled then Exit(AData);
  var Context := TWebSocketDeflatePool.Acquire;
  try
    Result := Context.Decompress(AData);
  finally
    TWebSocketDeflatePool.Release(Context);
  end;
end;

procedure TDextHttpSysWebSocketConnection.SendFrame(const AFrame: TBytes);
const
  MAX_QUEUED_BYTES = 16 * 1024 * 1024;
var
  StartSend: Boolean;
  QueueOverflow: Boolean;
begin
  if Length(AFrame) = 0 then Exit;
  if not FAsyncMode then
  begin
    SendFrameSync(AFrame);
    Exit;
  end;

  StartSend := False;
  QueueOverflow := False;
  FLock.Enter;
  try
    if FClosed then Exit;
    if FQueuedBytes + Length(AFrame) > MAX_QUEUED_BYTES then
    begin
      FClosed := True;
      Inc(FRejectedSendCount);
      QueueOverflow := True;
    end;
    if not QueueOverflow then
    begin
      FSendQueue.Enqueue(AFrame);
      Inc(FQueuedBytes, Length(AFrame));
      if FQueuedBytes > FPeakQueuedBytes then
        FPeakQueuedBytes := FQueuedBytes;
      if not FSendActive then
      begin
        FSendActive := True;
        StartSend := True;
      end;
    end;
  finally
    FLock.Leave;
  end;
  if QueueOverflow then
    NotifyClosed
  else if StartSend then
    PostNextSend;
end;

function TDextHttpSysWebSocketConnection.GetPendingSendBytes: NativeInt;
begin
  FLock.Enter;
  try
    Result := FQueuedBytes;
  finally
    FLock.Leave;
  end;
end;

function TDextHttpSysWebSocketConnection.GetPeakPendingSendBytes: NativeInt;
begin
  FLock.Enter;
  try
    Result := FPeakQueuedBytes;
  finally
    FLock.Leave;
  end;
end;

function TDextHttpSysWebSocketConnection.GetRejectedSendCount: Int64;
begin
  FLock.Enter;
  try
    Result := FRejectedSendCount;
  finally
    FLock.Leave;
  end;
end;

procedure TDextHttpSysWebSocketConnection.SendFrameSync(
  const AFrame: TBytes);
var
  Chunk: HTTP_DATA_CHUNK_INMEMORY;
  BytesSent: ULONG;
  Ret: ULONG;
begin
  if FClosed then Exit;
  if Length(AFrame) = 0 then Exit;

  FillChar(Chunk, SizeOf(Chunk), 0);
  Chunk.DataChunkType := hctFromMemory;
  Chunk.pBuffer := @AFrame[0];
  Chunk.BufferLength := Length(AFrame);

  Ret := HttpSendResponseEntityBody(
    FReqQueue,
    FRequestId,
    HTTP_SEND_RESPONSE_FLAG_MORE_DATA,
    1,
    @Chunk,
    BytesSent,
    nil,
    nil,
    nil,
    nil
  );
  if Ret <> ERROR_SUCCESS then
    raise EOSError.Create('HttpSendResponseEntityBody failed with error: ' + IntToStr(Ret));
end;

procedure TDextHttpSysWebSocketConnection.SetOnData(
  const AHandler: TWebSocketDataEvent);
begin
  FLock.Enter;
  try
    FOnData := AHandler;
  finally
    FLock.Leave;
  end;
end;

procedure TDextHttpSysWebSocketConnection.SetOnClosed(
  const AHandler: TWebSocketClosedEvent);
begin
  FLock.Enter;
  try
    FOnClosed := AHandler;
  finally
    FLock.Leave;
  end;
end;

procedure TDextHttpSysWebSocketConnection.StartReceive;
var
  ShouldPost: Boolean;
begin
  ShouldPost := False;
  FLock.Enter;
  try
    FAsyncMode := True;
    if not FClosed and not FReceiveActive then
    begin
      FReceiveActive := True;
      ShouldPost := True;
    end;
  finally
    FLock.Leave;
  end;
  if ShouldPost then
    PostReceive;
end;

procedure TDextHttpSysWebSocketConnection.PostReceive;
var
  BytesReceived: ULONG;
  Ret: ULONG;
begin
  FillChar(FReceiveOp.Overlapped, SizeOf(TOverlapped), 0);
  FReceiveOp.Kind := hokWebSocketReceive;
  FReceiveOp.Context := Self;
  BytesReceived := 0;
  _AddRef;
  Ret := HttpReceiveRequestEntityBody(
    FReqQueue,
    FRequestId,
    0,
    @FReceiveBuffer[0],
    Length(FReceiveBuffer),
    BytesReceived,
    @FReceiveOp.Overlapped
  );
  Ret := RequeueIfCompletedInline(FEngine, Ret, BytesReceived,
    @FReceiveOp.Overlapped);
  if (Ret <> ERROR_SUCCESS) and (Ret <> ERROR_IO_PENDING) then
  begin
    FLock.Enter;
    try
      FReceiveActive := False;
    finally
      FLock.Leave;
    end;
    _Release;
    NotifyClosed;
  end;
end;

procedure TDextHttpSysWebSocketConnection.CompleteReceive(
  ATransferred, AError: DWORD);
var
  Handler: TWebSocketDataEvent;
  ContinueReceive: Boolean;
begin
  Handler := nil;
  ContinueReceive := False;
  FLock.Enter;
  try
    FReceiveActive := False;
    if not FClosed and (AError = ERROR_SUCCESS) and
       (ATransferred > 0) then
      Handler := FOnData;
  finally
    FLock.Leave;
  end;

  if (AError <> ERROR_SUCCESS) or (ATransferred = 0) then
  begin
    NotifyClosed;
    Exit;
  end;

  if Assigned(Handler) then
    Handler(FReceiveBuffer, ATransferred);

  FLock.Enter;
  try
    if not FClosed and not FClosing and not FReceiveActive then
    begin
      FReceiveActive := True;
      ContinueReceive := True;
    end;
  finally
    FLock.Leave;
  end;
  if ContinueReceive then
    PostReceive;
end;

procedure TDextHttpSysWebSocketConnection.PostNextSend;
var
  BytesSent: ULONG;
  Ret: ULONG;
  Flags: ULONG;
begin
  FLock.Enter;
  try
    if FSendQueue.Count = 0 then
    begin
      FSendActive := False;
      Exit;
    end;
    FCurrentSend := FSendQueue.Dequeue;
    Dec(FQueuedBytes, Length(FCurrentSend));
    FCurrentDisconnect := FClosing and (FSendQueue.Count = 0);
  finally
    FLock.Leave;
  end;

  FillChar(FSendChunk, SizeOf(FSendChunk), 0);
  FSendChunk.DataChunkType := hctFromMemory;
  FSendChunk.pBuffer := @FCurrentSend[0];
  FSendChunk.BufferLength := Length(FCurrentSend);
  FillChar(FSendOp.Overlapped, SizeOf(TOverlapped), 0);
  FSendOp.Kind := hokWebSocketSend;
  FSendOp.Context := Self;
  if FCurrentDisconnect then
    Flags := HTTP_SEND_RESPONSE_FLAG_DISCONNECT
  else
    Flags := HTTP_SEND_RESPONSE_FLAG_MORE_DATA;
  BytesSent := 0;
  _AddRef;
  Ret := HttpSendResponseEntityBody(
    FReqQueue,
    FRequestId,
    Flags,
    1,
    @FSendChunk,
    BytesSent,
    nil,
    nil,
    @FSendOp.Overlapped,
    nil
  );
  Ret := RequeueIfCompletedInline(FEngine, Ret, BytesSent,
    @FSendOp.Overlapped);
  if (Ret <> ERROR_SUCCESS) and (Ret <> ERROR_IO_PENDING) then
  begin
    _Release;
    NotifyClosed;
  end;
end;

procedure TDextHttpSysWebSocketConnection.CompleteSend(
  ATransferred, AError: DWORD);
var
  WasDisconnect: Boolean;
  WasClosed: Boolean;
begin
  WasDisconnect := FCurrentDisconnect;
  FCurrentSend := nil;
  FLock.Enter;
  try
    WasClosed := FClosed;
  finally
    FLock.Leave;
  end;
  if (AError <> ERROR_SUCCESS) or WasDisconnect or WasClosed then
  begin
    NotifyClosed;
    Exit;
  end;
  PostNextSend;
end;

procedure TDextHttpSysWebSocketConnection.NotifyClosed;
var
  Handler: TWebSocketClosedEvent;
begin
  Handler := nil;
  FLock.Enter;
  try
    FClosed := True;
    FReceiveActive := False;
    FSendActive := False;
    FSendQueue.Clear;
    FQueuedBytes := 0;
    if not FClosedNotified then
    begin
      FClosedNotified := True;
      Handler := FOnClosed;
      FOnData := nil;
      FOnClosed := nil;
    end;
  finally
    FLock.Leave;
  end;
  if Assigned(Handler) then
    Handler;
end;

procedure TDextHttpSysWebSocketConnection.Close(AStatusCode: Word; const AReason: string);
var
  FrameBytes: TBytes;
  Chunk: HTTP_DATA_CHUNK_INMEMORY;
  BytesSent: ULONG;
begin
  if FClosed then Exit;
  if FAsyncMode then
  begin
    FrameBytes := TWebSocketFrameCodec.EncodeClose(AStatusCode, AReason);
    FLock.Enter;
    try
      if FClosed or FClosing then Exit;
      FClosing := True;
    finally
      FLock.Leave;
    end;
    SendFrame(FrameBytes);
    Exit;
  end;
  FClosed := True;

  FrameBytes := TWebSocketFrameCodec.EncodeClose(AStatusCode, AReason);
  if Length(FrameBytes) > 0 then
  begin
    FillChar(Chunk, SizeOf(Chunk), 0);
    Chunk.DataChunkType := hctFromMemory;
    Chunk.pBuffer := @FrameBytes[0];
    Chunk.BufferLength := Length(FrameBytes);

    HttpSendResponseEntityBody(
      FReqQueue,
      FRequestId,
      HTTP_SEND_RESPONSE_FLAG_DISCONNECT,
      1,
      @Chunk,
      BytesSent,
      nil,
      nil,
      nil,
      nil
    );
  end;
end;

function TDextHttpSysWebSocketConnection.Receive(var ABuffer: TBytes; AOffset, ACount: Integer): Integer;
var
  BytesReceived: ULONG;
  Ret: ULONG;
begin
  if FClosed then Exit(0);
  
  BytesReceived := 0;
  Ret := HttpReceiveRequestEntityBody(
    FReqQueue,
    FRequestId,
    0,
    @ABuffer[AOffset],
    ACount,
    BytesReceived,
    nil
  );
  if Ret = ERROR_SUCCESS then
    Result := BytesReceived
  else if Ret = ERROR_HANDLE_EOF then
    Result := 0
  else
    Result := -1;
end;

{ TDextHttpSysConnection }

constructor TDextHttpSysConnection.Create(AEngine: TDextHttpSysEngine;
  const ARequest: HTTP_REQUEST; AReqQueue: THandle);
begin
  inherited Create;
  Init(AEngine, ARequest, AReqQueue);
end;

function TlsProtocolName(AProtocol: ULONG): string;
begin
  if (AProtocol and $00003000) <> 0 then
    Result := 'TLSv1.3'
  else if (AProtocol and $00000C00) <> 0 then
    Result := 'TLSv1.2'
  else if (AProtocol and $00000300) <> 0 then
    Result := 'TLSv1.1'
  else if (AProtocol and $000000C0) <> 0 then
    Result := 'TLSv1.0'
  else if (AProtocol and $00000030) <> 0 then
    Result := 'SSLv3'
  else
    Result := '';
end;

function TlsCipherName(ACipher: ULONG; AStrength: ULONG): string;
begin
  case ACipher of
    $6610: Result := 'AES_256';
    $660E: Result := 'AES_128';
    $6603: Result := '3DES';
    $6601: Result := 'DES';
    $6801: Result := 'RC4';
    $6602: Result := 'RC2';
  else
    if ACipher = 0 then
      Result := ''
    else
      Result := 'ALG_' + IntToHex(ACipher, 4);
  end;
  if (Result <> '') and (AStrength > 0) then
    Result := Result + '_' + IntToStr(AStrength);
end;

/// <summary>
///   Fills TLS version, cipher, and group from the Http.sys request when
///   Windows reports them. A field stays empty when the query is unavailable.
/// </summary>
procedure ReadHttpSysTls(const ARequest: HTTP_REQUEST; AReqQueue: THandle;
  out AVersion, ACipher, AGroup: string);
var
  I: Integer;
  Info: PHTTP_REQUEST_INFO;
  Ssl: PHTTP_SSL_PROTOCOL_INFO;
  CipherInfo: HTTP_TLS_CIPHER_INFO;
  Status: ULONG;
  Suite: string;
begin
  AVersion := '';
  ACipher := '';
  AGroup := '';

  if (ARequest.RequestInfoCount > 0) and (ARequest.pRequestInfo <> nil) then
  begin
    Info := PHTTP_REQUEST_INFO(ARequest.pRequestInfo);
    for I := 0 to ARequest.RequestInfoCount - 1 do
    begin
      if (Info^.InfoType = HttpRequestInfoTypeSslProtocol) and (Info^.pInfo <> nil) then
      begin
        Ssl := PHTTP_SSL_PROTOCOL_INFO(Info^.pInfo);
        AVersion := TlsProtocolName(Ssl^.Protocol);
        ACipher := TlsCipherName(Ssl^.CipherType, Ssl^.CipherStrength);
        Break;
      end;
      Inc(Info);
    end;
  end;

  FillChar(CipherInfo, SizeOf(CipherInfo), 0);
  try
    Status := HttpQueryRequestProperty(AReqQueue, ARequest.RequestId,
      HttpRequestPropertyTlsCipherInfo, nil, 0, @CipherInfo, SizeOf(CipherInfo),
      nil, nil);
  except
    Exit;
  end;
  if Status <> ERROR_SUCCESS then
    Exit;

  if AVersion = '' then
    AVersion := TlsProtocolName(CipherInfo.dwProtocol);
  Suite := string(CipherInfo.szCipherSuite);
  if Suite <> '' then
    ACipher := Suite
  else if (ACipher = '') and (CipherInfo.szCipher[0] <> #0) then
    ACipher := string(CipherInfo.szCipher);
  if CipherInfo.szExchange[0] <> #0 then
    AGroup := string(CipherInfo.szExchange);
end;

/// <summary>
///   Reads the textual address and the port of a SOCKADDR filled by http.sys
///   (HTTP_REQUEST.Address). Returns False, with an empty address and a zero
///   port, when the pointer is nil or the family is neither AF_INET nor AF_INET6.
/// </summary>
function TryReadSockAddr(AAddr: PSockAddr; out AAddress: string;
  out APort: Word): Boolean;
var
  Buffer: array[0..64] of WideChar; // INET6_ADDRSTRLEN = 65
  RawAddr: Pointer;
begin
  Result := False;
  AAddress := '';
  APort := 0;
  if AAddr = nil then
    Exit;

  case AAddr^.sa_family of
    AF_INET:
      begin
        APort := ntohs(PSockAddrIn(AAddr)^.sin_port);
        RawAddr := @PSockAddrIn(AAddr)^.sin_addr;
      end;
    AF_INET6:
      begin
        APort := ntohs(PSOCKADDR_IN6(AAddr)^.sin6_port);
        RawAddr := @PSOCKADDR_IN6(AAddr)^.sin6_addr;
      end;
  else
    Exit;
  end;

  if InetNtopW(AAddr^.sa_family, RawAddr, @Buffer[0], Length(Buffer)) <> nil then
    AAddress := Buffer;
  Result := True;
end;

procedure TDextHttpSysConnection.Init(AEngine: TDextHttpSysEngine;
  const ARequest: HTTP_REQUEST; AReqQueue: THandle);
var
  I: Integer;
  UnknownName: string;
  LocalAddress: string;
begin
  FEngine := AEngine;
  FConnectionId := ARequest.ConnectionId;
  FSecure := ARequest.pSslInfo <> nil;
  FTlsVersion := '';
  FTlsCipher := '';
  FTlsGroup := '';
  if FSecure then
    ReadHttpSysTls(ARequest, AReqQueue, FTlsVersion, FTlsCipher, FTlsGroup);
  TryReadSockAddr(ARequest.Address.pRemoteAddress, FRemoteAddress, FRemotePort);
  TryReadSockAddr(ARequest.Address.pLocalAddress, LocalAddress, FLocalPort);
  FReqQueue := AReqQueue;
  FRequestId := ARequest.RequestId;

  FSecWebSocketKey := '';
  FSecWebSocketExtensions := '';
  if (ARequest.Headers.UnknownHeaderCount > 0) and (ARequest.Headers.pUnknownHeaders <> nil) then
  begin
    for I := 0 to ARequest.Headers.UnknownHeaderCount - 1 do
    begin
      SetString(UnknownName, PAnsiChar(PHTTP_UNKNOWN_HEADER_ARRAY(ARequest.Headers.pUnknownHeaders)^[I].pName), PHTTP_UNKNOWN_HEADER_ARRAY(ARequest.Headers.pUnknownHeaders)^[I].NameLength);
      if SameText(UnknownName, 'Sec-WebSocket-Key') then
      begin
        SetString(FSecWebSocketKey, PAnsiChar(PHTTP_UNKNOWN_HEADER_ARRAY(ARequest.Headers.pUnknownHeaders)^[I].pRawValue), PHTTP_UNKNOWN_HEADER_ARRAY(ARequest.Headers.pUnknownHeaders)^[I].RawValueLength);
      end;
      if SameText(UnknownName, 'Sec-WebSocket-Extensions') then
        SetString(FSecWebSocketExtensions,
          PAnsiChar(PHTTP_UNKNOWN_HEADER_ARRAY(ARequest.Headers.pUnknownHeaders)^[I].pRawValue),
          PHTTP_UNKNOWN_HEADER_ARRAY(ARequest.Headers.pUnknownHeaders)^[I].RawValueLength);
    end;
  end;
end;

procedure TDextHttpSysConnection.Close;
begin
  // Handled by request-level response close
end;

function TDextHttpSysConnection.GetConnectionId: UInt64;
begin
  Result := FConnectionId;
end;

function TDextHttpSysConnection.GetLocalPort: Word;
begin
  Result := FLocalPort;
end;

function TDextHttpSysConnection.GetRemoteAddress: string;
begin
  Result := FRemoteAddress;
end;

function TDextHttpSysConnection.GetRemotePort: Word;
begin
  Result := FRemotePort;
end;

function TDextHttpSysConnection.IsSecure: Boolean;
begin
  Result := FSecure;
end;

function TDextHttpSysConnection.IsConnected: Boolean;
begin
  Result := FReqQueue <> 0;
end;

function TDextHttpSysConnection.GetTlsVersion: string;
begin
  Result := FTlsVersion;
end;

function TDextHttpSysConnection.GetTlsCipher: string;
begin
  Result := FTlsCipher;
end;

function TDextHttpSysConnection.GetTlsGroup: string;
begin
  Result := FTlsGroup;
end;

function TDextHttpSysConnection.SupportsUpgrade: Boolean;
begin
  Result := FSecWebSocketKey <> '';
end;

function TDextHttpSysConnection.UpgradeToWebSocket: IDextWebSocketConnection;
begin
  Result := TDextHttpSysWebSocketConnection.Create(
    FEngine, FConnectionId, FReqQueue, FRequestId, FSecWebSocketKey,
    FSecWebSocketExtensions);
  // The 101 has gone out: the worker must not send a second response for
  // this request. The WebSocket connection keeps its own operations, buffer,
  // queue handle and request id, so the context is released as usual when
  // the handler returns.
  if FResponse <> nil then
    FResponse.FDetached := True;
end;

{ TDextHttpSysRequestPool }

constructor TDextHttpSysRequestPool.Create(AMaxPoolSize: Integer);
begin
  inherited Create;
  // A zeroed TSpinLock has thread tracking on; the pools do not need it.
  FLock := TSpinLock.Create(False);
  FPool := TList.Create;
  FMaxPoolSize := AMaxPoolSize;
end;

destructor TDextHttpSysRequestPool.Destroy;
var
  Item: Pointer;
begin
  FLock.Enter;
  try
    for Item in FPool do
    begin
      TDextHttpSysRequest(Item).FEngine := nil;
      TDextHttpSysRequest(Item).Free;
    end;
    FPool.Free;
  finally
    FLock.Exit;
  end;
  inherited;
end;

function TDextHttpSysRequestPool.Acquire(AEngine: TDextHttpSysEngine; ARequest: PHTTP_REQUEST;
  AContext: TDextHttpSysContext = nil): TDextHttpSysRequest;
begin
  Result := nil;
  FLock.Enter;
  try
    if FPool.Count > 0 then
    begin
      Result := TDextHttpSysRequest(FPool.Last);
      FPool.Delete(FPool.Count - 1);
    end;
  finally
    FLock.Exit;
  end;

  if Result = nil then
    Result := TDextHttpSysRequest.Create(ARequest);
  Result.Init(AEngine, ARequest, AContext);
end;

procedure TDextHttpSysRequestPool.Release(ARequest: TDextHttpSysRequest);
var
  Pooled: Boolean;
begin
  if ARequest = nil then Exit;

  Pooled := False;
  FLock.Enter;
  try
    if FPool.Count < FMaxPoolSize then
    begin
      FPool.Add(ARequest);
      Pooled := True;
    end;
  finally
    FLock.Exit;
  end;
  // A full pool frees the object outside the lock
  if not Pooled then
  begin
    ARequest.FEngine := nil;
    ARequest.Free;
  end;
end;

{ TDextHttpSysResponsePool }

constructor TDextHttpSysResponsePool.Create(AMaxPoolSize: Integer);
begin
  inherited Create;
  // A zeroed TSpinLock has thread tracking on; the pools do not need it.
  FLock := TSpinLock.Create(False);
  FPool := TList.Create;
  FMaxPoolSize := AMaxPoolSize;
end;

destructor TDextHttpSysResponsePool.Destroy;
var
  Item: Pointer;
begin
  FLock.Enter;
  try
    for Item in FPool do
    begin
      TDextHttpSysResponse(Item).FEngine := nil;
      TDextHttpSysResponse(Item).Free;
    end;
    FPool.Free;
  finally
    FLock.Exit;
  end;
  inherited;
end;

function TDextHttpSysResponsePool.Acquire(AEngine: TDextHttpSysEngine; AReqQueue: THandle;
  ARequestId: HTTP_REQUEST_ID; AContext: TDextHttpSysContext = nil): TDextHttpSysResponse;
begin
  Result := nil;
  FLock.Enter;
  try
    if FPool.Count > 0 then
    begin
      Result := TDextHttpSysResponse(FPool.Last);
      FPool.Delete(FPool.Count - 1);
    end;
  finally
    FLock.Exit;
  end;

  if Result = nil then
    Result := TDextHttpSysResponse.Create(AEngine, AReqQueue, ARequestId);
  Result.Init(AEngine, AReqQueue, ARequestId, AContext);
end;

procedure TDextHttpSysResponsePool.Release(AResponse: TDextHttpSysResponse);
var
  Pooled: Boolean;
begin
  if AResponse = nil then Exit;

  Pooled := False;
  FLock.Enter;
  try
    if FPool.Count < FMaxPoolSize then
    begin
      FPool.Add(AResponse);
      Pooled := True;
    end;
  finally
    FLock.Exit;
  end;
  // A full pool frees the object outside the lock
  if not Pooled then
  begin
    AResponse.FEngine := nil;
    AResponse.Free;
  end;
end;

{ TDextHttpSysWorker }

constructor TDextHttpSysWorker.Create(AEngine: TDextHttpSysEngine; AReqQueue: THandle; const AAffinity: TDextProcessorGroupAffinity);
begin
  inherited Create(True);
  FEngine := AEngine;
  FReqQueue := AReqQueue;
  FAffinity := AAffinity;
  FRequestCache := nil;
  FResponseCache := nil;
  FConnectionCache := nil;
  FreeOnTerminate := False;
end;


destructor TDextHttpSysWorker.Destroy;
begin
  if FRequestCache <> nil then
    FRequestCache.Free;
  if FResponseCache <> nil then
    FResponseCache.Free;
  if FConnectionCache <> nil then
    FConnectionCache.Free;
  inherited;
end;

procedure TDextHttpSysResponse.WriteBytes(AData: Pointer; ALength: Integer);
begin
  if ALength <= 0 then
    Exit;
  if not FHeadersSent then
  begin
    FResponseWriter.Write(TByteSpan.Create(AData, ALength));
    Exit;
  end;
  SendBodyPart(AData, ALength);
end;

procedure TDextHttpSysWorker.PostBodyReceive(AContext: TDextHttpSysContext);
var
  BytesReceived: ULONG;
  ResultCode: ULONG;
begin
  BytesReceived := 0;
  FillChar(AContext.FBodyOp.Overlapped, SizeOf(TOverlapped), 0);
  AContext.FBodyOp.Generation := AContext.FGeneration;
  if Length(AContext.FBodyBuffer) = 0 then
    SetLength(AContext.FBodyBuffer, 65536);
  ResultCode := HttpReceiveRequestEntityBody(FReqQueue, AContext.FRequestId,
    0, @AContext.FBodyBuffer[0], Length(AContext.FBodyBuffer), BytesReceived,
    @AContext.FBodyOp.Overlapped);
  ResultCode := RequeueIfCompletedInline(FEngine, ResultCode, BytesReceived,
    @AContext.FBodyOp.Overlapped);
  if (ResultCode <> ERROR_SUCCESS) and (ResultCode <> ERROR_IO_PENDING) then
  begin
    if ResultCode = ERROR_HANDLE_EOF then
      DispatchRequest(AContext)
    else
      FEngine.ReleaseContext(AContext);
  end;
end;

procedure TDextHttpSysWorker.RejectPayloadTooLarge(AContext: TDextHttpSysContext);
var
  RawResponse: IDextRawResponse;
begin
  AContext.FResponse := FEngine.FResponsePool.Acquire(FEngine, FReqQueue,
    AContext.FRequestId, AContext);
  RawResponse := AContext.FResponse;
  try
    RawResponse.SetStatus(413, 'Content Too Large');
    RawResponse.SetHeader('Connection', 'close');
    RawResponse.Close;
  finally
    RawResponse := nil;
    AContext.FResponse := nil;
    TInterlocked.Decrement(FEngine.FActiveConnections);
    FEngine.ReleaseContext(AContext);
  end;
end;

procedure TDextHttpSysWorker.DispatchRequest(AContext: TDextHttpSysContext);
var
  Connection: IDextServerConnection;
  RawRequest: IDextRawRequest;
  RawResponse: IDextRawResponse;
begin
  AContext.FPrefetchedBody.Position := 0;
  AContext.FConnection := TDextHttpSysConnection.Create(
    FEngine, PHTTP_REQUEST(@AContext.FBuffer[0])^, FReqQueue);
  AContext.FRequest := FEngine.FRequestPool.Acquire(FEngine,
    PHTTP_REQUEST(@AContext.FBuffer[0]), AContext);
  AContext.FResponse := FEngine.FResponsePool.Acquire(FEngine,
    FReqQueue, AContext.FRequestId, AContext);
  AContext.FConnection.FResponse := AContext.FResponse;
  AContext.FRefCount := 2;

  Connection := AContext.FConnection;
  RawRequest := AContext.FRequest;
  RawResponse := AContext.FResponse;
  try
    try
      if Assigned(FEngine.FOptions.OnAcceptConnection) and
         (not FEngine.FOptions.OnAcceptConnection(Connection.RemoteAddress,
           Connection.RemotePort)) then
      begin
        RawResponse.SetStatus(403, 'Forbidden');
        RawResponse.SetHeader('Connection', 'close');
      end
      else if Assigned(FEngine.FOnRequest) then
        FEngine.FOnRequest(Connection, RawRequest, RawResponse);
    except
      on E: Exception do
        SafeWriteLn('--- EXCEPTION IN WORKER FOnRequest: ' + E.ClassName +
          ': ' + E.Message);
    end;
  finally
    try
      RawResponse.Close;
    except
      on E: Exception do
        SafeWriteLn('--- EXCEPTION IN RawResponse.Close: ' + E.ClassName +
          ': ' + E.Message);
    end;
    // The response goes back to its pool: a connection kept past the
    // handler must not reach it any more
    AContext.FConnection.FResponse := nil;
    RawRequest := nil;
    RawResponse := nil;
    Connection := nil;
    TInterlocked.Decrement(FEngine.FActiveConnections);
  end;
end;

procedure TDextHttpSysWorker.Execute;
var
  Transferred: DWORD;
  CompletionKey: NativeUInt;
  Overlapped: POverlapped;
  Op: PDextHttpSysOperation;
  Context: TDextHttpSysContext;
  WebSocket: TDextHttpSysWebSocketConnection;
  Ret: DWORD;
  BodyChunk: PHTTP_DATA_CHUNK_INMEMORY;
  BodyChunkIndex: Integer;
  // The idle hook (DextWorkerIdle), read once: nil = wait as before.
  Idle: TDextWorkerIdleProc;
  WaitMs: Cardinal;
  // Work handled since the last call of the idle hook.
  Worked: Boolean;
begin
  ApplyGroupAffinityToThread(GetCurrentThread, FAffinity);
  Idle := DextWorkerIdle;
  WaitMs := 1000;
  if Assigned(Idle) and (DextWorkerIdleMs > 0) then
    WaitMs := DextWorkerIdleMs;
  Worked := False;

  try
    while not Terminated and FEngine.FRunning do
  begin
    Transferred := 0;
    CompletionKey := 0;
    Overlapped := nil;
    Ret := ERROR_SUCCESS;

    if not GetQueuedCompletionStatus(FEngine.FIocp, Transferred,
      CompletionKey, Overlapped, WaitMs) then
    begin
      Ret := GetLastError;
      if (Ret = WAIT_TIMEOUT) or (Overlapped = nil) then
      begin
        if (Ret = WAIT_TIMEOUT) and Worked and Assigned(Idle) then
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
    end;

    if Overlapped <> nil then
    begin
      Worked := True;
      Op := PDextHttpSysOperation(Overlapped);

      case Op^.Kind of
        hokReceiveRequest:
        begin
          Context := TDextHttpSysContext(Op^.Context);
          if Op^.Generation <> Context.FGeneration then
            Continue;
          if Ret = ERROR_MORE_DATA then
          begin
            if (FEngine.FOptions.MaxRequestHeaderSize > 0) and
               (Transferred > Cardinal(FEngine.FOptions.MaxRequestHeaderSize)) then
            begin
              FEngine.ReleaseContext(Context);
              Continue;
            end;
            Context.FRequestId := PHTTP_REQUEST(@Context.FBuffer[0]).RequestId;
            Context.FBufferCapacity := Transferred;
            SetLength(Context.FBuffer, Context.FBufferCapacity);
            FEngine.PostReceiveRequest(Context);
            Continue;
          end;
          if Ret <> ERROR_SUCCESS then
          begin
            FEngine.ReleaseContext(Context);
            Continue;
          end;

          TInterlocked.Increment(FEngine.FTotalRequests);
          TInterlocked.Increment(FEngine.FActiveConnections);

          // Post replacement receive
          FEngine.PostReceiveRequest(FEngine.AcquireContext);

          Context.FRequestId := PHTTP_REQUEST(
            @Context.FBuffer[0]).RequestId;
          Context.FPrefetchedBody.Size := 0;
          BodyChunk := PHTTP_DATA_CHUNK_INMEMORY(PHTTP_REQUEST(
            @Context.FBuffer[0]).pEntityChunks);
          for BodyChunkIndex := 0 to PHTTP_REQUEST(
            @Context.FBuffer[0]).EntityChunkCount - 1 do
          begin
            if (BodyChunk^.DataChunkType = hctFromMemory) and
               (BodyChunk^.pBuffer <> nil) and
               (BodyChunk^.BufferLength > 0) then
              Context.FPrefetchedBody.WriteBuffer(BodyChunk^.pBuffer^,
                BodyChunk^.BufferLength);
            Inc(BodyChunk);
          end;

          if (FEngine.FOptions.MaxRequestBodySize > 0) and
             (Context.FPrefetchedBody.Size > FEngine.FOptions.MaxRequestBodySize) then
            RejectPayloadTooLarge(Context)
          else if (PHTTP_REQUEST(@Context.FBuffer[0]).Flags and
              HTTP_REQUEST_FLAG_MORE_ENTITY_BODY_EXISTS) <> 0 then
            PostBodyReceive(Context)
          else
            DispatchRequest(Context);
        end;

        hokReceiveBody:
        begin
          Context := TDextHttpSysContext(Op^.Context);
          if Op^.Generation <> Context.FGeneration then
            Continue;
          if Transferred > 0 then
          begin
            if (FEngine.FOptions.MaxRequestBodySize > 0) and
               (Context.FPrefetchedBody.Size + Transferred >
                FEngine.FOptions.MaxRequestBodySize) then
            begin
              RejectPayloadTooLarge(Context);
              Continue;
            end;
            Context.FPrefetchedBody.WriteBuffer(Context.FBodyBuffer[0],
              Transferred);
          end;
          if (Ret = ERROR_SUCCESS) and (Transferred > 0) then
            PostBodyReceive(Context)
          else if (Ret = ERROR_SUCCESS) or (Ret = ERROR_HANDLE_EOF) then
            DispatchRequest(Context)
          else
          begin
            TInterlocked.Decrement(FEngine.FActiveConnections);
            FEngine.ReleaseContext(Context);
          end;
        end;

        hokSendHeaders, hokSendBody:
        begin
          Context := TDextHttpSysContext(Op^.Context);
          if Op^.Generation <> Context.FGeneration then
            Continue;
          if Context.FResponse <> nil then
            Context.FResponse.ResetBody;
          Context.FResponseIntf := nil;
          Context.FRequestIntf := nil;
        end;

        hokWebSocketReceive:
        begin
          WebSocket := TDextHttpSysWebSocketConnection(Op^.Context);
          try
            WebSocket.CompleteReceive(Transferred, Ret);
          finally
            WebSocket._Release;
          end;
        end;

        hokWebSocketSend:
        begin
          WebSocket := TDextHttpSysWebSocketConnection(Op^.Context);
          try
            WebSocket.CompleteSend(Transferred, Ret);
          finally
            WebSocket._Release;
          end;
        end;
      end;
    end;
  end;
  finally
    ReleaseThreadLocalPools;
  end;
end;

{ TDextHttpSysEngine }

constructor TDextHttpSysEngine.Create(const AOptions: TServerEngineOptions);
begin
  inherited Create;
  FOptions := AOptions;
  FServerSessionId := 0;
  FUrlGroupId := 0;
  FReqQueue := 0;
  FRunning := False;
  FIocp := 0;
  FContextPool := TList.Create;
  FAllContexts := TList.Create;
  FContextPoolLock := TSpinLock.Create(False);
  FWorkers := TList.Create;
  FBufferPool := TDextHttpSysBufferPool.Create(64);
  FRequestPool := TDextHttpSysRequestPool.Create(64);
  FResponsePool := TDextHttpSysResponsePool.Create(64);
  InitializeHttpSys;
end;

destructor TDextHttpSysEngine.Destroy;
var
  I: Integer;
begin
  //raise Exception.Create('TDextHttpSysEngine.Destroy CALLED');
  Stop;
  FWorkers.Free;
  // Contexts first: a context still holds the request and response of the
  // last request it served, and freeing it hands them back through
  // RecycleRequest / RecycleResponse. Freed the other way round, they went
  // into pools that were already gone (the fields still pointed at them), so
  // Release spun forever on a dead TSpinLock or raised an access violation.
  for I := 0 to FAllContexts.Count - 1 do
    TDextHttpSysContext(FAllContexts[I]).Free;
  FAllContexts.Free;
  FContextPool.Free;
  // nil, so that anything recycled from now on is freed instead of pooled.
  FreeAndNil(FRequestPool);
  FreeAndNil(FResponsePool);
  FreeAndNil(FBufferPool);
  inherited;
end;

procedure TDextHttpSysEngine.RecycleRequest(ARequest: TDextHttpSysRequest);
begin
  if Assigned(FRequestPool) then
    FRequestPool.Release(ARequest)
  else
    ARequest.Free;
end;

procedure TDextHttpSysEngine.RecycleResponse(AResponse: TDextHttpSysResponse);
begin
  if Assigned(FResponsePool) then
    FResponsePool.Release(AResponse)
  else
    AResponse.Free;
end;

procedure TDextHttpSysEngine.Bind(const AAddress: string; APort: Word);
begin
  FAddress := AAddress;
  FListeningPort := APort;
end;

procedure TDextHttpSysEngine.InitializeHttpSys;
var
  Ret: ULONG;
begin
  Ret := HttpInitialize(HTTPAPI_VERSION_2, HTTP_INITIALIZE_SERVER, nil);
  if Ret <> ERROR_SUCCESS then
    raise EOSError.Create('HttpInitialize failed with error code: ' + IntToStr(Ret));

  Ret := HttpCreateServerSession(HTTPAPI_VERSION_2, FServerSessionId, 0);
  if Ret <> ERROR_SUCCESS then
    raise EOSError.Create('HttpCreateServerSession failed with error code: ' + IntToStr(Ret));

  Ret := HttpCreateUrlGroup(FServerSessionId, FUrlGroupId, 0);
  if Ret <> ERROR_SUCCESS then
    raise EOSError.Create('HttpCreateUrlGroup failed with error code: ' + IntToStr(Ret));

  Ret := HttpCreateRequestQueue(HTTPAPI_VERSION_2, nil, nil, 0, FReqQueue);
  if Ret <> ERROR_SUCCESS then
    raise EOSError.Create('HttpCreateRequestQueue failed with error code: ' + IntToStr(Ret));

  ConfigureTimeouts;
  ConfigureLimits;
end;

procedure TDextHttpSysEngine.ConfigureLimits;
var
  Binding: HTTP_BINDING_INFO;
  QueueLength: ULONG;
  ConnLimit: HTTP_CONNECTION_LIMIT_INFO;
  Bandwidth: HTTP_BANDWIDTH_LIMIT_INFO;
  Ret: ULONG;

  procedure SetQosProperty(var Info: HTTP_QOS_SETTING_INFO; AQosType: HTTP_QOS_SETTING_TYPE;
    AInfoLen: ULONG; AAlsoForSession: Boolean);
  begin
    Info.QosType := AQosType;
    // QosSetting points at Flags/Max* immediately after the HTTP_QOS_SETTING_INFO header.
    Info.QosSetting := Pointer(PByte(@Info) + SizeOf(HTTP_QOS_SETTING_INFO));
    if AAlsoForSession then
    begin
      Ret := HttpSetServerSessionProperty(
        FServerSessionId, HttpServerQosProperty, @Info, AInfoLen);
      if Ret <> ERROR_SUCCESS then
        raise EOSError.Create('HttpSetServerSessionProperty (QoS) failed with error code: ' +
          IntToStr(Ret));
    end;
    Ret := HttpSetUrlGroupProperty(
      FUrlGroupId, HttpServerQosProperty, @Info, AInfoLen);
    if Ret <> ERROR_SUCCESS then
      raise EOSError.Create('HttpSetUrlGroupProperty (QoS) failed with error code: ' +
        IntToStr(Ret));
  end;

begin
  Binding.Flags := 1;
  Binding.RequestQueueHandle := FReqQueue;

  Ret := HttpSetUrlGroupProperty(
    FUrlGroupId,
    HttpServerBindingProperty,
    @Binding,
    SizeOf(Binding)
  );

  if Ret <> ERROR_SUCCESS then
    raise EOSError.Create('HttpSetUrlGroupProperty (Binding) failed with error code: ' + IntToStr(Ret));

  if FOptions.QueueLength > 0 then
  begin
    QueueLength := ULONG(FOptions.QueueLength);
    Ret := HttpSetRequestQueueProperty(
      FReqQueue,
      HttpServerQueueLengthProperty,
      @QueueLength,
      SizeOf(QueueLength),
      0,
      nil
    );
    if Ret <> ERROR_SUCCESS then
      raise EOSError.Create('HttpSetRequestQueueProperty (QueueLength) failed with error code: ' +
        IntToStr(Ret));
  end;

  if FOptions.MaxConnections > 0 then
  begin
    FillChar(ConnLimit, SizeOf(ConnLimit), 0);
    ConnLimit.Flags := 1;
    ConnLimit.MaxConnections := ULONG(FOptions.MaxConnections);
    SetQosProperty(ConnLimit.Info, HttpQosSettingTypeConnectionLimit,
      SizeOf(ConnLimit), False);
  end;

  if FOptions.MaxBandwidth > 0 then
  begin
    FillChar(Bandwidth, SizeOf(Bandwidth), 0);
    Bandwidth.Flags := 1;
    if FOptions.MaxBandwidth < Integer(HTTP_MIN_ALLOWED_BANDWIDTH_THROTTLING_RATE) then
      Bandwidth.MaxBandwidth := HTTP_MIN_ALLOWED_BANDWIDTH_THROTTLING_RATE
    else
      Bandwidth.MaxBandwidth := ULONG(FOptions.MaxBandwidth);
    SetQosProperty(Bandwidth.Info, HttpQosSettingTypeBandwidth,
      SizeOf(Bandwidth), True);
  end;
end;

procedure TDextHttpSysEngine.ConfigureTimeouts;
var
  Timeout: HTTP_TIMEOUT_LIMIT_INFO;
  Ret: ULONG;

  function ClampTimeoutSec(AValue: Integer): USHORT;
  begin
    if AValue <= 0 then
      Result := 0
    else if AValue > High(USHORT) then
      Result := High(USHORT)
    else
      Result := USHORT(AValue);
  end;

begin
  FillChar(Timeout, SizeOf(Timeout), 0);
  Timeout.Flags := 1;
  Timeout.EntityBody := ClampTimeoutSec(FOptions.EntityBodyTimeoutSec);
  Timeout.DrainEntityBody := ClampTimeoutSec(FOptions.DrainEntityBodyTimeoutSec);
  Timeout.RequestQueue := ClampTimeoutSec(FOptions.RequestQueueTimeoutSec);
  Timeout.HeaderWait := ClampTimeoutSec(FOptions.HeaderWaitTimeoutSec);
  if FOptions.KeepAlive then
    Timeout.IdleConnection := ClampTimeoutSec(FOptions.KeepAliveTimeoutSec);
  if FOptions.MinSendRate > 0 then
    Timeout.MinSendRate := ULONG(FOptions.MinSendRate);

  // Skip the round-trip when every field is left at the system default.
  if (Timeout.EntityBody = 0) and (Timeout.DrainEntityBody = 0) and
     (Timeout.RequestQueue = 0) and (Timeout.IdleConnection = 0) and
     (Timeout.HeaderWait = 0) and (Timeout.MinSendRate = 0) then
    Exit;

  Ret := HttpSetUrlGroupProperty(
    FUrlGroupId,
    HttpServerTimeoutsProperty,
    @Timeout,
    SizeOf(Timeout)
  );
  if Ret <> ERROR_SUCCESS then
    raise EOSError.Create('HttpSetUrlGroupProperty (Timeouts) failed with error code: ' +
      IntToStr(Ret));
end;

procedure TDextHttpSysEngine.RegisterSslBinding;
const
  ERROR_FILE_NOT_FOUND = 2;
  ERROR_INSUFFICIENT_BUFFER = 122;
  ERROR_NO_MORE_ITEMS = 259;
  // HTTP_SERVICE_CONFIG_SSL_PARAM: a NULL pSslCertStoreName means "MY".
  DEFAULT_CERT_STORE = 'MY';
  SKIP_HINT = ', or set ValidateSslBinding to False if the bindings are managed outside the service';
var
  Address: SOCKADDR_IN;
  IsWildcard: Boolean;
  IsHostName: Boolean;
  DisplayAddress: string;
  BindingText: string;
  Query: HTTP_SERVICE_CONFIG_SSL_QUERY;
  Binding: PHTTP_SERVICE_CONFIG_SSL_SET;
  SniQuery: HTTP_SERVICE_CONFIG_SSL_SNI_QUERY;
  SniBinding: PHTTP_SERVICE_CONFIG_SSL_SNI_SET;
  Buffer: TBytes;
  Ret: ULONG;
  Token: DWORD;
  Mismatch: string;
  FirstMismatch: string;
  SniOnPort: Integer;

  function NormalizeHash(const Value: string): string;
  var
    Ch: Char;
  begin
    Result := '';
    for Ch in Value do
      if CharInSet(Ch, ['0'..'9', 'a'..'f', 'A'..'F']) then
        Result := Result + UpCase(Ch);
  end;

  function IsEmptyGuid(const Value: TGUID): Boolean;
  begin
    Result := IsEqualGUID(Value, TGUID.Empty);
  end;

  function BindingHash(const AParam: HTTP_SERVICE_CONFIG_SSL_PARAM): string;
  var
    I: Integer;
  begin
    Result := '';
    for I := 0 to Integer(AParam.CertHashLength) - 1 do
      Result := Result +
        IntToHex(PByte(NativeUInt(AParam.pCertHash) + NativeUInt(I))^, 2);
  end;

  function BindingStore(const AParam: HTTP_SERVICE_CONFIG_SSL_PARAM): string;
  begin
    if AParam.pCertStoreName <> nil then
      Result := AParam.pCertStoreName
    else
      Result := DEFAULT_CERT_STORE;
  end;

  // Compares a binding with the configured expectations; an empty expectation
  // is not checked. Returns '' when the binding matches, the reason otherwise.
  function CheckBinding(const AParam: HTTP_SERVICE_CONFIG_SSL_PARAM;
    const ABindingText: string): string;
  var
    ExpectedHash: string;
  begin
    Result := '';
    ExpectedHash := NormalizeHash(FOptions.SslCertHash);
    if (ExpectedHash <> '') and not SameText(ExpectedHash, BindingHash(AParam)) then
      Exit(Format('http.sys SSL binding certificate mismatch for %s. Expected %s, found %s',
        [ABindingText, ExpectedHash, BindingHash(AParam)]));
    if (FOptions.SslCertStoreName <> '') and
       not SameText(FOptions.SslCertStoreName, BindingStore(AParam)) then
      Exit(Format('http.sys SSL binding store mismatch for %s. Expected %s, found %s',
        [ABindingText, FOptions.SslCertStoreName, BindingStore(AParam)]));
    if not IsEmptyGuid(FOptions.HttpSysAppId) and
       not IsEqualGUID(FOptions.HttpSysAppId, AParam.AppId) then
      Exit(Format('http.sys SSL binding AppId mismatch for %s. Expected %s, found %s',
        [ABindingText, GUIDToString(FOptions.HttpSysAppId), GUIDToString(AParam.AppId)]));
  end;

  procedure AcceptBinding(const AParam: HTTP_SERVICE_CONFIG_SSL_PARAM;
    const ABindingText: string);
  var
    Reason: string;
  begin
    Reason := CheckBinding(AParam, ABindingText);
    if Reason <> '' then
      raise EInvalidOperation.Create(Reason);
    SafeWriteLn(Format(
      '[http.sys] Validated HTTPS binding %s (certificate %s, store %s, AppId %s)',
      [ABindingText, BindingHash(AParam), BindingStore(AParam),
       GUIDToString(AParam.AppId)]));
  end;

  // Size query, then read. Returns ERROR_SUCCESS with ABuffer filled, or the
  // error of the query (ERROR_FILE_NOT_FOUND, ERROR_NO_MORE_ITEMS, ...).
  function QueryBinding(AConfigId: HTTP_SERVICE_CONFIG_ID; AQuery: Pointer;
    AQuerySize: ULONG; out ABuffer: TBytes): ULONG;
  var
    Required: ULONG;
  begin
    ABuffer := nil;
    Required := 0;
    Result := HttpQueryServiceConfiguration(0, Ord(AConfigId), AQuery, AQuerySize,
      nil, 0, Required, nil);
    if (Result <> ERROR_INSUFFICIENT_BUFFER) or (Required = 0) then
      Exit;
    SetLength(ABuffer, Required);
    Result := HttpQueryServiceConfiguration(0, Ord(AConfigId), AQuery, AQuerySize,
      Pointer(ABuffer), Length(ABuffer), Required, nil);
  end;

begin
  if not FOptions.UseHttps then
    Exit;
  if not FOptions.ValidateSslBinding then
  begin
    SafeWriteLn(Format(
      '[http.sys] HTTPS binding validation skipped for port %d (ValidateSslBinding = False)',
      [FListeningPort]));
    Exit;
  end;

  // The bind address is the wildcard, an IPv4 address or a host name.
  FillChar(Address, SizeOf(Address), 0);
  Address.sin_family := AF_INET;
  Address.sin_port := htons(FListeningPort);
  IsWildcard := (FAddress = '') or (FAddress = '+') or (FAddress = '*') or
    (FAddress = '0.0.0.0');
  IsHostName := False;
  if not IsWildcard then
  begin
    if Pos(':', FAddress) > 0 then
      raise EArgumentException.CreateFmt(
        'http.sys HTTPS binding validation requires an IPv4 address or a host name; received "%s"',
        [FAddress]);
    Address.sin_addr := inet_addr(PAnsiChar(AnsiString(FAddress)));
    IsHostName := Address.sin_addr = INADDR_NONE;
  end;
  if IsWildcard then
    DisplayAddress := '0.0.0.0'
  else
    DisplayAddress := FAddress;

  Ret := HttpInitialize(HTTPAPI_VERSION_2, HTTP_INITIALIZE_CONFIG, nil);
  if Ret <> ERROR_SUCCESS then
    raise EOSError.CreateFmt(
      'HttpInitialize(CONFIG) failed while validating HTTPS binding (error %d)', [Ret]);
  try
    // 1. IP:port binding (netsh http add sslcert ipport=...). For a specific
    //    IPv4 address http.sys falls back to the 0.0.0.0:port binding.
    if not IsHostName then
    begin
      FillChar(Query, SizeOf(Query), 0);
      Query.QueryDesc := HttpServiceConfigQueryExact;
      Query.KeyDesc.pIpPort := @Address;
      Ret := QueryBinding(HttpServiceConfigSslCertInfo, @Query, SizeOf(Query), Buffer);
      if (Ret = ERROR_FILE_NOT_FOUND) and not IsWildcard then
      begin
        Address.sin_addr := 0;
        Ret := QueryBinding(HttpServiceConfigSslCertInfo, @Query, SizeOf(Query), Buffer);
        if Ret = ERROR_SUCCESS then
          DisplayAddress := '0.0.0.0';
      end;
      if Ret = ERROR_SUCCESS then
      begin
        Binding := PHTTP_SERVICE_CONFIG_SSL_SET(Pointer(Buffer));
        AcceptBinding(Binding.ParamDesc,
          Format('%s:%d', [DisplayAddress, FListeningPort]));
        Exit;
      end;
      if Ret <> ERROR_FILE_NOT_FOUND then
        raise EOSError.CreateFmt(
          'Unable to query http.sys SSL binding for %s:%d (error %d)',
          [DisplayAddress, FListeningPort, Ret]);
    end;

    // 2. Host name (SNI) bindings (netsh http add sslcert hostnameport=...).
    //    Their address is the wildcard: only the port and the host count.
    FillChar(SniQuery, SizeOf(SniQuery), 0);
    PSOCKADDR_IN(@SniQuery.KeyDesc.IpPort)^.sin_family := AF_INET;
    PSOCKADDR_IN(@SniQuery.KeyDesc.IpPort)^.sin_port := htons(FListeningPort);

    if IsHostName then
    begin
      SniQuery.QueryDesc := HttpServiceConfigQueryExact;
      SniQuery.KeyDesc.Host := PWideChar(FAddress);
      Ret := QueryBinding(HttpServiceConfigSslSniCertInfo, @SniQuery,
        SizeOf(SniQuery), Buffer);
      if Ret = ERROR_FILE_NOT_FOUND then
        raise EInvalidOperation.CreateFmt(
          'No http.sys SSL binding exists for host name %s:%d. Inspect or provision it with: netsh http show sslcert hostnameport=%s:%d' + SKIP_HINT,
          [FAddress, FListeningPort, FAddress, FListeningPort]);
      if Ret <> ERROR_SUCCESS then
        raise EOSError.CreateFmt(
          'Unable to query http.sys SSL binding for host name %s:%d (error %d)',
          [FAddress, FListeningPort, Ret]);
      SniBinding := PHTTP_SERVICE_CONFIG_SSL_SNI_SET(Pointer(Buffer));
      AcceptBinding(SniBinding.ParamDesc,
        Format('host name %s:%d', [FAddress, FListeningPort]));
      Exit;
    end;

    // Wildcard or IPv4 address without an IP:port binding: a host name binding
    // on the same port serves the prefix too, chosen by the client's SNI.
    SniQuery.QueryDesc := HttpServiceConfigQueryNext;
    FirstMismatch := '';
    SniOnPort := 0;
    Token := 0;
    while True do
    begin
      SniQuery.dwToken := Token;
      Ret := QueryBinding(HttpServiceConfigSslSniCertInfo, @SniQuery,
        SizeOf(SniQuery), Buffer);
      if Ret = ERROR_NO_MORE_ITEMS then
        Break;
      if Ret <> ERROR_SUCCESS then
        raise EOSError.CreateFmt(
          'Unable to enumerate http.sys host name SSL bindings (error %d)', [Ret]);
      Inc(Token);

      SniBinding := PHTTP_SERVICE_CONFIG_SSL_SNI_SET(Pointer(Buffer));
      if ntohs(PSOCKADDR_IN(@SniBinding.KeyDesc.IpPort)^.sin_port) <> FListeningPort then
        Continue;
      Inc(SniOnPort);
      BindingText := Format('host name %s:%d',
        [string(SniBinding.KeyDesc.Host), FListeningPort]);
      Mismatch := CheckBinding(SniBinding.ParamDesc, BindingText);
      if Mismatch = '' then
      begin
        AcceptBinding(SniBinding.ParamDesc, BindingText);
        Exit;
      end;
      if FirstMismatch = '' then
        FirstMismatch := Mismatch;
    end;

    if SniOnPort > 0 then
      raise EInvalidOperation.CreateFmt(
        'No http.sys SSL binding for %s:%d, and none of the %d host name bindings on port %d matches the configuration. First: %s',
        [DisplayAddress, FListeningPort, SniOnPort, FListeningPort, FirstMismatch]);
    raise EInvalidOperation.CreateFmt(
      'No http.sys SSL binding exists for %s:%d, nor a host name binding on port %d. Inspect or provision it with: netsh http show sslcert ipport=%s:%d' + SKIP_HINT,
      [DisplayAddress, FListeningPort, FListeningPort, DisplayAddress, FListeningPort]);
  finally
    HttpTerminate(HTTP_INITIALIZE_CONFIG, nil);
  end;
end;

procedure TDextHttpSysEngine.Start;
var
  UrlPrefix: string;
  Ret: ULONG;
  i: Integer;
  ThreadCount: Integer;
  Receives: Integer;
  Worker: TDextHttpSysWorker;
  Err: EOSError;
  Affinity: TDextProcessorGroupAffinity;
  Scheme: string;
  FormattedPathBase: string;
  LocalhostPrefix: string;
  LocalIpPrefix: string;

  function AddUrl(const Prefix: string): ULONG;
  var
    WidePrefix: WideString;
  begin
    WidePrefix := Prefix;
    Result := HttpAddUrlToUrlGroup(FUrlGroupId, PWideChar(WidePrefix), 0, 0);
  end;

begin
  if FRunning then Exit;

  Scheme := 'http';
  if FOptions.UseHttps then
  begin
    Scheme := 'https';
    RegisterSslBinding;
  end;

  FormattedPathBase := '';
  if FOptions.PathBase <> '' then
  begin
    FormattedPathBase := FOptions.PathBase;
    if not FormattedPathBase.StartsWith('/') then
      FormattedPathBase := '/' + FormattedPathBase;
    if FormattedPathBase.EndsWith('/') then
      FormattedPathBase := Copy(FormattedPathBase, 1,
        Length(FormattedPathBase) - 1);
  end;

  // Register prefix
  if (FAddress = '0.0.0.0') or (FAddress = '+') or (FAddress = '') then
    UrlPrefix := Format('%s://+:%d%s/', [Scheme, FListeningPort,
      FormattedPathBase])
  else
    UrlPrefix := Format('%s://%s:%d%s/', [Scheme, FAddress, FListeningPort,
      FormattedPathBase]);
    
  SafeWriteLn('[http.sys] Registering URL Prefix in Kernel: ' + UrlPrefix);
  Ret := AddUrl(UrlPrefix);

  if Ret = ERROR_SUCCESS then
    SafeWriteLn('[http.sys] URL Prefix successfully registered in Kernel: ' +
      UrlPrefix)
  else if Ret = 183 {ERROR_ALREADY_EXISTS} then
    SafeWriteLn('[http.sys] URL Prefix is already active in Kernel: ' +
      UrlPrefix);

  if (Ret = 5) and ((FAddress = '0.0.0.0') or (FAddress = '+') or
    (FAddress = '')) then
  begin
    UrlPrefix := Format('%s://127.0.0.1:%d%s/', [Scheme, FListeningPort,
      FormattedPathBase]);
    Ret := AddUrl(UrlPrefix);
    if (Ret = ERROR_SUCCESS) or (Ret = 183 {ERROR_ALREADY_EXISTS}) then
    begin
      LocalhostPrefix := Format('%s://localhost:%d%s/',
        [Scheme, FListeningPort, FormattedPathBase]);
      AddUrl(LocalhostPrefix);
    end;
  end
  else if (Ret = ERROR_SUCCESS) or (Ret = 183 {ERROR_ALREADY_EXISTS}) then
  begin
    // Garante escuta nos aliases locais caso escutando via + ou 0.0.0.0
    LocalhostPrefix := Format('%s://localhost:%d%s/',
      [Scheme, FListeningPort, FormattedPathBase]);
    AddUrl(LocalhostPrefix);
    LocalIpPrefix := Format('%s://127.0.0.1:%d%s/',
      [Scheme, FListeningPort, FormattedPathBase]);
    AddUrl(LocalIpPrefix);
  end;

  // 183 (ERROR_ALREADY_EXISTS) é tolerado pois o prefixo já se encontra registrado no Kernel
  if (Ret <> ERROR_SUCCESS) and (Ret <> 183 {ERROR_ALREADY_EXISTS}) then
  begin
    if Ret = 5 then
    begin
      Err := EOSError.Create(
        'HttpAddUrlToUrlGroup failed to register ' + UrlPrefix
        + ' (Access Denied).' + #13#10 +
        'This error occurs because registering URL prefixes on all'
        + ' interfaces (+ or 0.0.0.0) requires admin privileges.'
      );
      Err.ErrorCode := Ret;
      raise Err;
    end
    else
    begin
      Err := EOSError.Create('HttpAddUrlToUrlGroup failed to register '
        + UrlPrefix + ' with error code: ' + IntToStr(Ret));
      Err.ErrorCode := Ret;
      raise Err;
    end;
  end;

  FIocp := CreateIoCompletionPort(INVALID_HANDLE_VALUE, 0, 0, 0);
  if FIocp = 0 then
    raise EOSError.Create('CreateIoCompletionPort failed');

  if CreateIoCompletionPort(FReqQueue, FIocp, 1, 0) = 0 then
    raise EOSError.Create('Failed to associate request queue with IOCP');

  // With the SkipIocpOnSuccess option, an operation that completes at once
  // queues no completion packet: the response send finishes inline (one
  // worker wake-up less per request), the other operations requeue the packet
  // themselves (RequeueIfCompletedInline). If Windows refuses the mode,
  // nothing changes. Off by default.
  FSkipIocpOnSuccess := FOptions.SkipIocpOnSuccess and
    SetFileCompletionNotificationModes(FReqQueue,
      FILE_SKIP_COMPLETION_PORT_ON_SUCCESS or FILE_SKIP_SET_EVENT_ON_HANDLE);

  FRunning := True;

  // Start Worker Threads
  ThreadCount := HttpSysWorkerCount(FOptions);

  for i := 0 to ThreadCount - 1 do
  begin
    GetProcessorGroupAffinityForWorker(i, Affinity);
    Worker := TDextHttpSysWorker.Create(Self, FReqQueue, Affinity);
    FWorkers.Add(Worker);
    Worker.Start;
  end;

  Receives := HttpSysReceiveCount(FOptions, ThreadCount);
  for i := 0 to Receives - 1 do
    PostReceiveRequest(AcquireContext);
end;

procedure TDextHttpSysEngine.Stop(AGracefulTimeoutMs: Integer);
var
  I: Integer;
  Worker: TDextHttpSysWorker;
begin
  if not FRunning then Exit;

  FRunning := False;

  if FReqQueue <> 0 then
  begin
    HttpCloseRequestQueue(FReqQueue);
    FReqQueue := 0;
  end;

  // Stop threads
  for I := 0 to FWorkers.Count - 1 do
  begin
    Worker := TDextHttpSysWorker(FWorkers[I]);
    Worker.Terminate;
  end;

  for I := 0 to FWorkers.Count - 1 do
  begin
    Worker := TDextHttpSysWorker(FWorkers[I]);
    Worker.WaitFor;
    Worker.Free;
  end;
  FWorkers.Clear;

  if FIocp <> 0 then
  begin
    CloseHandle(FIocp);
    FIocp := 0;
  end;

  if FUrlGroupId <> 0 then
  begin
    HttpCloseUrlGroup(FUrlGroupId);
    FUrlGroupId := 0;
  end;

  if FServerSessionId <> 0 then
  begin
    HttpCloseServerSession(FServerSessionId);
    FServerSessionId := 0;
  end;

  HttpTerminate(HTTP_INITIALIZE_SERVER, nil);
  FReqQueue := 0;

  // Start pre-posted the first receives from THIS thread, which gave it a pool
  // of its own. Only this thread can free it.
  ReleaseThreadLocalPools;
end;

function TDextHttpSysEngine.GetActiveConnections: Integer;
begin
  Result := FActiveConnections;
end;

function TDextHttpSysEngine.GetListenPort: Word;
begin
  Result := FListeningPort;
end;

function TDextHttpSysEngine.GetTotalRequests: Int64;
begin
  Result := FTotalRequests;
end;

procedure TDextHttpSysEngine.SetOnConnection(const AHandler: TConnectionEventHandler);
begin
  FOnConnection := AHandler;
end;

procedure TDextHttpSysEngine.SetOnDisconnection(const AHandler: TConnectionEventHandler);
begin
  FOnDisconnection := AHandler;
end;

procedure TDextHttpSysEngine.SetOnRequest(const AHandler: TRequestEventHandler);
begin
  FOnRequest := AHandler;
end;

procedure TDextHttpSysEngine.SetOnUpgrade(const AHandler: TUpgradeEventHandler);
begin
  FOnUpgrade := AHandler;
end;

procedure TDextHttpSysEngine.SetConnectionHandler(const AHandler: IConnectionHandler);
begin
  // HTTP.sys is a kernel-mode HTTP listener and does not support raw connection handlers
end;

class function TDextHttpSysEngine.Factory(Port: Integer; Pipeline: TRequestDelegate; Services: IServiceProvider): IWebHost;
begin
  Result := nil;
end;
{$ENDIF}

procedure LoadKnownRequestHeadersMap;
{$IFDEF MSWINDOWS}
var
  i: Integer;
begin
  KnownRequestHeadersMapGlobal := TDictionary<string, Integer>.Create(True, False, 0);
  for i := 0 to 40 do
    KnownRequestHeadersMapGlobal.Add(HTTP_KNOWN_REQUEST_HEADERS[i], i);

  KnownResponseHeadersMapGlobal := TDictionary<string, Integer>.Create(True, False, 0);
  for i := 0 to 29 do
    KnownResponseHeadersMapGlobal.Add(HTTP_KNOWN_RESPONSE_HEADERS[i], i);
end;
{$ELSE}
begin
end;
{$ENDIF}

procedure UnloadKnownRequestHeadersMap;
begin
{$IFDEF MSWINDOWS}
  KnownRequestHeadersMapGlobal.Free;
  KnownResponseHeadersMapGlobal.Free;
{$ENDIF}
end;

initialization
  LoadKnownRequestHeadersMap;

finalization
  UnloadKnownRequestHeadersMap;

end.
