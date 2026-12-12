program Dext.AzureAspire.Tests;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  Dext.Utils,
  Dext.Testing,
  Dext.AzureFunctions.Handler in '..\..\Sources\AzureFunctions\Dext.AzureFunctions.Handler.pas',
  Dext.AzureFunctions in '..\..\Sources\AzureFunctions\Dext.AzureFunctions.pas',
  Dext.Aspire.AppHost in '..\..\Sources\Aspire\Dext.Aspire.AppHost.pas',
  Dext.Aspire.Runtime in '..\..\Sources\Aspire\Dext.Aspire.Runtime.pas',
  Dext.Aspire in '..\..\Sources\Aspire\Dext.Aspire.pas',
  DextAzureAspireTests in 'DextAzureAspireTests.pas';

begin
  SetConsoleCharSet();
  try
    SafeWriteLn;
    SafeWriteLn('Dext Azure Functions + Aspire Unit Tests');
    SafeWriteLn('========================================');
    SafeWriteLn;
    RunTests(TTest
      .Configure
      .Verbose
      .RegisterFixtures([
        TDextAzureAspireTests
      ]));
  except
    on E: Exception do
    begin
      SafeWriteLn('FATAL ERROR: ' + E.ClassName + ': ' + E.Message);
      ExitCode := 1;
    end;
  end;
end.
