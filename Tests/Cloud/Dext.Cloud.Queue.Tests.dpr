program Dext.Cloud.Queue.Tests;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  Dext.Utils,
  Dext.Testing,
  DextCloudQueueTests in 'DextCloudQueueTests.pas';

begin
  SetConsoleCharSet();
  try
    SafeWriteLn;
    SafeWriteLn('Dext Cloud Queue Unit Tests');
    SafeWriteLn('===========================');
    SafeWriteLn;
    RunTests(TTest
      .Configure
      .Verbose
      .RegisterFixtures([
        TDextCloudQueueTests
      ]));
  except
    on E: Exception do
    begin
      SafeWriteLn('FATAL ERROR: ' + E.ClassName + ': ' + E.Message);
      ExitCode := 1;
    end;
  end;
end.
