program Dext.Async.ParallelFor.Tests;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  Dext.Utils,
  Dext.Testing,
  DextAsyncParallelForTests in 'UnitTests\DextAsyncParallelForTests.pas',
  DextAsyncSchedulerTests in 'UnitTests\DextAsyncSchedulerTests.pas';

begin
  SetConsoleCharSet();
  try
    SafeWriteLn;
    SafeWriteLn('Dext Async Parallel For / Scheduler Unit Tests');
    SafeWriteLn('==============================================');
    SafeWriteLn;
    RunTests(TTest
      .Configure
      .Verbose
      .RegisterFixtures([
        TDextAsyncParallelForTests,
        TDextAsyncSchedulerTests
      ]));
  except
    on E: Exception do
    begin
      SafeWriteLn('FATAL ERROR: ' + E.ClassName + ': ' + E.Message);
      ExitCode := 1;
    end;
  end;
end.
