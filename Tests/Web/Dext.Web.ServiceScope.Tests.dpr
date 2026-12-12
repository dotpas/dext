program DextWebServiceScopeTests;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  Dext.Utils,
  Dext.Testing,
  Dext.Web.ServiceScope in '..\..\Sources\Web\Dext.Web.ServiceScope.pas',
  Dext.DI.Middleware in '..\..\Sources\Web\Dext.DI.Middleware.pas',
  Dext.Web.Mocks in '..\Common\Dext.Web.Mocks.pas',
  DextServiceScopeTests in 'DextServiceScopeTests.pas';

begin
  SetConsoleCharSet();
  try
    SafeWriteLn;
    SafeWriteLn('Dext Web ServiceScope Unit Tests');
    SafeWriteLn('================================');
    SafeWriteLn;
    RunTests(TTest
      .Configure
      .Verbose
      .RegisterFixtures([
        TDextServiceScopeTests
      ]));
  except
    on E: Exception do
    begin
      SafeWriteLn('FATAL ERROR: ' + E.ClassName + ': ' + E.Message);
      ExitCode := 1;
    end;
  end;
end.
