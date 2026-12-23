{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{           Licensed under the Apache License, Version 2.0 (the "License"); }
{           you may not use this file except in compliance with the License.}
{           You may obtain a copy of the License at                         }
{                                                                           }
{               http://www.apache.org/licenses/LICENSE-2.0                  }
{                                                                           }
{           Unless required by applicable law or agreed to in writing,      }
{           software distributed under the License is distributed on an     }
{           "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND,    }
{           either express or implied. See the License for the specific     }
{           language governing permissions and limitations under the        }
{           License.                                                        }
{                                                                           }
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-12-22                                                      }
{                                                                           }
{  Authorization-code checks: discovery, PKCE, exact redirect, refresh,     }
{  and the login form post.                                                 }
{                                                                           }
{***************************************************************************}
unit Dext.Identity.OAuth.Tests;

interface

uses
  Dext.Testing.Attributes;

type
  /// <summary>OAuth authorization-code server on the in-process test host.</summary>
  [TestFixture('Dext identity OAuth')]
  TIdentityOAuthTests = class
  public
    [Test]
    procedure PkceS256_MatchesRfc7636;
    [Test]
    procedure Discovery_ListsCodePkceAndHs256;
    [Test]
    procedure Authorize_UnknownRedirect_DoesNotRedirect;
    [Test]
    procedure Authorize_Login_ExchangesCodeWithPkce;
    [Test]
    procedure Token_WrongVerifier_RejectsCode;
    [Test]
    procedure Token_Refresh_RotatesAndRejectsReuse;
    [Test]
    procedure LoginForm_WithoutAuthorize_ReturnsTokens;
    [Test]
    procedure TwoFactor_Authorize_WaitsForTotp;
    [Test]
    procedure Token_ClientCredentials_IssuesAccessToken;
    [Test]
    procedure Token_ClientCredentials_RejectsWrongSecret;
    [Test]
    procedure Introspect_ReportsActiveAndInactiveTokens;
    [Test]
    procedure Token_Refresh_RejectsOtherClient;
    [Test]
    procedure Introspect_ReturnsIssuingClient;
    [Test]
    procedure Token_QueryClientSecret_IsRejected;
    [Test]
    procedure Token_BusyLock_Returns503;
    [Test]
    procedure TwoFactor_WrongCode_KeepsTicket;
    [Test]
    procedure Introspect_Refresh_HidesOtherClient;
    [Test]
    procedure Login_BusyLock_Returns503;
    [Test]
    procedure Authorize_1900CharState_Redirects;
    [Test]
    procedure Authorize_OversizedState_Returns400;
    [Test]
    procedure Authorize_StateAbove4096_Returns400;
    [Test]
    procedure Authorize_OversizedParamAfterState_StillShowsLogin;
    [Test]
    procedure Login_PostState6000_Returns400;
    [Test]
    procedure Codes_Expired_AreDiscarded;
    [Test]
    procedure Codes_StillValid_AreKept;
  end;

implementation

uses
  System.SysUtils,
  System.Classes,
  System.IOUtils,
{$IFDEF POSIX}
  Posix.Base,
{$ENDIF}
  Dext.Assertions,
  Dext.Identity.OAuth,
  Dext.Identity.Provider,
  Dext.Testing.WebApplicationFactory,
  Dext.Web.WebApplication;

const
  Secret = 'idp-test-secret-key-32chars!!';
  RedirectUri = 'https://app.example/callback';
  Verifier = 'dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk';
  Challenge = 'E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM';

{$IFDEF POSIX}
const
  LockExclusive = 2;

function posix_flock(fd: Integer; operation: Integer): Integer; cdecl;
  external libc name 'flock';
{$ENDIF}

function AuthorizePath(const ARedirect: string): string;
begin
  Result := '/authorize?response_type=code&client_id=web&redirect_uri=' + ARedirect +
    '&scope=openid&state=xyz&code_challenge=' + Challenge +
    '&code_challenge_method=S256';
end;

function LoginBody(const ARedirect: string): string;
begin
  Result := 'email=ada@example.com&password=password-1&response_type=code&client_id=web' +
    '&redirect_uri=' + ARedirect + '&scope=openid&state=xyz&code_challenge=' + Challenge +
    '&code_challenge_method=S256';
end;

function QueryValue(const AUrl, AName: string): string;
var
  Marker: string;
  StartAt, EndAt: Integer;
begin
  Result := '';
  Marker := AName + '=';
  StartAt := Pos(Marker, AUrl);
  if StartAt = 0 then
    Exit;
  StartAt := StartAt + Length(Marker);
  EndAt := StartAt;
  while (EndAt <= Length(AUrl)) and (AUrl[EndAt] <> '&') do
    Inc(EndAt);
  Result := Copy(AUrl, StartAt, EndAt - StartAt);
end;

function JsonField(const AJson, AName: string): string;
var
  Marker: string;
  StartAt, EndAt: Integer;
begin
  Result := '';
  Marker := '"' + AName + '":"';
  StartAt := Pos(Marker, AJson);
  if StartAt = 0 then
    Exit;
  StartAt := StartAt + Length(Marker);
  EndAt := StartAt;
  while (EndAt <= Length(AJson)) and (AJson[EndAt] <> '"') do
    Inc(EndAt);
  Result := Copy(AJson, StartAt, EndAt - StartAt);
end;

procedure TIdentityOAuthTests.PkceS256_MatchesRfc7636;
begin
  Should(IdentityPkceS256(Verifier)).Be(Challenge);
end;

procedure TIdentityOAuthTests.Discovery_ListsCodePkceAndHs256;
var
  Idp: TIdentityProvider;
  Factory: TDextApplicationFactory<TObject>;
  Resp: IDextTestHttpResponse;
begin
  Idp := TIdentityProvider.Create(Secret);
  Factory := TDextApplicationFactory<TObject>.Create
    .WithConfigure(
      procedure(App: TWebApplication)
      var
        Server: TIdentityOAuthServer;
      begin
        Server := TIdentityOAuthServer.Create(Idp, 'http://localhost', Secret);
        Server.Map(App.Builder);
      end);
  try
    Resp := Factory.CreateClient.Get('/.well-known/openid-configuration');
    Should(Resp.StatusCode).Be(200);
    Should(Resp.Body).Contain('"authorization_endpoint":"http://localhost/authorize"');
    Should(Resp.Body).Contain('"token_endpoint":"http://localhost/token"');
    Should(Resp.Body).Contain('"S256"');
    Should(Resp.Body).Contain('"HS256"');
    Should(Resp.Body).Contain('authorization_code');
    Should(Resp.Body).Contain('refresh_token');
    Should(Resp.Body).Contain('client_credentials');
    Should(Resp.Body).Contain('/introspect');
  finally
    Factory.Free;
    Idp.Free;
  end;
end;

procedure TIdentityOAuthTests.Authorize_UnknownRedirect_DoesNotRedirect;
var
  Idp: TIdentityProvider;
  Factory: TDextApplicationFactory<TObject>;
  Resp: IDextTestHttpResponse;
begin
  Idp := TIdentityProvider.Create(Secret);
  Idp.RegisterClient('web', RedirectUri);
  Factory := TDextApplicationFactory<TObject>.Create
    .WithConfigure(
      procedure(App: TWebApplication)
      var
        Server: TIdentityOAuthServer;
      begin
        Server := TIdentityOAuthServer.Create(Idp, 'http://localhost', Secret);
        Server.Map(App.Builder);
      end);
  try
    Resp := Factory.CreateClient.Get(AuthorizePath('https://evil.example/callback'));
    Should(Resp.StatusCode).Be(400);
    Should(Resp.GetHeader('Location')).Be('');
    Should(Resp.Body).Contain('invalid_request');
  finally
    Factory.Free;
    Idp.Free;
  end;
end;

procedure TIdentityOAuthTests.Authorize_Login_ExchangesCodeWithPkce;
var
  Idp: TIdentityProvider;
  Factory: TDextApplicationFactory<TObject>;
  Client: IDextTestHttpClient;
  Resp: IDextTestHttpResponse;
  Code, Location, Access, Refresh: string;
begin
  Idp := TIdentityProvider.Create(Secret);
  Idp.RegisterUser('ada@example.com', 'password-1');
  Idp.RegisterClient('web', RedirectUri);
  Factory := TDextApplicationFactory<TObject>.Create
    .WithConfigure(
      procedure(App: TWebApplication)
      var
        Server: TIdentityOAuthServer;
      begin
        Server := TIdentityOAuthServer.Create(Idp, 'http://localhost', Secret);
        Server.Map(App.Builder);
      end);
  try
    Client := Factory.CreateClient;
    Resp := Client.Get(AuthorizePath(RedirectUri));
    Should(Resp.StatusCode).Be(200);
    Should(Resp.Body).Contain('action="/idp/login"');
    Should(Resp.Body).Contain('name="code_challenge"');

    Resp := Client.Post('/idp/login', LoginBody(RedirectUri));
    Should(Resp.StatusCode).Be(302);
    Location := Resp.GetHeader('Location');
    Should(Location).Contain(RedirectUri + '?code=');
    Should(Location).Contain('state=xyz');
    Code := QueryValue(Location, 'code');
    Should(Code).NotBe('');

    Resp := Client.Post('/token',
      'grant_type=authorization_code&client_id=web&code=' + Code +
      '&redirect_uri=' + RedirectUri + '&code_verifier=' + Verifier);
    Should(Resp.StatusCode).Be(200);
    Access := JsonField(Resp.Body, 'access_token');
    Refresh := JsonField(Resp.Body, 'refresh_token');
    Should(Access).NotBe('');
    Should(Refresh).NotBe('');
    Should(Resp.Body).Contain('"id_token":"');
    Should(Resp.Body).Contain('"token_type":"Bearer"');

    Resp := Client.Post('/token',
      'grant_type=authorization_code&client_id=web&code=' + Code +
      '&redirect_uri=' + RedirectUri + '&code_verifier=' + Verifier);
    Should(Resp.StatusCode).Be(400);
    Should(Resp.Body).Contain('invalid_grant');
  finally
    Factory.Free;
    Idp.Free;
  end;
end;

procedure TIdentityOAuthTests.Token_WrongVerifier_RejectsCode;
var
  Idp: TIdentityProvider;
  Factory: TDextApplicationFactory<TObject>;
  Client: IDextTestHttpClient;
  Resp: IDextTestHttpResponse;
  Code: string;
begin
  Idp := TIdentityProvider.Create(Secret);
  Idp.RegisterUser('ada@example.com', 'password-1');
  Idp.RegisterClient('web', RedirectUri);
  Factory := TDextApplicationFactory<TObject>.Create
    .WithConfigure(
      procedure(App: TWebApplication)
      var
        Server: TIdentityOAuthServer;
      begin
        Server := TIdentityOAuthServer.Create(Idp, 'http://localhost', Secret);
        Server.Map(App.Builder);
      end);
  try
    Client := Factory.CreateClient;
    Resp := Client.Post('/idp/login', LoginBody(RedirectUri));
    Should(Resp.StatusCode).Be(302);
    Code := QueryValue(Resp.GetHeader('Location'), 'code');
    Resp := Client.Post('/token',
      'grant_type=authorization_code&client_id=web&code=' + Code +
      '&redirect_uri=' + RedirectUri +
      '&code_verifier=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa');
    Should(Resp.StatusCode).Be(400);
    Should(Resp.Body).Contain('invalid_grant');
  finally
    Factory.Free;
    Idp.Free;
  end;
end;

procedure TIdentityOAuthTests.Token_Refresh_RotatesAndRejectsReuse;
var
  Idp: TIdentityProvider;
  Factory: TDextApplicationFactory<TObject>;
  Client: IDextTestHttpClient;
  Resp: IDextTestHttpResponse;
  Code, Refresh, NextRefresh: string;
begin
  Idp := TIdentityProvider.Create(Secret);
  Idp.RegisterUser('ada@example.com', 'password-1');
  Idp.RegisterClient('web', RedirectUri);
  Factory := TDextApplicationFactory<TObject>.Create
    .WithConfigure(
      procedure(App: TWebApplication)
      var
        Server: TIdentityOAuthServer;
      begin
        Server := TIdentityOAuthServer.Create(Idp, 'http://localhost', Secret);
        Server.Map(App.Builder);
      end);
  try
    Client := Factory.CreateClient;
    Resp := Client.Post('/idp/login', LoginBody(RedirectUri));
    Code := QueryValue(Resp.GetHeader('Location'), 'code');
    Resp := Client.Post('/token',
      'grant_type=authorization_code&client_id=web&code=' + Code +
      '&redirect_uri=' + RedirectUri + '&code_verifier=' + Verifier);
    Refresh := JsonField(Resp.Body, 'refresh_token');
    Resp := Client.Post('/token',
      'grant_type=refresh_token&client_id=web&refresh_token=' + Refresh);
    Should(Resp.StatusCode).Be(200);
    NextRefresh := JsonField(Resp.Body, 'refresh_token');
    Should(NextRefresh).NotBe('');
    Should(NextRefresh).NotBe(Refresh);
    Resp := Client.Post('/token',
      'grant_type=refresh_token&client_id=web&refresh_token=' + Refresh);
    Should(Resp.StatusCode).Be(400);
    Should(Resp.Body).Contain('invalid_grant');
  finally
    Factory.Free;
    Idp.Free;
  end;
end;

procedure TIdentityOAuthTests.LoginForm_WithoutAuthorize_ReturnsTokens;
var
  Idp: TIdentityProvider;
  Factory: TDextApplicationFactory<TObject>;
  Resp: IDextTestHttpResponse;
begin
  Idp := TIdentityProvider.Create(Secret);
  Idp.RegisterUser('ada@example.com', 'password-1');
  Factory := TDextApplicationFactory<TObject>.Create
    .WithConfigure(
      procedure(App: TWebApplication)
      var
        Server: TIdentityOAuthServer;
      begin
        Server := TIdentityOAuthServer.Create(Idp, 'http://localhost', Secret);
        Server.Map(App.Builder);
      end);
  try
    Resp := Factory.CreateClient.Get('/idp/login');
    Should(Resp.StatusCode).Be(200);
    Should(Resp.Body).Contain('action="/idp/login"');
    Resp := Factory.CreateClient.Post('/idp/login',
      'email=ada@example.com&password=password-1');
    Should(Resp.StatusCode).Be(200);
    Should(Resp.Body).Contain('"access_token":"');
    Should(Resp.GetHeader('Location')).Be('');
  finally
    Factory.Free;
    Idp.Free;
  end;
end;

procedure TIdentityOAuthTests.TwoFactor_Authorize_WaitsForTotp;
var
  Idp: TIdentityProvider;
  Factory: TDextApplicationFactory<TObject>;
  Client: IDextTestHttpClient;
  Resp: IDextTestHttpResponse;
  SecretTotp, Ticket: string;
begin
  Idp := TIdentityProvider.Create(Secret);
  Idp.RegisterUser('ada@example.com', 'password-1');
  SecretTotp := Idp.EnableTwoFactor('ada@example.com');
  Idp.RegisterClient('web', RedirectUri);
  Factory := TDextApplicationFactory<TObject>.Create
    .WithConfigure(
      procedure(App: TWebApplication)
      var
        Server: TIdentityOAuthServer;
      begin
        Server := TIdentityOAuthServer.Create(Idp, 'http://localhost', Secret);
        Server.Map(App.Builder);
      end);
  try
    Client := Factory.CreateClient;
    Resp := Client.Post('/idp/login', LoginBody(RedirectUri));
    Should(Resp.StatusCode).Be(200);
    Should(Resp.Body).Contain('name="totp"');
    Should(Resp.Body).Contain('name="pending_ticket"');
    Should(Resp.GetHeader('Location')).Be('');
    Ticket := Copy(Resp.Body, Pos('pending_ticket" value="', Resp.Body) + Length('pending_ticket" value="'), MaxInt);
    Ticket := Copy(Ticket, 1, Pos('"', Ticket) - 1);
    Should(Ticket).NotBe('');
    Resp := Client.Post('/idp/login',
      LoginBody(RedirectUri) + '&pending_ticket=' + Ticket + '&totp=' + Idp.TotpCode(SecretTotp));
    Should(Resp.StatusCode).Be(302);
    Should(Resp.GetHeader('Location')).Contain('code=');
  finally
    Factory.Free;
    Idp.Free;
  end;
end;

procedure TIdentityOAuthTests.Token_ClientCredentials_IssuesAccessToken;
var
  Idp: TIdentityProvider;
  Factory: TDextApplicationFactory<TObject>;
  Resp: IDextTestHttpResponse;
begin
  Idp := TIdentityProvider.Create(Secret);
  Idp.RegisterClient('svc', '');
  Idp.RegisterClientSecret('svc', 'svc-secret');
  Factory := TDextApplicationFactory<TObject>.Create
    .WithConfigure(
      procedure(App: TWebApplication)
      var
        Server: TIdentityOAuthServer;
      begin
        Server := TIdentityOAuthServer.Create(Idp, 'http://localhost', Secret);
        Server.Map(App.Builder);
      end);
  try
    Resp := Factory.CreateClient.Post('/token',
      'grant_type=client_credentials&client_id=svc&client_secret=svc-secret');
    Should(Resp.StatusCode).Be(200);
    Should(JsonField(Resp.Body, 'access_token')).NotBe('');
    Should(Resp.Body).Contain('"token_type":"Bearer"');
    Should(Resp.Body.Contains('"refresh_token"')).BeFalse;
  finally
    Factory.Free;
    Idp.Free;
  end;
end;

procedure TIdentityOAuthTests.Token_ClientCredentials_RejectsWrongSecret;
var
  Idp: TIdentityProvider;
  Factory: TDextApplicationFactory<TObject>;
  Resp: IDextTestHttpResponse;
begin
  Idp := TIdentityProvider.Create(Secret);
  Idp.RegisterClient('svc', '');
  Idp.RegisterClientSecret('svc', 'svc-secret');
  Factory := TDextApplicationFactory<TObject>.Create
    .WithConfigure(
      procedure(App: TWebApplication)
      var
        Server: TIdentityOAuthServer;
      begin
        Server := TIdentityOAuthServer.Create(Idp, 'http://localhost', Secret);
        Server.Map(App.Builder);
      end);
  try
    Resp := Factory.CreateClient.Post('/token',
      'grant_type=client_credentials&client_id=svc&client_secret=wrong');
    Should(Resp.StatusCode).Be(401);
    Should(Resp.Body).Contain('invalid_client');
  finally
    Factory.Free;
    Idp.Free;
  end;
end;

procedure TIdentityOAuthTests.Introspect_ReportsActiveAndInactiveTokens;
var
  Idp: TIdentityProvider;
  Factory: TDextApplicationFactory<TObject>;
  Client: IDextTestHttpClient;
  Resp: IDextTestHttpResponse;
  Access: string;
begin
  Idp := TIdentityProvider.Create(Secret);
  Idp.RegisterClient('svc', '');
  Idp.RegisterClientSecret('svc', 'svc-secret');
  Factory := TDextApplicationFactory<TObject>.Create
    .WithConfigure(
      procedure(App: TWebApplication)
      var
        Server: TIdentityOAuthServer;
      begin
        Server := TIdentityOAuthServer.Create(Idp, 'http://localhost', Secret);
        Server.Map(App.Builder);
      end);
  try
    Client := Factory.CreateClient;
    Resp := Client.Post('/token',
      'grant_type=client_credentials&client_id=svc&client_secret=svc-secret');
    Access := JsonField(Resp.Body, 'access_token');
    Resp := Client.Post('/introspect',
      'token=' + Access + '&client_id=svc&client_secret=svc-secret');
    Should(Resp.StatusCode).Be(200);
    Should(Resp.Body).Contain('"active":true');
    Should(Resp.Body).Contain('"sub":"svc"');
    Resp := Client.Post('/introspect',
      'token=not-a-token&client_id=svc&client_secret=svc-secret');
    Should(Resp.StatusCode).Be(200);
    Should(Resp.Body).Contain('"active":false');
    Resp := Client.Post('/introspect',
      'token=' + Access + '&client_id=svc&client_secret=wrong');
    Should(Resp.StatusCode).Be(401);
  finally
    Factory.Free;
    Idp.Free;
  end;
end;

procedure TIdentityOAuthTests.Token_Refresh_RejectsOtherClient;
var
  Idp: TIdentityProvider;
  Factory: TDextApplicationFactory<TObject>;
  Client: IDextTestHttpClient;
  Resp: IDextTestHttpResponse;
  Code, Refresh: string;
begin
  Idp := TIdentityProvider.Create(Secret);
  Idp.RegisterUser('ada@example.com', 'password-1');
  Idp.RegisterClient('web', RedirectUri);
  Idp.RegisterClient('other', RedirectUri);
  Factory := TDextApplicationFactory<TObject>.Create
    .WithConfigure(
      procedure(App: TWebApplication)
      var
        Server: TIdentityOAuthServer;
      begin
        Server := TIdentityOAuthServer.Create(Idp, 'http://localhost', Secret);
        Server.Map(App.Builder);
      end);
  try
    Client := Factory.CreateClient;
    Resp := Client.Post('/idp/login', LoginBody(RedirectUri));
    Code := QueryValue(Resp.GetHeader('Location'), 'code');
    Resp := Client.Post('/token',
      'grant_type=authorization_code&client_id=web&code=' + Code +
      '&redirect_uri=' + RedirectUri + '&code_verifier=' + Verifier);
    Refresh := JsonField(Resp.Body, 'refresh_token');
    Should(Refresh).NotBe('');
    Resp := Client.Post('/token',
      'grant_type=refresh_token&client_id=other&refresh_token=' + Refresh);
    Should(Resp.StatusCode).Be(400);
    Should(Resp.Body).Contain('invalid_grant');
    Resp := Client.Post('/token',
      'grant_type=refresh_token&client_id=web&refresh_token=' + Refresh);
    Should(Resp.StatusCode).Be(200);
  finally
    Factory.Free;
    Idp.Free;
  end;
end;

procedure TIdentityOAuthTests.Introspect_ReturnsIssuingClient;
var
  Idp: TIdentityProvider;
  Factory: TDextApplicationFactory<TObject>;
  Client: IDextTestHttpClient;
  Resp: IDextTestHttpResponse;
  Code, Access: string;
begin
  Idp := TIdentityProvider.Create(Secret);
  Idp.RegisterUser('ada@example.com', 'password-1');
  Idp.RegisterClient('web', RedirectUri);
  Idp.RegisterClient('svc', '');
  Idp.RegisterClientSecret('svc', 'svc-secret');
  Factory := TDextApplicationFactory<TObject>.Create
    .WithConfigure(
      procedure(App: TWebApplication)
      var
        Server: TIdentityOAuthServer;
      begin
        Server := TIdentityOAuthServer.Create(Idp, 'http://localhost', Secret);
        Server.Map(App.Builder);
      end);
  try
    Client := Factory.CreateClient;
    Resp := Client.Post('/idp/login', LoginBody(RedirectUri));
    Code := QueryValue(Resp.GetHeader('Location'), 'code');
    Resp := Client.Post('/token',
      'grant_type=authorization_code&client_id=web&code=' + Code +
      '&redirect_uri=' + RedirectUri + '&code_verifier=' + Verifier);
    Access := JsonField(Resp.Body, 'access_token');
    Should(Access).NotBe('');
    Resp := Client.Post('/introspect',
      'token=' + Access + '&client_id=svc&client_secret=svc-secret');
    Should(Resp.StatusCode).Be(200);
    Should(Resp.Body).Contain('"active":true');
    Should(Resp.Body).Contain('"client_id":"web"');
    Should(Resp.Body.Contains('"client_id":"svc"')).BeFalse;
  finally
    Factory.Free;
    Idp.Free;
  end;
end;

procedure TIdentityOAuthTests.Token_QueryClientSecret_IsRejected;
var
  Idp: TIdentityProvider;
  Factory: TDextApplicationFactory<TObject>;
  Resp: IDextTestHttpResponse;
begin
  Idp := TIdentityProvider.Create(Secret);
  Idp.RegisterClient('svc', '');
  Idp.RegisterClientSecret('svc', 'svc-secret');
  Factory := TDextApplicationFactory<TObject>.Create
    .WithConfigure(
      procedure(App: TWebApplication)
      var
        Server: TIdentityOAuthServer;
      begin
        Server := TIdentityOAuthServer.Create(Idp, 'http://localhost', Secret);
        Server.Map(App.Builder);
      end);
  try
    Resp := Factory.CreateClient.Post(
      '/token?client_secret=svc-secret',
      'grant_type=client_credentials&client_id=svc');
    Should(Resp.StatusCode).Be(400);
    Should(Resp.Body).Contain('invalid_request');
  finally
    Factory.Free;
    Idp.Free;
  end;
end;

procedure TIdentityOAuthTests.Token_BusyLock_Returns503;
var
  Dir: string;
  Idp: TIdentityProvider;
  Factory: TDextApplicationFactory<TObject>;
  Client: IDextTestHttpClient;
  Resp: IDextTestHttpResponse;
  Code, Refresh: string;
  Holder: TFileStream;
  LockPath: string;
begin
  Dir := TPath.Combine(TPath.GetTempPath, 'dext-oauth-busy-' + FormatDateTime('hhnnsszzz', Now));
  TDirectory.CreateDirectory(Dir);
  Idp := TIdentityProvider.Create(Secret, Dir);
  Idp.RegisterUser('ada@example.com', 'password-1');
  Idp.RegisterClient('web', RedirectUri);
  Holder := nil;
  Factory := TDextApplicationFactory<TObject>.Create
    .WithConfigure(
      procedure(App: TWebApplication)
      var
        Server: TIdentityOAuthServer;
      begin
        Server := TIdentityOAuthServer.Create(Idp, 'http://localhost', Secret);
        Server.Map(App.Builder);
      end);
  try
    Client := Factory.CreateClient;
    Resp := Client.Post('/idp/login', LoginBody(RedirectUri));
    Code := QueryValue(Resp.GetHeader('Location'), 'code');
    Resp := Client.Post('/token',
      'grant_type=authorization_code&client_id=web&code=' + Code +
      '&redirect_uri=' + RedirectUri + '&code_verifier=' + Verifier);
    Refresh := JsonField(Resp.Body, 'refresh_token');
    Should(Refresh).NotBe('');
    LockPath := TPath.Combine(Dir, 'idp.lock');
    if not TFile.Exists(LockPath) then
      TFile.WriteAllText(LockPath, 'lock');
    Holder := TFileStream.Create(LockPath, fmOpenReadWrite or fmShareExclusive);
{$IFDEF POSIX}
    if posix_flock(Integer(Holder.Handle), LockExclusive) <> 0 then
      raise Exception.Create('Cannot take the identity store lock');
{$ENDIF}
    Resp := Client.Post('/token',
      'grant_type=refresh_token&client_id=web&refresh_token=' + Refresh);
    Should(Resp.StatusCode).Be(503);
    Should(Resp.Body).Contain('temporarily_unavailable');
    Holder.Free;
    Holder := nil;
    Resp := Client.Post('/token',
      'grant_type=refresh_token&client_id=web&refresh_token=' + Refresh);
    Should(Resp.StatusCode).Be(200);
  finally
    Holder.Free;
    Factory.Free;
    Idp.Free;
    if TDirectory.Exists(Dir) then
      TDirectory.Delete(Dir, True);
  end;
end;

procedure TIdentityOAuthTests.TwoFactor_WrongCode_KeepsTicket;
var
  Idp: TIdentityProvider;
  Factory: TDextApplicationFactory<TObject>;
  Client: IDextTestHttpClient;
  Resp: IDextTestHttpResponse;
  SecretTotp, Ticket: string;
begin
  Idp := TIdentityProvider.Create(Secret);
  Idp.RegisterUser('ada@example.com', 'password-1');
  SecretTotp := Idp.EnableTwoFactor('ada@example.com');
  Idp.RegisterClient('web', RedirectUri);
  Factory := TDextApplicationFactory<TObject>.Create
    .WithConfigure(
      procedure(App: TWebApplication)
      var
        Server: TIdentityOAuthServer;
      begin
        Server := TIdentityOAuthServer.Create(Idp, 'http://localhost', Secret);
        Server.Map(App.Builder);
      end);
  try
    Client := Factory.CreateClient;
    Resp := Client.Post('/idp/login', LoginBody(RedirectUri));
    Ticket := Copy(Resp.Body, Pos('pending_ticket" value="', Resp.Body) + Length('pending_ticket" value="'), MaxInt);
    Ticket := Copy(Ticket, 1, Pos('"', Ticket) - 1);
    Resp := Client.Post('/idp/login',
      LoginBody(RedirectUri) + '&pending_ticket=' + Ticket + '&totp=000000');
    Should(Resp.StatusCode).Be(401);
    Should(Resp.Body).Contain('name="totp"');
    Should(Resp.Body).Contain('pending_ticket" value="' + Ticket + '"');
  finally
    Factory.Free;
    Idp.Free;
  end;
end;

procedure TIdentityOAuthTests.Login_BusyLock_Returns503;
var
  Dir: string;
  Idp: TIdentityProvider;
  Factory: TDextApplicationFactory<TObject>;
  Client: IDextTestHttpClient;
  Resp: IDextTestHttpResponse;
  Holder: TFileStream;
  LockPath: string;
begin
  Dir := TPath.Combine(TPath.GetTempPath, 'dext-oauth-login-busy-' + FormatDateTime('hhnnsszzz', Now));
  TDirectory.CreateDirectory(Dir);
  Idp := TIdentityProvider.Create(Secret, Dir);
  Idp.RegisterUser('ada@example.com', 'password-1');
  Idp.RegisterClient('web', RedirectUri);
  Holder := nil;
  Factory := TDextApplicationFactory<TObject>.Create
    .WithConfigure(
      procedure(App: TWebApplication)
      var
        Server: TIdentityOAuthServer;
      begin
        Server := TIdentityOAuthServer.Create(Idp, 'http://localhost', Secret);
        Server.Map(App.Builder);
      end);
  try
    Client := Factory.CreateClient;
    LockPath := TPath.Combine(Dir, 'idp.lock');
    TFile.WriteAllText(LockPath, 'lock');
    Holder := TFileStream.Create(LockPath, fmOpenReadWrite or fmShareExclusive);
{$IFDEF POSIX}
    if posix_flock(Integer(Holder.Handle), LockExclusive) <> 0 then
      raise Exception.Create('Cannot take the identity store lock');
{$ENDIF}
    Resp := Client.Post('/idp/login', LoginBody(RedirectUri));
    Should(Resp.StatusCode).Be(503);
    Holder.Free;
    Holder := nil;
    Resp := Client.Post('/idp/login', LoginBody(RedirectUri));
    Should(Resp.StatusCode).Be(302);
  finally
    Holder.Free;
    Factory.Free;
    Idp.Free;
    if TDirectory.Exists(Dir) then
      TDirectory.Delete(Dir, True);
  end;
end;

procedure TIdentityOAuthTests.Authorize_1900CharState_Redirects;
var
  Idp: TIdentityProvider;
  Factory: TDextApplicationFactory<TObject>;
  Resp: IDextTestHttpResponse;
  State: string;
begin
  Idp := TIdentityProvider.Create(Secret);
  Idp.RegisterClient('web', RedirectUri);
  Factory := TDextApplicationFactory<TObject>.Create
    .WithConfigure(
      procedure(App: TWebApplication)
      var
        Server: TIdentityOAuthServer;
      begin
        Server := TIdentityOAuthServer.Create(Idp, 'http://localhost', Secret);
        Server.Map(App.Builder);
      end);
  try
    State := StringOfChar('s', 1900);
    Resp := Factory.CreateClient.Get(
      '/authorize?response_type=token&client_id=web&redirect_uri=' + RedirectUri +
      '&state=' + State);
    Should(Resp.StatusCode).Be(302);
    Should(Resp.GetHeader('Location')).Contain('state=' + State);
    Should(Resp.GetHeader('Location')).Contain('unsupported_response_type');
  finally
    Factory.Free;
    Idp.Free;
  end;
end;

procedure TIdentityOAuthTests.Authorize_OversizedState_Returns400;
var
  Idp: TIdentityProvider;
  Factory: TDextApplicationFactory<TObject>;
  Resp: IDextTestHttpResponse;
  State: string;
begin
  Idp := TIdentityProvider.Create(Secret);
  Idp.RegisterClient('web', RedirectUri);
  Factory := TDextApplicationFactory<TObject>.Create
    .WithConfigure(
      procedure(App: TWebApplication)
      var
        Server: TIdentityOAuthServer;
      begin
        Server := TIdentityOAuthServer.Create(Idp, 'http://localhost', Secret);
        Server.Map(App.Builder);
      end);
  try
    State := StringOfChar('s', 2049);
    Resp := Factory.CreateClient.Get(
      '/authorize?response_type=token&client_id=web&redirect_uri=' + RedirectUri +
      '&state=' + State);
    Should(Resp.StatusCode).Be(400);
    Should(Resp.GetHeader('Location')).Be('');
    Should(Resp.Body).Contain('invalid_request');
  finally
    Factory.Free;
    Idp.Free;
  end;
end;

procedure TIdentityOAuthTests.Authorize_StateAbove4096_Returns400;
var
  Idp: TIdentityProvider;
  Factory: TDextApplicationFactory<TObject>;
  Resp: IDextTestHttpResponse;
  State: string;
begin
  Idp := TIdentityProvider.Create(Secret);
  Idp.RegisterClient('web', RedirectUri);
  Factory := TDextApplicationFactory<TObject>.Create
    .WithConfigure(
      procedure(App: TWebApplication)
      var
        Server: TIdentityOAuthServer;
      begin
        Server := TIdentityOAuthServer.Create(Idp, 'http://localhost', Secret);
        Server.Map(App.Builder);
      end);
  try
    State := StringOfChar('s', 4100);
    Resp := Factory.CreateClient.Get(
      '/authorize?response_type=token&client_id=web&redirect_uri=' + RedirectUri +
      '&state=' + State);
    Should(Resp.StatusCode).Be(400);
    Should(Resp.GetHeader('Location')).Be('');
    Should(Resp.Body).Contain('invalid_request');
  finally
    Factory.Free;
    Idp.Free;
  end;
end;

procedure TIdentityOAuthTests.Authorize_OversizedParamAfterState_StillShowsLogin;
var
  Idp: TIdentityProvider;
  Factory: TDextApplicationFactory<TObject>;
  Resp: IDextTestHttpResponse;
begin
  Idp := TIdentityProvider.Create(Secret);
  Idp.RegisterClient('web', RedirectUri);
  Factory := TDextApplicationFactory<TObject>.Create
    .WithConfigure(
      procedure(App: TWebApplication)
      var
        Server: TIdentityOAuthServer;
      begin
        Server := TIdentityOAuthServer.Create(Idp, 'http://localhost', Secret);
        Server.Map(App.Builder);
      end);
  try
    Resp := Factory.CreateClient.Get(AuthorizePath(RedirectUri) +
      '&pad=' + StringOfChar('p', 4100));
    Should(Resp.StatusCode).Be(200);
    Should(Resp.GetHeader('Location')).Be('');
  finally
    Factory.Free;
    Idp.Free;
  end;
end;

procedure TIdentityOAuthTests.Login_PostState6000_Returns400;
var
  Idp: TIdentityProvider;
  Factory: TDextApplicationFactory<TObject>;
  Resp: IDextTestHttpResponse;
  Body: string;
begin
  Idp := TIdentityProvider.Create(Secret);
  Idp.RegisterUser('ada@example.com', 'password-1');
  Idp.RegisterClient('web', RedirectUri);
  Factory := TDextApplicationFactory<TObject>.Create
    .WithConfigure(
      procedure(App: TWebApplication)
      var
        Server: TIdentityOAuthServer;
      begin
        Server := TIdentityOAuthServer.Create(Idp, 'http://localhost', Secret);
        Server.Map(App.Builder);
      end);
  try
    Body := LoginBody(RedirectUri);
    Body := StringReplace(Body, 'state=xyz', 'state=' + StringOfChar('s', 6000), []);
    Resp := Factory.CreateClient.Post('/idp/login', Body);
    Should(Resp.StatusCode).Be(400);
    Should(Resp.GetHeader('Location')).Be('');
  finally
    Factory.Free;
    Idp.Free;
  end;
end;

procedure TIdentityOAuthTests.Introspect_Refresh_HidesOtherClient;
var
  Idp: TIdentityProvider;
  Factory: TDextApplicationFactory<TObject>;
  Client: IDextTestHttpClient;
  Resp: IDextTestHttpResponse;
  Code, Refresh: string;
begin
  Idp := TIdentityProvider.Create(Secret);
  Idp.RegisterUser('ada@example.com', 'password-1');
  Idp.RegisterClient('web', RedirectUri);
  Idp.RegisterClientSecret('web', 'web-secret');
  Idp.RegisterClient('svc', '');
  Idp.RegisterClientSecret('svc', 'svc-secret');
  Factory := TDextApplicationFactory<TObject>.Create
    .WithConfigure(
      procedure(App: TWebApplication)
      var
        Server: TIdentityOAuthServer;
      begin
        Server := TIdentityOAuthServer.Create(Idp, 'http://localhost', Secret);
        Server.Map(App.Builder);
      end);
  try
    Client := Factory.CreateClient;
    Resp := Client.Post('/idp/login', LoginBody(RedirectUri));
    Code := QueryValue(Resp.GetHeader('Location'), 'code');
    Resp := Client.Post('/token',
      'grant_type=authorization_code&client_id=web&client_secret=web-secret&code=' + Code +
      '&redirect_uri=' + RedirectUri + '&code_verifier=' + Verifier);
    Refresh := JsonField(Resp.Body, 'refresh_token');
    Should(Refresh).NotBe('');
    Resp := Client.Post('/introspect',
      'token=' + Refresh + '&client_id=svc&client_secret=svc-secret');
    Should(Resp.StatusCode).Be(200);
    Should(Resp.Body).Contain('"active":false');
    Resp := Client.Post('/introspect',
      'token=' + Refresh + '&client_id=web&client_secret=web-secret');
    Should(Resp.StatusCode).Be(200);
    Should(Resp.Body).Contain('"active":true');
  finally
    Factory.Free;
    Idp.Free;
  end;
end;

function LoginsPending(ACodeLifetime, ALogins: Integer): Integer;
var
  Idp: TIdentityProvider;
  Server: TIdentityOAuthServer;
  Factory: TDextApplicationFactory<TObject>;
  Client: IDextTestHttpClient;
  I: Integer;
begin
  Idp := TIdentityProvider.Create(Secret);
  Idp.RegisterUser('ada@example.com', 'password-1');
  Idp.RegisterClient('web', RedirectUri);
  Server := nil;
  Factory := TDextApplicationFactory<TObject>.Create
    .WithConfigure(
      procedure(App: TWebApplication)
      begin
        Server := TIdentityOAuthServer.Create(Idp, 'http://localhost', Secret);
        Server.CodeLifetimeSeconds := ACodeLifetime;
        Server.Map(App.Builder);
      end);
  try
    Client := Factory.CreateClient;
    for I := 1 to ALogins do
      Should(Client.Post('/idp/login', LoginBody(RedirectUri)).StatusCode).Be(302);
    Result := Server.PendingCodeCount;
  finally
    Client := nil;
    Factory.Free;
    Idp.Free;
  end;
end;

procedure TIdentityOAuthTests.Codes_Expired_AreDiscarded;
begin
  // A negative lifetime issues codes that are already expired.
  Should(LoginsPending(-1, 4)).Be(1);
end;

procedure TIdentityOAuthTests.Codes_StillValid_AreKept;
begin
  Should(LoginsPending(300, 4)).Be(4);
end;

end.
