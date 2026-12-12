program Dext.Secrets.UnitTests;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  Dext.Utils,
  Dext.Testing.Runner,
  Dext.Testing.Attributes,
  Dext.Testing.Fluent,
  Dext.Testing,
  Dext.Secrets.Tests in 'Dext.Secrets.Tests.pas';

begin
  SetConsoleCharSet();
  try
    SafeWriteLn;
    SafeWriteLn('Dext Secrets Unit Tests (S95)');
    SafeWriteLn('=============================');
    SafeWriteLn;

    RunTests(ConfigureTests
      .Verbose
      .RegisterFixtures([
        TMemorySecretStoreTests,
        TWindowsCredentialSecretStoreTests,
        TSecretStoreConfigurationTests,
        TDextDpapiTests
      ]));
  except
    on E: Exception do
    begin
      SafeWriteLn('FATAL: ' + E.ClassName + ': ' + E.Message);
      ExitCode := 1;
    end;
  end;
end.
