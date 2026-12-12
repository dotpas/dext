program Dext.Search.Tests;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  Dext.Utils,
  Dext.Testing,
  Dext.Search.Core in '..\..\Sources\Search\Dext.Search.Core.pas',
  Dext.Search.Sqlite in '..\..\Sources\Search\Dext.Search.Sqlite.pas',
  Dext.Search.Extensions in '..\..\Sources\Search\Dext.Search.Extensions.pas',
  Dext.Search in '..\..\Sources\Search\Dext.Search.pas',
  Dext.Web.DataApi.Search in '..\..\Sources\Web\Dext.Web.DataApi.Search.pas',
  DextSearchTests in 'DextSearchTests.pas',
  DextDataApiSearchTests in 'DextDataApiSearchTests.pas';

begin
  SetConsoleCharSet();
  try
    SafeWriteLn;
    SafeWriteLn('Dext Search Unit Tests');
    SafeWriteLn('======================');
    SafeWriteLn;
    RunTests(TTest
      .Configure
      .Verbose
      .RegisterFixtures([
        TDextSearchTests,
        TDextDataApiSearchTests
      ]));
  except
    on E: Exception do
    begin
      SafeWriteLn('FATAL ERROR: ' + E.ClassName + ': ' + E.Message);
      ExitCode := 1;
    end;
  end;
end.
