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
{  Created: 2026-01-28                                                      }
{                                                                           }
{  Dext.Logging.Global - Application-wide logger (Log.Info, Log.Error...)   }
{                                                                           }
{  Lazily creates a TAsyncLoggerFactory on first use. Console sink outside  }
{  test runs; the Sidecar sink only when configured explicitly              }
{  (DEXT_SIDECAR_ENABLED=true or TSidecarOptions.Enabled).                  }
{                                                                           }
{***************************************************************************}
unit Dext.Logging.Global;

{$OVERFLOWCHECKS OFF}
{$RANGECHECKS OFF}

interface

uses
  System.SysUtils,
  System.Classes,
  Dext.Logging,
  Dext.Logging.Async,
  Dext.Logging.Sinks,
  Dext.Logging.Sinks.Sidecar,
  Dext.Logging.Telemetry,
  Dext.Options;

type
  /// <summary>
  ///   Provides a static entry point for application-wide logging.
  /// </summary>
  Log = class
  private
    class var FLogger: ILogger;
    class var FFactory: TAsyncLoggerFactory;
    class var FMetricsExporter: TThread;
    class var FMetricsObserver: ITelemetryObserver;
    class var FFinalized: Boolean;
    // Serializes the first-time setup. Without it, a burst of concurrent first
    // calls (e.g. HTTP requests right after startup) could see FFactory already
    // assigned but FLogger still nil, and dereference a nil logger.
    class var FInitLock: TObject;
    class function GetLogger: ILogger; static;
    class procedure DoInitialize; static;
  public
    class constructor Create;
    class destructor Destroy;
    
    /// <summary>
    ///   Initializes the global logger with default sinks (Console, File).
    ///   Calling this is optional; if not called, default config is used on first access.
    /// </summary>
    class procedure Initialize;
    
    /// <summary>
    ///   Adds a custom sink to the global logging pipeline.
    /// </summary>
    class procedure AddSink(const ASink: ILogSink);

    /// <summary>
    ///   True when the global logger has at least one sink. Callers on hot
    ///   paths (the test runner) skip scopes and formatting when nothing
    ///   would receive them. Does not initialize the logger.
    /// </summary>
    class function HasSinks: Boolean;

    /// <summary>
    ///   Entries below ALevel are discarded before being formatted. The
    ///   default is Information. Initializes the logger if needed.
    /// </summary>
    class procedure SetMinimumLevel(ALevel: TLogLevel);
    
    /// <summary>
    ///   Access the global logger instance.
    /// </summary>
    class property Logger: ILogger read GetLogger;
    
    // Convenience proxies (optional, but requested "Static Registry")
    
    class procedure Trace(const AMessage: string); overload;
    class procedure Trace(const AMessage: string; const AArgs: array of const); overload;
    
    class procedure Debug(const AMessage: string); overload;
    class procedure Debug(const AMessage: string; const AArgs: array of const); overload;
    
    class procedure Info(const AMessage: string); overload;
    class procedure Info(const AMessage: string; const AArgs: array of const); overload;
    
    class procedure Warn(const AMessage: string); overload;
    class procedure Warn(const AMessage: string; const AArgs: array of const); overload;
    
    class procedure Error(const AMessage: string); overload;
    class procedure Error(const AMessage: string; const AArgs: array of const); overload;
    class procedure Error(const AException: Exception; const AMessage: string; const AArgs: array of const); overload;
    
    class procedure Critical(const AMessage: string); overload;
    class procedure Critical(const AMessage: string; const AArgs: array of const); overload;
    class procedure Critical(const AException: Exception; const AMessage: string; const AArgs: array of const); overload;
    
    class procedure LogGeneric(ALevel: TLogLevel; const AMessage: string; const AArgs: array of const); overload;
    class procedure LogGeneric(ALevel: TLogLevel; const AException: Exception; const AMessage: string; const AArgs: array of const); overload;
    // ... add more as needed
  end;

implementation

uses
  Dext.Utils,
  Dext;

type
  /// <summary>Scope returned by the null logger: does nothing.</summary>
  TNullScope = class(TInterfacedObject, IDisposable)
  public
    procedure Dispose;
  end;

  /// <summary>
  ///   Logger handed out after the unit finalized: a late Log.Info (from the
  ///   finalization of another unit, or a thread still running) is ignored
  ///   instead of touching the freed pipeline.
  /// </summary>
  TNullLogger = class(TAbstractLogger)
  protected
    procedure Log(ALevel: TLogLevel; const AMessage: string; const AArgs: array of const); override;
    procedure Log(ALevel: TLogLevel; const AException: Exception; const AMessage: string; const AArgs: array of const); override;
    function IsEnabled(ALevel: TLogLevel): Boolean; override;
    function BeginScope(const AMessage: string; const AArgs: array of const): IDisposable; override;
    function BeginScope(const AState: TObject): IDisposable; override;
  end;

{ TNullScope }

procedure TNullScope.Dispose;
begin
end;

{ TNullLogger }

procedure TNullLogger.Log(ALevel: TLogLevel; const AMessage: string; const AArgs: array of const);
begin
end;

procedure TNullLogger.Log(ALevel: TLogLevel; const AException: Exception; const AMessage: string; const AArgs: array of const);
begin
end;

function TNullLogger.IsEnabled(ALevel: TLogLevel): Boolean;
begin
  Result := False;
end;

function TNullLogger.BeginScope(const AMessage: string; const AArgs: array of const): IDisposable;
begin
  Result := TNullScope.Create;
end;

function TNullLogger.BeginScope(const AState: TObject): IDisposable;
begin
  Result := TNullScope.Create;
end;

var
  // Not an interface variable on purpose: it must outlive the finalization
  // of this unit. One extra reference keeps it alive; it is registered as an
  // expected leak so FastMM does not report it.
  GNullLogger: TNullLogger;

{ Log }

class constructor Log.Create;
begin
  FLogger := nil;
  FFactory := nil;
  FFinalized := False;
  FInitLock := TObject.Create;
  if GNullLogger = nil then
  begin
    GNullLogger := TNullLogger.Create;
    GNullLogger._AddRef;
    {$IFDEF MSWINDOWS}
    {$WARN SYMBOL_PLATFORM OFF} // the leak report this silences is Windows-only
    RegisterExpectedMemoryLeak(GNullLogger);
    {$WARN SYMBOL_PLATFORM ON}
    {$ENDIF}
  end;
end;

class destructor Log.Destroy;
begin
  // From here on Log answers with a null logger and never rebuilds the
  // pipeline (units finalized after this one may still call Log.*)
  FFinalized := True;
  FLogger := nil;
  
  if FMetricsExporter <> nil then
  begin
    FMetricsExporter.Terminate;
    FMetricsExporter.WaitFor;
    FMetricsExporter.Free;
    FMetricsExporter := nil;
  end;
  
  if FMetricsObserver <> nil then
  begin
    if TDiagnosticSource.Instance <> nil then
      TDiagnosticSource.Instance.Unsubscribe(FMetricsObserver);
    FMetricsObserver := nil;
  end;

  if FFactory <> nil then
  begin
    FFactory.Dispose;
    FFactory.Free;
    FFactory := nil;
  end;

  FInitLock.Free;
  FInitLock := nil;
end;

class procedure Log.Initialize;
begin
  // Fast path: once the logger is published nobody needs the lock again
  if FLogger <> nil then Exit;
  // After unit finalization the lock is gone; callers fall through to GNullLogger
  if FFinalized or (FInitLock = nil) then Exit;

  TMonitor.Enter(FInitLock);
  try
    // FFactory is assigned at the start of DoInitialize, so this also covers a
    // re-entrant call from the same thread while setup is still running.
    if FFactory <> nil then Exit;
    try
      DoInitialize;
    except
      // Undo the partial setup so a later call can retry, rather than leaving
      // a factory without a logger behind.
      FLogger := nil;
      if FFactory <> nil then
      begin
        FFactory.Dispose;
        FFactory.Free;
        FFactory := nil;
      end;
      raise;
    end;
  finally
    TMonitor.Exit(FInitLock);
  end;
end;

class procedure Log.DoInitialize;
var
  PortStr: string;
  EnabledStr: string;
  Port: Integer;
  IsTestMode: Boolean;
  SidecarUrl: string;
  Options: IOptions<TSidecarOptions>;
  Enabled: Boolean;
begin
  // Always called under FInitLock, see Initialize
  if FFinalized or (FFactory <> nil) then
    Exit; // already initialized, or the unit is finalizing

  FFactory := TAsyncLoggerFactory.Create;
  
  // Default Sinks (Disable console sink in test mode to keep runner output clean)
  IsTestMode := (Pos('.tests', LowerCase(ExtractFileName(ParamStr(0)))) > 0) or
    (GetEnvironmentVariable('DEXT_PROJECT_TYPE') = 'Tests') or
    FindCmdLineSwitch('no-wait');

  if not IsTestMode then
    FFactory.AddSink(TConsoleSink.Create);

  // Sidecar: off unless configured explicitly (DEXT_SIDECAR_ENABLED=true or
  // TSidecarOptions.Enabled). There is no auto-detection: probing a closed
  // port on Windows loopback takes ~2 s per address (::1, then 127.0.0.1), so
  // every process without a Sidecar paid ~4 s on its first log call.
  Port := 3030;
  Enabled := False;

  // 1. Environment Variable
  PortStr := GetEnvironmentVariable('DEXT_SIDECAR_PORT');
  if PortStr <> '' then
    Port := StrToIntDef(PortStr, 3030);

  EnabledStr := GetEnvironmentVariable('DEXT_SIDECAR_ENABLED');
  if EnabledStr <> '' then
    Enabled := SameText(EnabledStr, 'true');

  // 2. IOptions (if available via Default Provider)
  try
    Options := TDextServices.GetService<IOptions<TSidecarOptions>>(TDextServices.DefaultProvider);
    if (Options <> nil) and (Options.Value <> nil) then
    begin
      if Options.Value.Port <> 0 then
        Port := Options.Value.Port;
        
      if EnabledStr = '' then
        Enabled := Options.Value.Enabled;
    end;
  except
    // Provider might not be ready or Options not registered, ignore
  end;

  if Enabled then
  begin
    SidecarUrl := 'http://localhost:' + Port.ToString;
    SafeWriteLn('>> [Log] Initializing Sidecar Sink at ' + SidecarUrl);
    FFactory.AddSink(TSidecarSink.Create(SidecarUrl));
    TDiagnosticSource.Instance.Subscribe(TSidecarTelemetryObserver.Create(SidecarUrl));
    
    // Subscribe metrics aggregator observer to DiagnosticSource
    FMetricsObserver := TMetricsTelemetryObserver.Create;
    TDiagnosticSource.Instance.Subscribe(FMetricsObserver);
    
    // Launch periodic background metrics exporter
    FMetricsExporter := TSidecarMetricsExporter.Create(SidecarUrl);
  end;
  
  // Create the Logger instance. Keep this last: a non-nil FLogger is what
  // tells other threads the setup is complete.
  FLogger := FFactory.CreateLogger('App');
  if Enabled then
    SafeWriteLn('>> [Log] Logger initialized (Sidecar enabled)')
  else
    SafeWriteLn('>> [Log] Logger initialized (Sidecar disabled)');
end;

class procedure Log.AddSink(const ASink: ILogSink);
begin
  // Test FLogger, not FFactory: FFactory is visible before setup has finished
  if FLogger = nil then
    Initialize;
  if FFactory <> nil then
    FFactory.AddSink(ASink);
end;

class function Log.HasSinks: Boolean;
begin
  Result := (FFactory <> nil) and FFactory.HasSinks;
end;

class procedure Log.SetMinimumLevel(ALevel: TLogLevel);
begin
  if FFactory = nil then
    Initialize;
  if FFactory <> nil then
    FFactory.SetMinimumLevel(ALevel);
end;

class function Log.GetLogger: ILogger;
begin
  if FLogger = nil then
    Initialize;
  Result := FLogger;
  if Result = nil then
    Result := GNullLogger; // only after finalization: ignores everything
end;

class procedure Log.Trace(const AMessage: string);
begin
  Logger.Trace(AMessage, []);
end;

class procedure Log.Trace(const AMessage: string; const AArgs: array of const);
begin
  Logger.Trace(AMessage, AArgs);
end;

class procedure Log.Debug(const AMessage: string);
begin
  Logger.Debug(AMessage, []);
end;

class procedure Log.Debug(const AMessage: string; const AArgs: array of const);
begin
  Logger.Debug(AMessage, AArgs);
end;

class procedure Log.Info(const AMessage: string);
begin
  Logger.Info(AMessage, []);
end;

class procedure Log.Info(const AMessage: string; const AArgs: array of const);
begin
  Logger.Info(AMessage, AArgs);
end;

class procedure Log.Warn(const AMessage: string);
begin
  Logger.Warn(AMessage, []);
end;

class procedure Log.Warn(const AMessage: string; const AArgs: array of const);
begin
  Logger.Warn(AMessage, AArgs);
end;

class procedure Log.Error(const AMessage: string);
begin
  Logger.Error(AMessage, []);
end;

class procedure Log.Error(const AMessage: string; const AArgs: array of const);
begin
  Logger.Error(AMessage, AArgs);
end;

class procedure Log.Error(const AException: Exception; const AMessage: string; const AArgs: array of const);
begin
  Logger.Error(AException, AMessage, AArgs);
end;

class procedure Log.Critical(const AMessage: string);
begin
  Logger.Critical(AMessage, []);
end;

class procedure Log.Critical(const AMessage: string; const AArgs: array of const);
begin
  Logger.Critical(AMessage, AArgs);
end;

class procedure Log.Critical(const AException: Exception; const AMessage: string; const AArgs: array of const);
begin
  Logger.Critical(AException, AMessage, AArgs);
end;

class procedure Log.LogGeneric(ALevel: TLogLevel; const AMessage: string; const AArgs: array of const);
begin
  Logger.Log(ALevel, AMessage, AArgs);
end;

class procedure Log.LogGeneric(ALevel: TLogLevel; const AException: Exception; const AMessage: string; const AArgs: array of const);
begin
  Logger.Log(ALevel, AException, AMessage, AArgs);
end;

end.
