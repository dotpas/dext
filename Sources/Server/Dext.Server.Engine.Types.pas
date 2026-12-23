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
{  Configuration options and types for native server engines.               }
{                                                                           }
{***************************************************************************}
unit Dext.Server.Engine.Types;

interface

uses
  System.SysUtils;

{$SCOPEDENUMS ON}

const
  /// <summary>
  ///   Default of TServerEngineOptions.HttpSysContextsPerThread: the Http.Sys
  ///   contexts each I/O worker keeps for reuse.
  /// </summary>
  DefaultHttpSysContextsPerThread = 32;

type
  /// <summary>
  ///   Configuration options for the Dext high-performance server engines.
  /// </summary>
  TServerEngineOptions = record
    /// <summary>
    ///   Number of I/O worker threads. 0 means auto-detect: the CPU count, and
    ///   for Http.Sys four per logical processor (the extra workers take
    ///   requests while handlers wait on databases or remote calls).
    /// </summary>
    IoThreadCount: Integer;
    /// <summary>Size of the receive buffer per connection in bytes (default: 8192).</summary>
    ReceiveBufferSize: Integer;
    /// <summary>Maximum concurrent connections. 0 means unlimited.</summary>
    MaxConnections: Integer;
    /// <summary>Graceful shutdown drain timeout in milliseconds (default: 5000).</summary>
    ShutdownTimeoutMs: Integer;
    /// <summary>Enable Keep-Alive (default: True).</summary>
    KeepAlive: Boolean;
    /// <summary>Keep-Alive timeout in seconds (default: 120).</summary>
    KeepAliveTimeoutSec: Integer;
    /// <summary>The IP address or host to bind the server to (default: '0.0.0.0').</summary>
    BindAddress: string;
    /// <summary>
    ///   Max threads for the Epoll request executor. 0 uses the CPU count.
    ///   Epoll always runs handlers on this executor so an I/O thread can keep
    ///   accepting and reading while a handler waits. An identity store-lock
    ///   wait stays inside the handler and starts a spare executor thread,
    ///   so discovery still answers when every executor thread would otherwise
    ///   be stuck. Spare threads stop after the waits end and release their
    ///   stacks while the server is still running. The pipeline runs once
    ///   for that waiting request.
    /// </summary>
    MaxExecutorThreads: Integer;
    /// <summary>Max queue capacity for task executor (default: 1024).</summary>
    MaxQueueCapacity: Integer;
    /// <summary>Outstanding Http.Sys receives per I/O worker (default: 2).</summary>
    OutstandingReceiveDepth: Integer;
    /// <summary>
    ///   Total outstanding Http.Sys receives. 0 (default) means: one per
    ///   logical processor when IoThreadCount is 0 (the depth is then not
    ///   used), and IoThreadCount x OutstandingReceiveDepth when IoThreadCount
    ///   is set. With more workers than receives, the extra workers only pick
    ///   up requests while others are blocked (database, file, remote call).
    /// </summary>
    OutstandingReceives: Integer;
    /// <summary>
    ///   Http.Sys contexts each I/O worker keeps for reuse (default:
    ///   DefaultHttpSysContextsPerThread, 32; 0 means the default). The others
    ///   go back to the shared pool, behind a lock.
    /// </summary>
    HttpSysContextsPerThread: Integer;
    /// <summary>
    ///   Http.Sys: set FILE_SKIP_COMPLETION_PORT_ON_SUCCESS on the request
    ///   queue (default: False). A response send that completes at once is then
    ///   finished inline instead of waking a worker; the other operations that
    ///   complete at once post their completion packet themselves. If Windows
    ///   refuses the mode, nothing changes.
    /// </summary>
    SkipIocpOnSuccess: Boolean;
    /// <summary>
    ///   Http.sys request-queue length (HttpServerQueueLengthProperty).
    ///   0 leaves the kernel default (typically 1000).
    /// </summary>
    QueueLength: Integer;
    /// <summary>
    ///   Http.sys max bandwidth in bytes/sec (HttpServerQosProperty).
    ///   0 means unlimited / not configured.
    /// </summary>
    MaxBandwidth: Integer;
    /// <summary>
    ///   Entity body timeout in seconds. On Http.sys, 0 leaves the system
    ///   default. On IOCP and Epoll, 0 means no absolute body deadline and a
    ///   positive value closes a request whose body is still incomplete.
    /// </summary>
    EntityBodyTimeoutSec: Integer;
    /// <summary>
    ///   Header wait in seconds. On Http.sys, 0 leaves the system default.
    ///   On IOCP and Epoll, 0 uses the Kestrel default of 30 seconds, a
    ///   positive value is the wait, and a negative value disables the wait.
    /// </summary>
    HeaderWaitTimeoutSec: Integer;
    /// <summary>
    ///   IOCP and Epoll minimum request-body rate in bytes per second.
    ///   0 uses the Kestrel default of 240. A positive value is the rate.
    ///   A negative value disables the rate check. Http.sys ignores this field.
    /// </summary>
    MinRequestBodyDataRate: Integer;
    /// <summary>
    ///   Seconds of grace before the IOCP and Epoll body rate is measured.
    ///   0 uses the Kestrel default of 5 seconds.
    /// </summary>
    MinRequestBodyDataRateGraceSec: Integer;
    /// <summary>
    ///   Http.sys RequestQueue timeout in seconds. 0 leaves the system default.
    /// </summary>
    RequestQueueTimeoutSec: Integer;
    /// <summary>
    ///   Http.sys DrainEntityBody timeout in seconds. 0 leaves the system default.
    /// </summary>
    DrainEntityBodyTimeoutSec: Integer;
    /// <summary>
    ///   Http.sys MinSendRate in bytes/sec. 0 leaves the system default.
    /// </summary>
    MinSendRate: Integer;
    /// <summary>Maximum accepted native request-header buffer size.</summary>
    MaxRequestHeaderSize: Integer;
    /// <summary>Maximum accepted request body size.</summary>
    MaxRequestBodySize: Int64;
    /// <summary>Enable HTTPS/SSL on the server engine (default: False).</summary>
    UseHttps: Boolean;
    /// <summary>SSL Certificate Hash (Thumbprint) for Windows Schannel / http.sys.</summary>
    SslCertHash: string;
    /// <summary>PEM certificate chain used by user-mode TLS providers.</summary>
    SslCertFile: string;
    /// <summary>PEM private key used by user-mode TLS providers.</summary>
    SslKeyFile: string;
    /// <summary>Optional CA bundle used by user-mode TLS providers.</summary>
    SslRootCertFile: string;
    /// <summary>Configured TLS provider name.</summary>
    SslProvider: string;
    /// <summary>Windows certificate store used by the http.sys binding.</summary>
    SslCertStoreName: string;
    /// <summary>Administrative owner of an http.sys SSL binding.</summary>
    HttpSysAppId: TGUID;
    /// <summary>
    ///   Validate the http.sys SSL binding at startup (default: True). Set it to
    ///   False when the bindings are managed outside the service (IIS, win-acme,
    ///   Group Policy, central certificate store).
    /// </summary>
    ValidateSslBinding: Boolean;
    /// <summary>Base path prefix (e.g. '/myapp').</summary>
    PathBase: string;
    /// <summary>
    ///   Optional accept hook. Return False to close the socket before TLS or
    ///   a worker sees the connection. Nil accepts every peer.
    /// </summary>
    OnAcceptConnection: TFunc<string, Word, Boolean>;

    /// <summary>Creates a default configuration options record.</summary>
    class function Default: TServerEngineOptions; static;
  end;

  /// <summary>
  ///   Fluent helper for TServerEngineOptions to chain configurations.
  /// </summary>
  TServerEngineOptionsHelper = record helper for TServerEngineOptions
    /// <summary>Enables or disables HTTPS/SSL on the server engine.</summary>
    function WithHttps(AValue: Boolean = True): TServerEngineOptions;
    /// <summary>Configures the SSL Certificate Hash (Thumbprint) for Windows Schannel / http.sys.</summary>
    function WithSslCertHash(const AHash: string): TServerEngineOptions;
    /// <summary>Enables or disables the http.sys SSL binding validation at startup.</summary>
    function WithSslBindingValidation(AValue: Boolean = True): TServerEngineOptions;
    /// <summary>Configures the number of worker I/O threads.</summary>
    /// <param name="ACount">Number of threads (0 for CPU count auto-detection).</param>
    function WithIoThreads(ACount: Integer): TServerEngineOptions;
    /// <summary>Configures the connection socket read/receive buffer size.</summary>
    /// <param name="ASize">Buffer size in bytes.</param>
    function WithReceiveBufferSize(ASize: Integer): TServerEngineOptions;
    /// <summary>Configures the maximum concurrent connections limit.</summary>
    /// <param name="AConnections">Connections limit (0 for unlimited).</param>
    function WithMaxConnections(AConnections: Integer): TServerEngineOptions;
    /// <summary>Configures the graceful shutdown timeout.</summary>
    /// <param name="ATimeoutMs">Timeout duration in milliseconds.</param>
    function WithShutdownTimeout(ATimeoutMs: Integer): TServerEngineOptions;
    /// <summary>Configures keep-alive socket configuration.</summary>
    /// <param name="AEnable">True to enable keep-alive.</param>
    /// <param name="ATimeoutSec">Keep-alive timeout in seconds.</param>
    function WithKeepAlive(AEnable: Boolean; ATimeoutSec: Integer = 120): TServerEngineOptions;
    /// <summary>Configures the server bind address (e.g. '0.0.0.0', '127.0.0.1', or '+').</summary>
    /// <param name="AAddress">The bind address string.</param>
    function WithBindAddress(const AAddress: string): TServerEngineOptions;
    /// <summary>Configures max threads for request executor pool.</summary>
    function WithMaxExecutorThreads(ACount: Integer): TServerEngineOptions;
    /// <summary>Configures max queue capacity for request executor.</summary>
    function WithMaxQueueCapacity(ACapacity: Integer): TServerEngineOptions;
    /// <summary>Configures outstanding Http.Sys receives per worker (1..8).</summary>
    function WithOutstandingReceiveDepth(
      ADepth: Integer): TServerEngineOptions;
    /// <summary>Configures the total outstanding Http.Sys receives (0 = one per logical processor, or workers x depth when IoThreadCount is set).</summary>
    function WithOutstandingReceives(ACount: Integer): TServerEngineOptions;
    /// <summary>Configures the Http.Sys contexts each worker keeps for reuse (0 = default, 32).</summary>
    function WithHttpSysContextsPerThread(ACount: Integer): TServerEngineOptions;
    /// <summary>Http.Sys: finishes the sends that complete at once inline (FILE_SKIP_COMPLETION_PORT_ON_SUCCESS; default off).</summary>
    function WithSkipIocpOnSuccess(AEnabled: Boolean = True): TServerEngineOptions;
    /// <summary>Configures the http.sys request-queue length (0 = kernel default).</summary>
    function WithQueueLength(ALength: Integer): TServerEngineOptions;
    /// <summary>Configures the http.sys max bandwidth in bytes/sec (0 = unlimited).</summary>
    function WithMaxBandwidth(ABytesPerSec: Integer): TServerEngineOptions;
    /// <summary>Configures http.sys kernel timeouts (seconds; 0 = system default).</summary>
    function WithHttpSysTimeouts(AEntityBodySec: Integer = 0;
      AHeaderWaitSec: Integer = 0; ARequestQueueSec: Integer = 0;
      ADrainEntityBodySec: Integer = 0;
      AMinSendRate: Integer = 0): TServerEngineOptions;
    /// <summary>
    ///   Configures IOCP and Epoll request timeouts. 0 selects the Kestrel
    ///   default. A negative header wait or body rate disables that check.
    /// </summary>
    function WithSocketRequestTimeouts(AHeaderWaitSec, AEntityBodySec,
      AMinBodyDataRate, AGraceSec: Integer): TServerEngineOptions;
    /// <summary>Configures native request header and body size limits.</summary>
    function WithRequestSizeLimits(AHeaderBytes: Integer;
      ABodyBytes: Int64): TServerEngineOptions;
    /// <summary>Configures the base path prefix (e.g. '/myapp').</summary>
    function WithPathBase(const APathBase: string): TServerEngineOptions;
    /// <summary>
    ///   Sets the accept hook. Return False from AHook to close the socket
    ///   before TLS or a worker sees the connection.
    /// </summary>
    function WithOnAcceptConnection(
      const AHook: TFunc<string, Word, Boolean>): TServerEngineOptions;
  end;

  /// <summary>
  ///   Common low-level HTTP parsing helper utilities for raw byte buffers.
  /// </summary>
  TDextHttpParserCommon = record
  public
    class function FindByte(const ABuffer: TBytes; AStart, AEnd: Integer; AByte: Byte): Integer; static; inline;
    class function FindCRLF(const ABuffer: TBytes; AStart, AEnd: Integer): Integer; static; inline;
    class function CompareBytesCI(const ABuffer: TBytes; AStart, ALen: Integer; const AStr: string): Boolean; static; inline;
  end;

/// <summary>
///   Global entry point for fluently configuring TServerEngineOptions.
/// </summary>
function ServerEngineOptions: TServerEngineOptions; inline;

implementation

uses
  Dext.Collections.Simd;

{ TServerEngineOptions }

class function TServerEngineOptions.Default: TServerEngineOptions;
begin
  Result.IoThreadCount := 0;
  Result.ReceiveBufferSize := 8192;
  Result.MaxConnections := 0;
  Result.ShutdownTimeoutMs := 5000;
  Result.KeepAlive := True;
  Result.KeepAliveTimeoutSec := 120;
  Result.BindAddress := '0.0.0.0';
  Result.MaxExecutorThreads := 0;
  Result.MaxQueueCapacity := 1024;
  Result.OutstandingReceiveDepth := 2;
  Result.OutstandingReceives := 0;
  Result.HttpSysContextsPerThread := DefaultHttpSysContextsPerThread;
  Result.SkipIocpOnSuccess := False;
  Result.QueueLength := 0;
  Result.MaxBandwidth := 0;
  Result.EntityBodyTimeoutSec := 0;
  Result.HeaderWaitTimeoutSec := 0;
  Result.MinRequestBodyDataRate := 0;
  Result.MinRequestBodyDataRateGraceSec := 0;
  Result.RequestQueueTimeoutSec := 0;
  Result.DrainEntityBodyTimeoutSec := 0;
  Result.MinSendRate := 0;
  Result.MaxRequestHeaderSize := 64 * 1024;
  Result.MaxRequestBodySize := 16 * 1024 * 1024;
  Result.UseHttps := False;
  Result.SslCertStoreName := 'MY';
  Result.SslProvider := 'Auto';
  Result.HttpSysAppId := TGUID.Empty;
  Result.ValidateSslBinding := True;
  Result.PathBase := '';
  Result.OnAcceptConnection := nil;
end;

function ServerEngineOptions: TServerEngineOptions;
begin
  Result := TServerEngineOptions.Default;
end;

{ TServerEngineOptionsHelper }

function TServerEngineOptionsHelper.WithHttps(AValue: Boolean): TServerEngineOptions;
begin
  Self.UseHttps := AValue;
  Result := Self;
end;

function TServerEngineOptionsHelper.WithSslCertHash(const AHash: string): TServerEngineOptions;
begin
  Self.SslCertHash := AHash;
  Result := Self;
end;

function TServerEngineOptionsHelper.WithSslBindingValidation(AValue: Boolean): TServerEngineOptions;
begin
  Self.ValidateSslBinding := AValue;
  Result := Self;
end;

function TServerEngineOptionsHelper.WithIoThreads(ACount: Integer): TServerEngineOptions;
begin
  Self.IoThreadCount := ACount;
  Result := Self;
end;

function TServerEngineOptionsHelper.WithReceiveBufferSize(ASize: Integer): TServerEngineOptions;
begin
  Self.ReceiveBufferSize := ASize;
  Result := Self;
end;

function TServerEngineOptionsHelper.WithMaxConnections(AConnections: Integer): TServerEngineOptions;
begin
  Self.MaxConnections := AConnections;
  Result := Self;
end;

function TServerEngineOptionsHelper.WithShutdownTimeout(ATimeoutMs: Integer): TServerEngineOptions;
begin
  Self.ShutdownTimeoutMs := ATimeoutMs;
  Result := Self;
end;

function TServerEngineOptionsHelper.WithKeepAlive(AEnable: Boolean; ATimeoutSec: Integer): TServerEngineOptions;
begin
  Self.KeepAlive := AEnable;
  Self.KeepAliveTimeoutSec := ATimeoutSec;
  Result := Self;
end;

function TServerEngineOptionsHelper.WithBindAddress(
  const AAddress: string): TServerEngineOptions;
begin
  Self.BindAddress := AAddress;
  Result := Self;
end;

function TServerEngineOptionsHelper.WithMaxExecutorThreads(
  ACount: Integer): TServerEngineOptions;
begin
  Self.MaxExecutorThreads := ACount;
  Result := Self;
end;

function TServerEngineOptionsHelper.WithMaxQueueCapacity(
  ACapacity: Integer): TServerEngineOptions;
begin
  Self.MaxQueueCapacity := ACapacity;
  Result := Self;
end;

function TServerEngineOptionsHelper.WithOutstandingReceives(
  ACount: Integer): TServerEngineOptions;
begin
  Self.OutstandingReceives := ACount;
  Result := Self;
end;

function TServerEngineOptionsHelper.WithHttpSysContextsPerThread(
  ACount: Integer): TServerEngineOptions;
begin
  Self.HttpSysContextsPerThread := ACount;
  Result := Self;
end;

function TServerEngineOptionsHelper.WithSkipIocpOnSuccess(
  AEnabled: Boolean): TServerEngineOptions;
begin
  Self.SkipIocpOnSuccess := AEnabled;
  Result := Self;
end;

function TServerEngineOptionsHelper.WithOutstandingReceiveDepth(
  ADepth: Integer): TServerEngineOptions;
begin
  if ADepth < 1 then
    ADepth := 1
  else if ADepth > 8 then
    ADepth := 8;
  Self.OutstandingReceiveDepth := ADepth;
  Result := Self;
end;

function TServerEngineOptionsHelper.WithQueueLength(
  ALength: Integer): TServerEngineOptions;
begin
  Self.QueueLength := ALength;
  Result := Self;
end;

function TServerEngineOptionsHelper.WithMaxBandwidth(
  ABytesPerSec: Integer): TServerEngineOptions;
begin
  Self.MaxBandwidth := ABytesPerSec;
  Result := Self;
end;

function TServerEngineOptionsHelper.WithHttpSysTimeouts(
  AEntityBodySec, AHeaderWaitSec, ARequestQueueSec, ADrainEntityBodySec,
  AMinSendRate: Integer): TServerEngineOptions;
begin
  Self.EntityBodyTimeoutSec := AEntityBodySec;
  Self.HeaderWaitTimeoutSec := AHeaderWaitSec;
  Self.RequestQueueTimeoutSec := ARequestQueueSec;
  Self.DrainEntityBodyTimeoutSec := ADrainEntityBodySec;
  Self.MinSendRate := AMinSendRate;
  Result := Self;
end;

function TServerEngineOptionsHelper.WithSocketRequestTimeouts(
  AHeaderWaitSec, AEntityBodySec, AMinBodyDataRate,
  AGraceSec: Integer): TServerEngineOptions;
begin
  Self.HeaderWaitTimeoutSec := AHeaderWaitSec;
  Self.EntityBodyTimeoutSec := AEntityBodySec;
  Self.MinRequestBodyDataRate := AMinBodyDataRate;
  Self.MinRequestBodyDataRateGraceSec := AGraceSec;
  Result := Self;
end;

function TServerEngineOptionsHelper.WithRequestSizeLimits(
  AHeaderBytes: Integer; ABodyBytes: Int64): TServerEngineOptions;
begin
  Self.MaxRequestHeaderSize := AHeaderBytes;
  Self.MaxRequestBodySize := ABodyBytes;
  Result := Self;
end;

function TServerEngineOptionsHelper.WithPathBase(
  const APathBase: string): TServerEngineOptions;
begin
  Self.PathBase := APathBase;
  Result := Self;
end;

function TServerEngineOptionsHelper.WithOnAcceptConnection(
  const AHook: TFunc<string, Word, Boolean>): TServerEngineOptions;
begin
  Self.OnAcceptConnection := AHook;
  Result := Self;
end;

{ TDextHttpParserCommon }

class function TDextHttpParserCommon.FindByte(const ABuffer: TBytes; AStart, AEnd: Integer; AByte: Byte): Integer;
var
  I, Count, Idx: Integer;
begin
  if AEnd <= AStart then
    Exit(-1);
  Count := AEnd - AStart;
  // SIMD path for larger scans (hot CRLF / SP searches in headers).
  if Count >= 16 then
  begin
    Idx := TDextSimd.IndexOfByte(@ABuffer[AStart], Count, AByte);
    if Idx >= 0 then
      Exit(AStart + Idx);
    Exit(-1);
  end;
  for I := AStart to AEnd - 1 do
    if ABuffer[I] = AByte then
      Exit(I);
  Result := -1;
end;

class function TDextHttpParserCommon.FindCRLF(const ABuffer: TBytes; AStart, AEnd: Integer): Integer;
var
  I: Integer;
begin
  for I := AStart to AEnd - 2 do
    if (ABuffer[I] = 13) and (ABuffer[I+1] = 10) then
      Exit(I);
  Result := -1;
end;

class function TDextHttpParserCommon.CompareBytesCI(const ABuffer: TBytes; AStart, ALen: Integer; const AStr: string): Boolean;
var
  I: Integer;
  B1, B2: Byte;
  PStr: PChar;
begin
  if ALen <> Length(AStr) then Exit(False);
  PStr := PChar(AStr);
  for I := 0 to ALen - 1 do
  begin
    B1 := ABuffer[AStart + I];
    B2 := Ord(PStr[I]);
    if (B1 >= 65) and (B1 <= 90) then B1 := B1 + 32;
    if (B2 >= 65) and (B2 <= 90) then B2 := B2 + 32;
    if B1 <> B2 then Exit(False);
  end;
  Result := True;
end;

end.
