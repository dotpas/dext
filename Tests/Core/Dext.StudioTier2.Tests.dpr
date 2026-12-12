program Dext.StudioTier2.Tests;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  Dext.Utils,
  Dext.Testing,
  Dext.Studio.Schema in '..\..\Sources\Studio\Dext.Studio.Schema.pas',
  Dext.Audit in '..\..\Sources\Core\Dext.Audit.pas',
  Dext.Sagas in '..\..\Sources\Core\Dext.Sagas.pas',
  Dext.Notifier in '..\..\Sources\Core\Dext.Notifier.pas',
  Dext.Sbom in '..\..\Sources\Core\Dext.Sbom.pas',
  DextStudioTier2Tests in 'UnitTests\DextStudioTier2Tests.pas';

begin
  SetConsoleCharSet();
  try
    SafeWriteLn;
    SafeWriteLn('Dext Studio + Tier2 MVP Unit Tests');
    SafeWriteLn('==================================');
    SafeWriteLn;
    RunTests(TTest
      .Configure
      .Verbose
      .RegisterFixtures([
        TDextStudioTier2Tests
      ]));
  except
    on E: Exception do
    begin
      SafeWriteLn('FATAL ERROR: ' + E.ClassName + ': ' + E.Message);
      ExitCode := 1;
    end;
  end;
end.
