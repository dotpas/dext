program TestLogConcurrentInit;

// Regression test for the cold-start race in the global Log class.
//
// Log.Initialize used to assign FFactory first and FLogger only at the very
// end, after the sidecar probe and other slow setup. A second thread arriving
// in between saw FLogger = nil, called Initialize, which returned early because
// FFactory was already set, and then dereferenced a nil logger.
//
// This program releases a batch of threads at the same moment, all of them
// hitting Log for the first time. It must run in a fresh process: once Log has
// been initialized the race window is gone. Exit code 0 means every thread
// logged successfully.

{$APPTYPE CONSOLE}

uses
  {$IFDEF MSWINDOWS}
  Winapi.Windows,
  {$ENDIF}
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  Dext.Logging.Global;

const
  ThreadCount = 32;

var
  StartGate: TEvent;
  Failures: Integer;
  FirstError: string;

type
  TLogWorker = class(TThread)
  private
    FIndex: Integer;
  protected
    procedure Execute; override;
  public
    constructor Create(AIndex: Integer);
  end;

constructor TLogWorker.Create(AIndex: Integer);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FIndex := AIndex;
end;

procedure TLogWorker.Execute;
begin
  StartGate.WaitFor(INFINITE);
  // Spread the arrivals over a few milliseconds. Released all at once, the
  // threads tend to race each other into Initialize; staggered, most of them
  // land while the first one is still inside it, which is the case that broke.
  Sleep(FIndex mod 16);
  try
    Log.Debug('Concurrent first call from worker {0}', [FIndex]);
  except
    on E: Exception do
    begin
      if TInterlocked.Increment(Failures) = 1 then
        FirstError := E.ClassName + ': ' + E.Message;
    end;
  end;
end;

var
  Workers: array[0..ThreadCount - 1] of TLogWorker;
  I: Integer;
begin
  // Keep the console sink quiet; the sidecar probe is left on purpose since it
  // is what makes the initialization window wide enough to hit reliably.
  {$IFDEF MSWINDOWS}
  SetEnvironmentVariable('DEXT_PROJECT_TYPE', 'Tests');
  {$ENDIF}

  Failures := 0;
  StartGate := TEvent.Create(nil, True, False, '');
  try
    for I := Low(Workers) to High(Workers) do
    begin
      Workers[I] := TLogWorker.Create(I);
      Workers[I].Start;
    end;

    // Give every thread time to park on the gate, then release them together
    Sleep(200);
    StartGate.SetEvent;

    for I := Low(Workers) to High(Workers) do
    begin
      Workers[I].WaitFor;
      Workers[I].Free;
    end;
  finally
    StartGate.Free;
  end;

  if Failures = 0 then
  begin
    Writeln(Format('PASS: %d threads logged concurrently on a cold Log', [ThreadCount]));
    ExitCode := 0;
  end
  else
  begin
    Writeln(Format('FAIL: %d of %d threads failed. First error: %s',
      [Failures, ThreadCount, FirstError]));
    ExitCode := 1;
  end;
end.
