program DextObservabilityHubTests;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  Dext.Testing,
  Dext.Testing.Fluent,
  Dext.Logging.Observability.Hub in '..\..\Sources\Core\Dext.Logging.Observability.Hub.pas',
  Dext.Logging.Tracing.Attributes in '..\..\Sources\Core\Base\Dext.Logging.Tracing.Attributes.pas',
  Dext.Logging.Tracing.Interceptor in '..\..\Sources\Core\Base\Dext.Logging.Tracing.Interceptor.pas',
  Dext.Web.Observability.Copy in '..\..\Sources\Web\Dext.Web.Observability.Copy.pas',
  Dext.Web.Observability.HubAssets in '..\..\Sources\Web\Dext.Web.Observability.HubAssets.pas',
  Dext.Web.Observability.Tests in 'Dext.Web.Observability.Tests.pas',
  Dext.Logging.Tracing.Interceptor.Tests in 'Dext.Logging.Tracing.Interceptor.Tests.pas';

begin
  ReportMemoryLeaksOnShutdown := True;
  try
    RunTests(ConfigureTests
      .Verbose
      .RegisterFixtures([
        TDextObservabilityHubTests,
        TDextTraceInterceptorTests
      ])
    );
  except
    on E: Exception do
      Writeln(E.ClassName, ': ', E.Message);
  end;
end.
