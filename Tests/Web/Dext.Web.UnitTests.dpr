program Dext.Web.UnitTests;

{$OVERFLOWCHECKS OFF}
{$RANGECHECKS OFF}

{$APPTYPE CONSOLE}

{$R *.res}

uses
  Dext.MM,
  System.SysUtils,
  Dext.Testing.Runner,
  Dext.Testing.Attributes,
  Dext.Testing.Fluent,
  Dext.Testing,
  Dext.Utils,
  Dext.Web.DataApi.Resolver.Tests in 'Dext.Web.DataApi.Resolver.Tests.pas',
  Dext.Web.DataApi.Tests in 'Dext.Web.DataApi.Tests.pas',
  Dext.Web.Json.Tests in 'Dext.Web.Json.Tests.pas',
  Dext.Web.Binding.Tests in 'Dext.Web.Binding.Tests.pas',
  Dext.Web.RecordBinding.Tests in 'Dext.Web.RecordBinding.Tests.pas',
  Dext.Web.Routing.Versioning.Tests in 'Dext.Web.Routing.Versioning.Tests.pas',
  Dext.Web.JsonIgnoreBinding.Tests in 'Dext.Web.JsonIgnoreBinding.Tests.pas',
  Dext.Dashboard.Security in '..\..\Sources\Dashboard\Dext.Dashboard.Security.pas',
  Dext.Dashboard.Security.Tests in 'Dext.Dashboard.Security.Tests.pas',
  Dext.Web.Features.Tests in 'Dext.Web.Features.Tests.pas',
  Dext.Web.DataApi.Utils.Tests in 'Dext.Web.DataApi.Utils.Tests.pas',
  Dext.Web.Hosting.Tests in 'Dext.Web.Hosting.Tests.pas',
  Dext.Web.Lifecycle.Tests in 'Dext.Web.Lifecycle.Tests.pas',
  Dext.Web.Htmx.Tests in 'Dext.Web.Htmx.Tests.pas',
  Dext.Web.EntityDataSetStore.Tests in 'Dext.Web.EntityDataSetStore.Tests.pas',
  Dext.Logging.Sinks.APM.Tests in 'Dext.Logging.Sinks.APM.Tests.pas',
  Dext.WebSocket.Tests in 'Dext.WebSocket.Tests.pas',
  Dext.Server.HttpSys.SslBinding.Tests in 'Dext.Server.HttpSys.SslBinding.Tests.pas',
  Dext.Web.PathBase.Tests in 'Dext.Web.PathBase.Tests.pas',
  Dext.Web.StaticFiles.Security.Tests in 'Dext.Web.StaticFiles.Security.Tests.pas',
  Dext.Server.HttpSys.Address.Tests in 'Dext.Server.HttpSys.Address.Tests.pas',
  Dext.Server.HttpSys.ResponseReuse.Tests in 'Dext.Server.HttpSys.ResponseReuse.Tests.pas',
  Dext.Server.Native.Request.Tests in 'Dext.Server.Native.Request.Tests.pas',
  Dext.Server.HttpSys.LargeBody.Tests in 'Dext.Server.HttpSys.LargeBody.Tests.pas',
  Dext.Server.HttpSys.Receives.Tests in 'Dext.Server.HttpSys.Receives.Tests.pas',
  Dext.Web.HandlerExceptions.Tests in 'Dext.Web.HandlerExceptions.Tests.pas',
  Dext.Web.Mocks in '..\Common\Dext.Web.Mocks.pas',
  Test_Dext.Http2.Connection in 'Test_Dext.Http2.Connection.pas',
  Test_Dext.Http2.Framing in 'Test_Dext.Http2.Framing.pas',
  Test_Dext.Http2.Hpack in 'Test_Dext.Http2.Hpack.pas',
  Test_Dext.Http2.Stream in 'Test_Dext.Http2.Stream.pas',
  Dext.Testing.WebApplicationFactory in '..\..\Sources\Testing\Dext.Testing.WebApplicationFactory.pas',
  Dext.Testing.WebApplicationFactory.Tests in '..\Testing\Dext.Testing.WebApplicationFactory.Tests.pas',
  Dext.Web.Validation.Tests in 'Dext.Web.Validation.Tests.pas',
  Dext.Web.S68.Tests in 'Dext.Web.S68.Tests.pas',
  Dext.Web.NewFeatures.Tests in 'Dext.Web.NewFeatures.Tests.pas',
  Dext.Web.Idempotency.Tests in 'Dext.Web.Idempotency.Tests.pas',
  Dext.RateLimiting.Tests in 'Dext.RateLimiting.Tests.pas',
  Dext.Web.MapPatch.Tests in 'Dext.Web.MapPatch.Tests.pas',
  Dext.Security.Csprng in '..\..\Sources\Core\Dext.Security.Csprng.pas',
  Dext.Http.Safety in '..\..\Sources\Core\Dext.Http.Safety.pas',
  Dext.Web.Gateway in '..\..\Sources\Web\Dext.Web.Gateway.pas',
  Dext.Web in '..\..\Sources\Web\Dext.Web.pas',
  Dext.Web.SecurityHardening.Tests in 'Dext.Web.SecurityHardening.Tests.pas',
  Dext.Identity.Provider in '..\..\Sources\Web\Dext.Identity.Provider.pas',
  Dext.Identity.Provider.Tests in 'Dext.Identity.Provider.Tests.pas',
  Dext.Identity.OAuth in '..\..\Sources\Web\Dext.Identity.OAuth.pas',
  Dext.Identity.OAuth.Tests in 'Dext.Identity.OAuth.Tests.pas',
  Dext.Net.Security in '..\..\Sources\Net\Dext.Net.Security.pas',
  Dext.Net.Security.OpenSSL in '..\..\Sources\Net\Dext.Net.Security.OpenSSL.pas',
  Dext.Net.Security.TestCerts in '..\Net\Dext.Net.Security.TestCerts.pas',
  Dext.Identity.TlsClose.Tests in 'Dext.Identity.TlsClose.Tests.pas',
  Dext.Server.BlockingWait in '..\..\Sources\Server\Dext.Server.BlockingWait.pas',
  Dext.Server.BlockingWait.Tests in 'Dext.Server.BlockingWait.Tests.pas',
  Dext.Web.DotNetGap.Tests in 'Dext.Web.DotNetGap.Tests.pas',
  Dext.Server.ResponseHeaders in '..\..\Sources\Server\Dext.Server.ResponseHeaders.pas',
  Dext.Server.ResponseHeaders.Tests in 'Dext.Server.ResponseHeaders.Tests.pas',
  Dext.Web.MapControllersExplicit.Tests in 'Dext.Web.MapControllersExplicit.Tests.pas';

begin
  SetConsoleCharSet();
  try
    SafeWriteLn;
    SafeWriteLn('?? Dext Web Unit Tests');
    SafeWriteLn('======================');
    SafeWriteLn;

    RunTests(TTest
      .Configure
      .Verbose
      .RegisterFixtures([
        TWebBindingTests,
        TRecordBindingTests,
        TApiVersionRoutingTests,
        TJsonIgnoreBindingTests,
        TDashboardSecurityTests,
        TEntityIdResolverTests,
        TJsonNullableTests,
        TWebFeaturesTests,
        TDataApiNamingTests,
        TWebHostingTests,
        TWebApplicationLifecycleTests,
        TDataApiConventionTests,
        TDataApiSerializationTests,
        THtmxResponseTests,
        TEntityDataSetStoreTests,
        TEntityDataSetStoreTypesTests,
        TEntityDataSetStoreRequiredTests,
        TAPMSinksTests,
        TWebSocketTests,
        THttpSysSslBindingTests,
        TPathBaseTests,
        TStaticFilesSecurityTests,
        THttpSysAddressTests,
        THttpSysResponseReuseTests,
        TNativeRequestTests,
        THttpSysLargeBodyTests,
        THttpSysReceivesTests,
        THandlerExceptionsTests,
        TDextNewFeaturesTests,
        TDextIdempotencyTests,
        TRateLimitersTests,
        TWebApplicationFactoryTests,
        TWebValidationTests,
        TS68FrameworkGapTests,
        TMapPatchTests,
        TSecurityHardeningTests,
        TIdentityProviderTests,
        TIdentityOAuthTests,
        TIdentityTlsCloseTests,
        TBlockingWaitTests,
        TDotNetGapTests,
        TResponseHeaderBoundTests,
        TMapControllersExplicitTests,
        // HTTP/2 and HPACK Tests
        THpackStaticTableTests,
        THpackDynTableTests,
        THpackHuffmanTests,
        THpackDecoderTests,
        THpackEncoderTests,
        TFrameReadTests,
        TFrameSettingsTests,
        TFramePingTests,
        TFrameControlTests,
        TFrameDataHeadersTests,
        TStreamStateTests,
        TStreamAccumulationTests,
        TStreamFlowControlTests,
        TStreamMapTests,
        TConnectionPrefaceTests,
        TConnectionSettingsTests,
        TConnectionPingTests,
        TConnectionRequestTests
      ]));
  except
    on E: Exception do
    begin
      SafeWriteLn('FATAL ERROR: ' + E.ClassName + ': ' + E.Message);
      ExitCode := 1;
    end;
  end;
end.
