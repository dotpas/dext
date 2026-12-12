program Dext.OpenAPI.ClientGen.UnitTests;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  Dext.Utils,
  Dext.Testing,
  Dext.OpenAPI.ClientGen.Tests in 'UnitTests\Dext.OpenAPI.ClientGen.Tests.pas';

begin
  SetConsoleCharSet();
  try
    SafeWriteLn;
    SafeWriteLn('Dext OpenAPI ClientGen Unit Tests');
    SafeWriteLn('=================================');
    SafeWriteLn;
    RunTests(TTest
      .Configure
      .Verbose
      .RegisterFixtures([
        TDextOpenAPIClientGenTests
      ]));
  except
    on E: Exception do
    begin
      SafeWriteLn('FATAL ERROR: ' + E.ClassName + ': ' + E.Message);
      ExitCode := 1;
    end;
  end;
end.
