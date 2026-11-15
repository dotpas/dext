program DextObservabilityHubTests;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  Dext.Testing,
  Dext.Testing.Fluent,
  Dext.Logging.Observability.Hub in '..\..\Sources\Core\Dext.Logging.Observability.Hub.pas',
  Dext.Web.Observability.Tests in 'Dext.Web.Observability.Tests.pas';

begin
  ReportMemoryLeaksOnShutdown := True;
  try
    RunTests(ConfigureTests
      .Verbose
      .RegisterFixtures([
        TDextObservabilityHubTests
      ])
    );
  except
    on E: Exception do
      Writeln(E.ClassName, ': ', E.Message);
  end;
end.
