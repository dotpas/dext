program DextCloudSigV4Tests;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  Dext.Testing,
  Dext.Testing.Fluent,
  Dext.Cloud.Aws.SigV4 in '..\..\Sources\Cloud\Dext.Cloud.Aws.SigV4.pas',
  Dext.Cloud.Azure.SharedKey in '..\..\Sources\Cloud\Dext.Cloud.Azure.SharedKey.pas',
  Dext.Cloud.Storage in '..\..\Sources\Cloud\Dext.Cloud.Storage.pas',
  Dext.Cloud.Storage.S3 in '..\..\Sources\Cloud\Dext.Cloud.Storage.S3.pas',
  Dext.Cloud.Storage.Azure in '..\..\Sources\Cloud\Dext.Cloud.Storage.Azure.pas',
  Dext.Cloud.SigV4.Tests in 'Dext.Cloud.SigV4.Tests.pas';

begin
  ReportMemoryLeaksOnShutdown := True;
  try
    RunTests(ConfigureTests
      .Verbose
      .RegisterFixtures([
        TDextAwsSigV4Tests,
        TDextS3ConfigTests,
        TDextS3MultipartTests,
        TDextAzureSharedKeyTests
      ])
    );
  except
    on E: Exception do
      Writeln(E.ClassName, ': ', E.Message);
  end;
end.
