program Dext.KeyedDI.Tests;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  Dext.Utils,
  Dext.Testing,
  DextKeyedDiTests in 'UnitTests\DextKeyedDiTests.pas';

begin
  SetConsoleCharSet();
  try
    SafeWriteLn;
    SafeWriteLn('Dext Keyed DI Unit Tests');
    SafeWriteLn('========================');
    SafeWriteLn;
    RunTests(TTest
      .Configure
      .Verbose
      .RegisterFixtures([
        TDextKeyedDiTests
      ]));
  except
    on E: Exception do
    begin
      SafeWriteLn('FATAL ERROR: ' + E.ClassName + ': ' + E.Message);
      ExitCode := 1;
    end;
  end;
end.
