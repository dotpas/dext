program Dext.OpenLocal.Remainder.Tests;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  Dext.Utils,
  Dext.Testing,
  DextOpenLocalRemainderTests in 'UnitTests\DextOpenLocalRemainderTests.pas';

begin
  SetConsoleCharSet();
  try
    SafeWriteLn;
    SafeWriteLn('Dext Open Local Remainder Unit Tests');
    SafeWriteLn('====================================');
    SafeWriteLn;
    RunTests(TTest
      .Configure
      .Verbose
      .RegisterFixtures([
        TDextOpenLocalRemainderTests
      ]));
  except
    on E: Exception do
    begin
      SafeWriteLn('FATAL ERROR: ' + E.ClassName + ': ' + E.Message);
      ExitCode := 1;
    end;
  end;
end.
