unit Dext.Web.DotNetGap.Tests;

interface

uses
  Dext.Testing.Attributes;

type
  [TestFixture('Dext .NET gap parity')]
  TDotNetGapTests = class
  public
    [Test]
    procedure SocketTimeouts_ZeroUsesKestrelDefaults;
    [Test]
    procedure SocketTimeouts_NegativeDisablesChecks;
    [Test]
    procedure SocketTimeouts_SlowHeaderExpires;
    [Test]
    procedure SocketTimeouts_SlowBodyExpires;
    [Test]
    procedure SocketTimeouts_PiecemealBodyKeepsStart;
    [Test]
    procedure SocketTimeouts_DisabledHeaderWaitStaysOpen;
    [Test]
    procedure Jwt_Rs256PemAndJwk_RoundTrip;
    [Test]
    procedure Jwt_Es256PemAndJwk_RoundTrip;
    [Test]
    procedure Jwt_Ps256Pem_RoundTrip;
    [Test]
    procedure Jwt_PinnedAlgorithm_RejectsOtherAlg;
  end;

implementation

uses
  System.SysUtils,
  {$IFDEF MSWINDOWS}
  Winapi.Windows,
  {$ENDIF}
  Dext.Assertions,
  Dext.Auth.JWT,
  Dext.Server.Engine.Types,
  Dext.Server.RequestTimeouts;

const
  RsaPrivatePem =
    '-----BEGIN PRIVATE KEY-----'#10 +
    'MIIEvQIBADANBgkqhkiG9w0BAQEFAASCBKcwggSjAgEAAoIBAQDnQp4lXva6A4Q5'#10 +
    'Z1VFz+uY1YCuIsOGkECFN53idqmaQEUfq/rJVHZX2Xtpb5FLaaclDhQL6l/zePmF'#10 +
    'aUPv+xQo1e+gmc6I/Qz6GeqWu7MolGz3rfvwuO18ZhpM5KTQkWNqFDbuOhsrPQUU'#10 +
    'kS98Oii69YfI09hk1p9U7LwnIkld3MM6AcqkAA68iwVkljIVmSSWtQK1IGGYm5VX'#10 +
    'BK7fP7Ts31yj8oOdGYOEjdoMInMWPB9svjOpzzb6Kd1MHRUs+XSwnv4mZDtz2Law'#10 +
    'UD5pGWquStEAqD6ibK5okG3yF4d8N17cs3lyUqcxpl4Bp4foAD66ESTUkiGhbjDO'#10 +
    'TH27ioV1AgMBAAECggEAMp708hY26KHDbDNPyZ/JIOO/Lp7icM6bqO1zLHKwDlk6'#10 +
    'KEQjebV40CMFbh9jTQAb+7L4tWEAztEwwUC5A8tQbt3hfaSdPoQxtn88x/DfNydC'#10 +
    'MPcPGnLIXT4WTLWR1Cu2+K3jFkN21gCd35ImNEmgx8feCJpCmFQYfWTyjJhnOdmi'#10 +
    'BFrluKvYpYc9s+3Jfeac3iEh/aHZE+XCZfO+J+IIzsuTdpYEP4MfZqOMPTq5yc6O'#10 +
    'ksbXBoiRRv4R/d1DazXLnZyJfqoovKolmKww/XoIhJ+9ZGOvuJWVUpru4E/RVsOR'#10 +
    '8dGf/fPs7TicQY6U1Tj4z24IVRFenF3ekD/f7wVdMQKBgQD2o4JbrcKRVFVifCbK'#10 +
    'aLCiCzkVou1JaGkcXQlGcz7qSUq98uBFReMMkBrm6qbn+ZXyHCvIjzOth85nj5bz'#10 +
    'pSbzEOq8vt+Q34Yd/J20GsrIMBEIw8eEbD+LMq0lLlcp9BZsqHwNNIqt+gGL2V8D'#10 +
    'b7YgmggK/ZfJdIN0lFP42eJmuQKBgQDwCa6SC2dOANMd/jTmiNBw1D1Lt8oGxFDy'#10 +
    'dGhHvq+cHECuCSf218gaEwKSLmBfo9/xxtx2TduPc1mz0kpqXd+ANznaQTy+FmPr'#10 +
    'bViWiS2u9tHcFFmHf9PSyYbIiqtyrU+gMFoLzckQcL+JKHk6bJq04A3Q/AVsViGM'#10 +
    'Y9P8hvq2nQKBgAJ+vvfcdyZvOvnnFaFgk8Df6jDs2AexFbcivdBHpDBMk4P+bARn'#10 +
    'Y5eh8ZO6dfvMy5aKcGrz/+rWf+EOU9GdLxqwZh+IssxNZpbxEktbJggGbHWxPVh6'#10 +
    'm931okjJAjq7bGqm/bJIgMqnx9I5Xbu0KpyD0mcCD8IK+rV4Nq1CzwaJAoGAEGTY'#10 +
    '42ib+Zvcz2OZQVV+xvX36b/3sFagIK8KoDvJyqOzVy+Q5y79n6pEtq8sLdwHY3/t'#10 +
    'drcCk92Q9tMZ+gHHTf53mQxzlZf54w5oyn87+4Mn+hv5sWNtmCvjZLbz1rU3hv1G'#10 +
    'aR/454KL0lZNUUwxlMDosKlFxYxsZiY7SDf/z5ECgYEAtNg1b3ZIH1AGM260+n19'#10 +
    'd1pNLVATaUPZ4GuzrmKHzQJBhwCslcWKdF4XTt9kzlEyDUhu6C8wt+ZWQRZpDMN+'#10 +
    '8KFm9AfQKvatMmMayi9kfGbgXKlcGNBkNFp6ldqkQbGbLNMCqPhAfZFQVs/HEbFm'#10 +
    '7b2b593mx134qMiH77Eewz4='#10 +
    '-----END PRIVATE KEY-----'#10;

  RsaPublicPem =
    '-----BEGIN PUBLIC KEY-----'#10 +
    'MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEA50KeJV72ugOEOWdVRc/r'#10 +
    'mNWAriLDhpBAhTed4napmkBFH6v6yVR2V9l7aW+RS2mnJQ4UC+pf83j5hWlD7/sU'#10 +
    'KNXvoJnOiP0M+hnqlruzKJRs96378LjtfGYaTOSk0JFjahQ27jobKz0FFJEvfDoo'#10 +
    'uvWHyNPYZNafVOy8JyJJXdzDOgHKpAAOvIsFZJYyFZkklrUCtSBhmJuVVwSu3z+0'#10 +
    '7N9co/KDnRmDhI3aDCJzFjwfbL4zqc82+indTB0VLPl0sJ7+JmQ7c9i2sFA+aRlq'#10 +
    'rkrRAKg+omyuaJBt8heHfDde3LN5clKnMaZeAaeH6AA+uhEk1JIhoW4wzkx9u4qF'#10 +
    'dQIDAQAB'#10 +
    '-----END PUBLIC KEY-----'#10;

  EcPrivatePem =
    '-----BEGIN EC PRIVATE KEY-----'#10 +
    'MHcCAQEEIJZp36UIF9+q0F67g1jPVRSAmkFhPbDhRyAr+Cbia3froAoGCCqGSM49'#10 +
    'AwEHoUQDQgAENa2N8nhGcjei+ezNBLuTIiKfom4nGZn59MXm4K6g8HXucaJYL1a3'#10 +
    'HzMUWYrv1DYdBdL204EeAYSOfk5E8Xl26A=='#10 +
    '-----END EC PRIVATE KEY-----'#10;

  EcPublicPem =
    '-----BEGIN PUBLIC KEY-----'#10 +
    'MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAENa2N8nhGcjei+ezNBLuTIiKfom4n'#10 +
    'GZn59MXm4K6g8HXucaJYL1a3HzMUWYrv1DYdBdL204EeAYSOfk5E8Xl26A=='#10 +
    '-----END PUBLIC KEY-----'#10;

  RsaJwk = '{"kty":"RSA","n":"50KeJV72ugOEOWdVRc_rmNWAriLDhpBAhTed4napmkBFH6v6yVR2V9l7aW-RS2mnJQ4UC-pf83j5hWlD7_sUKNXvoJnOiP0M-hnqlruzKJRs96378LjtfGYaTOSk0JFjahQ27jobKz0FFJEvfDoouvWHyNPYZNafVOy8JyJJXdzDOgHKpAAOvIsFZJYyFZkklrUCtSBhmJuVVwSu3z-07N9co_KDnRmDhI3aDCJzFjwfbL4zqc82-indTB0VLPl0sJ7-JmQ7c9i2sFA-aRlqrkrRAKg-omyuaJBt8heHfDde3LN5clKnMaZeAaeH6AA-uhEk1JIhoW4wzkx9u4qFdQ","e":"AQAB"}';
  EcJwk = '{"kty":"EC","crv":"P-256","x":"Na2N8nhGcjei-ezNBLuTIiKfom4nGZn59MXm4K6g8HU","y":"7nGiWC9Wtx8zFFmK79Q2HQXS9tOBHgGEjn5ORPF5dug"}';

procedure EnsureLibCrypto;
{$IFDEF MSWINDOWS}
var
  Dir: string;
{$ENDIF}
begin
  {$IFDEF MSWINDOWS}
  Dir := 'C:\dev\Dext\Libs\OpenSSL\openssl-3.0.21-Windows-x86';
  if DirectoryExists(Dir) then
    SetDllDirectory(PChar(Dir));
  {$ENDIF}
end;

function SignAndVerify(const AAlg, APrivatePem, APublicKey: string): Boolean;
var
  Issuer, Verifier: IJwtTokenHandler;
  Options: TJwtOptions;
  Token: string;
begin
  EnsureLibCrypto;
  Options := TJwtOptions.Create;
  Options.Algorithm := AAlg;
  Options.PrivateKey := APrivatePem;
  Options.PublicKey := APublicKey;
  Issuer := TJwtTokenHandler.Create(Options);
  Token := Issuer.GenerateToken([TClaim.Create('sub', 'gap')]);
  Verifier := TJwtTokenHandler.Create(Options);
  Result := Verifier.ValidateToken(Token).IsValid;
end;

procedure TDotNetGapTests.SocketTimeouts_ZeroUsesKestrelDefaults;
var
  Options: TServerEngineOptions;
begin
  Options := TServerEngineOptions.Default;
  Should(Options.HeaderWaitTimeoutSec).Be(0);
  Should(Options.EntityBodyTimeoutSec).Be(0);
  Should(SocketHeaderWaitSec(Options)).Be(30);
  Should(SocketEntityBodySec(Options)).Be(0);
  Should(SocketMinBodyDataRate(Options)).Be(240);
  Should(SocketBodyGraceSec(Options)).Be(5);
end;

procedure TDotNetGapTests.SocketTimeouts_NegativeDisablesChecks;
var
  Options: TServerEngineOptions;
begin
  Options := TServerEngineOptions.Default.WithSocketRequestTimeouts(-1, 0, -1, 0);
  Should(SocketHeaderWaitSec(Options)).Be(0);
  Should(SocketMinBodyDataRate(Options)).Be(0);
end;

procedure TDotNetGapTests.SocketTimeouts_SlowHeaderExpires;
var
  Options: TServerEngineOptions;
  Clock: TDextRequestClock;
begin
  Options := TServerEngineOptions.Default.WithSocketRequestTimeouts(1, 0, 240, 5);
  Clock.Reset;
  Clock.NoteHeadersStarted(1000);
  Should(SocketRequestExpired(Clock, Options, 1999)).BeFalse;
  Should(SocketRequestExpired(Clock, Options, 2000)).BeTrue;
end;

procedure TDotNetGapTests.SocketTimeouts_SlowBodyExpires;
var
  Options: TServerEngineOptions;
  Clock: TDextRequestClock;
begin
  Options := TServerEngineOptions.Default.WithSocketRequestTimeouts(30, 2, -1, 5);
  Clock.Reset;
  Clock.NoteHeadersDone(1000, 1);
  Should(SocketRequestExpired(Clock, Options, 2999)).BeFalse;
  Should(SocketRequestExpired(Clock, Options, 3000)).BeTrue;
end;

procedure TDotNetGapTests.SocketTimeouts_PiecemealBodyKeepsStart;
var
  Options: TServerEngineOptions;
  Clock: TDextRequestClock;
begin
  // Default rate is 240 B/s after 5 s of grace. Pieces arrive every 2 s.
  Options := TServerEngineOptions.Default;
  Clock.Reset;
  Clock.NoteHeadersStarted(1000);
  Clock.NoteHeadersDone(1000, 1);
  Clock.NoteHeadersDone(3000, 2);
  Clock.NoteBodyBytes(3);
  Clock.NoteHeadersDone(5000, 4);
  Should(Clock.BodyStartedTick = 1000).BeTrue;
  Should(Clock.BodyBytes = 4).BeTrue;
  // Grace ends at 6000. One second later the 240 B/s floor is 240 bytes.
  Should(SocketRequestExpired(Clock, Options, 6000)).BeFalse;
  Should(SocketRequestExpired(Clock, Options, 7000)).BeTrue;
end;

procedure TDotNetGapTests.SocketTimeouts_DisabledHeaderWaitStaysOpen;
var
  Options: TServerEngineOptions;
  Clock: TDextRequestClock;
begin
  Options := TServerEngineOptions.Default.WithSocketRequestTimeouts(-1, 0, -1, 0);
  Clock.Reset;
  Clock.NoteHeadersStarted(1000);
  Should(SocketRequestExpired(Clock, Options, 1000 + 60000)).BeFalse;
end;

procedure TDotNetGapTests.Jwt_Rs256PemAndJwk_RoundTrip;
begin
  Should(SignAndVerify('RS256', RsaPrivatePem, RsaPublicPem)).BeTrue;
  Should(SignAndVerify('RS256', RsaPrivatePem, RsaJwk)).BeTrue;
end;

procedure TDotNetGapTests.Jwt_Es256PemAndJwk_RoundTrip;
begin
  Should(SignAndVerify('ES256', EcPrivatePem, EcPublicPem)).BeTrue;
  Should(SignAndVerify('ES256', EcPrivatePem, EcJwk)).BeTrue;
end;

procedure TDotNetGapTests.Jwt_Ps256Pem_RoundTrip;
begin
  Should(SignAndVerify('PS256', RsaPrivatePem, RsaPublicPem)).BeTrue;
  Should(SignAndVerify('PS256', RsaPrivatePem, RsaJwk)).BeTrue;
end;

procedure TDotNetGapTests.Jwt_PinnedAlgorithm_RejectsOtherAlg;
var
  Issuer, Verifier: IJwtTokenHandler;
  Options, Other: TJwtOptions;
  Token: string;
begin
  EnsureLibCrypto;
  Options := TJwtOptions.Create;
  Options.Algorithm := 'ES256';
  Options.PrivateKey := EcPrivatePem;
  Options.PublicKey := EcPublicPem;
  Issuer := TJwtTokenHandler.Create(Options);
  Token := Issuer.GenerateToken([TClaim.Create('sub', 'gap')]);
  Other := Options;
  Other.Algorithm := 'RS256';
  Other.PublicKey := RsaPublicPem;
  Verifier := TJwtTokenHandler.Create(Other);
  Should(Verifier.ValidateToken(Token).IsValid).BeFalse;
end;

end.
