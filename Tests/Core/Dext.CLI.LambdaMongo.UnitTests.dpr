program Dext_CLI_LambdaMongo_UnitTests;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  Dext.Utils,
  Dext.Testing,
  Dext.CLI.LambdaMongo.Tests in 'UnitTests\Dext.CLI.LambdaMongo.Tests.pas';

begin
  SetConsoleCharSet();
  try
    SafeWriteLn;
    SafeWriteLn('Dext CLI Lambda / Mongo Unit Tests');
    SafeWriteLn('==================================');
    SafeWriteLn;
    RunTests(TTest
      .Configure
      .Verbose
      .RegisterFixtures([
        TDextCLILambdaMongoTests
      ]));
  except
    on E: Exception do
    begin
      SafeWriteLn('FATAL ERROR: ' + E.ClassName + ': ' + E.Message);
      ExitCode := 1;
    end;
  end;
end.
