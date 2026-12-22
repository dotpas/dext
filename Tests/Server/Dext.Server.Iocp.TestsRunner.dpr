program Dext.Server.Iocp.TestsRunner;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  Dext.Testing,
  Dext.Testing.Runner,
  Dext.Testing.Attributes,
  Dext.Testing.Fluent,
  Dext.Utils,
  Dext.Server.Iocp.Tests in 'Dext.Server.Iocp.Tests.pas',
  DextHttpSimdTests in 'DextHttpSimdTests.pas';

begin
  SetConsoleCharSet;
  try
    RunTests(ConfigureTests
      .Verbose
      .RegisterFixtures([
        TDextIocpParserTests,
        TDextIocpEngineTests,
        TDextIocpTimeoutTests,
        TDextHttpSimdTests
      ]));
  except
    on error: Exception do
    begin
      SafeWriteLn('FATAL ERROR: ' + error.ClassName + ': ' + error.Message);
      ExitCode := 1;
    end;
  end;
end.
