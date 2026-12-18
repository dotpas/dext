program Dext.Testing.Design.AST.UnitTests;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  Dext.Utils,
  Dext.Testing,
  Dext.Testing.Design.AST.Tests in 'UnitTests\Dext.Testing.Design.AST.Tests.pas',
  Dext.Testing.Design.LlvmResolve.Tests in 'UnitTests\Dext.Testing.Design.LlvmResolve.Tests.pas',
  Dext.Testing.Design.CoverageFormat.Tests in 'UnitTests\Dext.Testing.Design.CoverageFormat.Tests.pas',
  Dext.Testing.Design.LlvmCovFilter.Tests in 'UnitTests\Dext.Testing.Design.LlvmCovFilter.Tests.pas';

begin
  SetConsoleCharSet();
  try
    SafeWriteLn;
    SafeWriteLn('Dext Testing Design AST / LLVM Unit Tests');
    SafeWriteLn('==========================================');
    SafeWriteLn;
    RunTests(TTest
      .Configure
      .Verbose
      .RegisterFixtures([
        TDextTestingDesignASTTests,
        TDextLlvmResolveTests,
        TCoverageFormatTests,
        TLlvmCovFilterTests
      ]));
  except
    on E: Exception do
    begin
      SafeWriteLn('FATAL ERROR: ' + E.ClassName + ': ' + E.Message);
      ExitCode := 1;
    end;
  end;
end.
