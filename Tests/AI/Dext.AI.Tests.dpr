program Dext.AI.Tests;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  Dext.Utils,
  Dext.Testing,
  DextAITests in 'DextAITests.pas',
  DextRagTests in 'DextRagTests.pas';

begin
  SetConsoleCharSet();
  try
    SafeWriteLn;
    SafeWriteLn('Dext AI AddDextAI / Streaming / RAG Unit Tests');
    SafeWriteLn('==============================================');
    SafeWriteLn;
    RunTests(TTest
      .Configure
      .Verbose
      .RegisterFixtures([
        TDextAITests,
        TDextRagTests
      ]));
  except
    on E: Exception do
    begin
      SafeWriteLn('FATAL ERROR: ' + E.ClassName + ': ' + E.Message);
      ExitCode := 1;
    end;
  end;
end.
