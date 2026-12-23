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
{  Authorization-code endpoints on TIdentityProvider: /authorize, /token,   }
{  PKCE S256, discovery, refresh, and the /idp/login form post.             }
{                                                                           }
{***************************************************************************}
unit Dext.Identity.OAuth;

interface

uses
  System.SysUtils,
  Dext.Collections.Dict,
  Dext.Identity.Provider,
  Dext.Web.Interfaces;

/// <summary>BASE64URL(SHA256(verifier)), the PKCE S256 challenge.</summary>
function IdentityPkceS256(const AVerifier: string): string;

type
  /// <summary>
  ///   Maps the authorization-code endpoints for one provider.
  ///   The provider stays owned by the caller.
  /// </summary>
  TIdentityOAuthServer = class
  private
    FProvider: TIdentityProvider;
    FIssuer: string;
    FSecretKey: string;
    FLock: TObject;
    FCodes: IDictionary<string, string>;
    FCodeLifetimeSeconds: Integer;
    FNextCodeSweep: Int64;
    procedure SweepExpiredCodes(ANow: Int64);
    function ReadBody(const AContext: IHttpContext): string;
    function UrlDecode(const AValue: string): string;
    function UrlEncode(const AValue: string): string;
    function DecodeIfNeeded(const AValue: string): string;
    function FormValue(const ABody, AName: string): string;
    function Param(const AContext: IHttpContext; const AName: string): string;
    function HiddenFields(const AContext: IHttpContext; const APending: string): string;
    function LoginHtml(const AContext: IHttpContext; const AError, APending: string;
      ANeedCode: Boolean): string;
    function RedirectWith(const ARedirect, AQuery: string): string;
    function AuthorizeFailure(const AContext: IHttpContext; out ARedirect, AError: string): Boolean;
    function IssueCode(const AClientId, ARedirect, AChallenge, AScope, ASubject,
      AAccess, ARefresh: string): string;
    function TakeCode(const ACode: string; out APayload: string): Boolean;
    function SubjectFromAccessToken(const AToken: string): string;
    function IssueIdToken(const ASubject, AClientId: string): string;
    function TokenResponse(const AAccess, ARefresh, AClientId, AScope, ASubject: string): string;
    function TokenError(const AError, ADescription: string): string;
    function ScopeHasOpenId(const AScope: string): Boolean;
    function PkceVerifierValid(const AVerifier: string): Boolean;
    function SameSecret(const ALeft, ARight: string): Boolean;
    function ClientCredentials(const AContext: IHttpContext; out AClientId, ASecret: string): Boolean;
    function ClientAuthenticated(const AContext: IHttpContext; ARequireSecret: Boolean;
      out AClientId: string): Boolean;
    function AccessTokenActive(const AToken: string; out ASubject, AClientId: string;
      out AExpires: Int64): Boolean;
    procedure HandleDiscovery(const AContext: IHttpContext);
    procedure HandleAuthorize(const AContext: IHttpContext);
    procedure HandleLogin(const AContext: IHttpContext);
    procedure HandleToken(const AContext: IHttpContext);
    procedure HandleIntrospect(const AContext: IHttpContext);
  public
    /// <summary>
    ///   AIssuer is the discovery issuer and is stored without a trailing slash.
    ///   ASecretKey signs the ID token with HS256.
    /// </summary>
    constructor Create(AProvider: TIdentityProvider; const AIssuer, ASecretKey: string);
    destructor Destroy; override;
    /// <summary>
    ///   Maps discovery, authorize, token, introspection, and the login form.
    ///   client_secret is accepted only in the POST body or HTTP Basic, not in
    ///   the query string. Introspection returns the client_id stored on an
    ///   access token. A refresh token is active only for the client that
    ///   received it. A refresh or login that cannot take the store lock
    ///   within 12 seconds returns 503. That 12 second bound starts when the
    ///   request first finds the lock busy, so queued logins do not wait
    ///   behind each other for another full bound. Concurrent refreshes wait
    ///   their turn and succeed when the lock is free. A wrong TOTP code stays
    ///   on the code form with the same pending ticket. A state longer than
    ///   2048 characters, including a query state longer than 4096
    ///   characters, returns 400 and is not copied into Location. A later
    ///   oversized query parameter does not drop an earlier valid state.
    /// </summary>
    procedure Map(const ABuilder: IApplicationBuilder);
    /// <summary>Authorization codes issued and not exchanged yet.</summary>
    function PendingCodeCount: Integer;
    /// <summary>Seconds an authorization code stays valid. The default is 300.</summary>
    property CodeLifetimeSeconds: Integer read FCodeLifetimeSeconds write FCodeLifetimeSeconds;
  end;

implementation

uses
  System.Classes,
  System.DateUtils,
  System.Hash,
  System.NetEncoding,
  System.SyncObjs,
  Dext.Collections,
  Dext.Auth.JWT,
  Dext.Http.Safety,
  Dext.Security.Csprng,
  Dext.Web.Results;

const
  DefaultCodeLifetimeSeconds = 300;

function Base64Url(const ABytes: TBytes): string;
begin
  Result := TNetEncoding.Base64.EncodeBytesToString(ABytes);
  Result := StringReplace(Result, '+', '-', [rfReplaceAll]);
  Result := StringReplace(Result, '/', '_', [rfReplaceAll]);
  Result := StringReplace(Result, '=', '', [rfReplaceAll]);
  Result := StringReplace(Result, #13, '', [rfReplaceAll]);
  Result := StringReplace(Result, #10, '', [rfReplaceAll]);
end;

function Base64UrlDecode(const AText: string): TBytes;
var
  Padded: string;
begin
  Padded := StringReplace(AText, '-', '+', [rfReplaceAll]);
  Padded := StringReplace(Padded, '_', '/', [rfReplaceAll]);
  while (Length(Padded) mod 4) <> 0 do
    Padded := Padded + '=';
  Result := TNetEncoding.Base64.DecodeStringToBytes(Padded);
end;

function IdentityPkceS256(const AVerifier: string): string;
begin
  Result := Base64Url(THashSHA2.GetHashBytes(AVerifier, THashSHA2.TSHA2Version.SHA256));
end;

function JsonEscape(const AValue: string): string;
begin
  Result := StringReplace(AValue, '\', '\\', [rfReplaceAll]);
  Result := StringReplace(Result, '"', '\"', [rfReplaceAll]);
end;

function JsonStringField(const AJson, AName: string): string;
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

constructor TIdentityOAuthServer.Create(AProvider: TIdentityProvider;
  const AIssuer, ASecretKey: string);
begin
  inherited Create;
  if AProvider = nil then
    raise EArgumentNilException.Create('Identity provider is required');
  FProvider := AProvider;
  FIssuer := AIssuer;
  while (FIssuer <> '') and (FIssuer[Length(FIssuer)] = '/') do
    Delete(FIssuer, Length(FIssuer), 1);
  FSecretKey := ASecretKey;
  FLock := TCriticalSection.Create;
  FCodes := TCollections.CreateDictionary<string, string>;
  FCodeLifetimeSeconds := DefaultCodeLifetimeSeconds;
end;

destructor TIdentityOAuthServer.Destroy;
begin
  FCodes := nil;
  FLock.Free;
  inherited;
end;

function TIdentityOAuthServer.UrlDecode(const AValue: string): string;
begin
  try
    Result := TNetEncoding.URL.Decode(AValue);
  except
    Result := AValue;
  end;
end;

function TIdentityOAuthServer.UrlEncode(const AValue: string): string;
begin
  Result := TNetEncoding.URL.Encode(AValue);
end;

function TIdentityOAuthServer.DecodeIfNeeded(const AValue: string): string;
begin
  if (Pos('%', AValue) > 0) or (Pos('+', AValue) > 0) then
    Result := UrlDecode(AValue)
  else
    Result := AValue;
end;

function TIdentityOAuthServer.ReadBody(const AContext: IHttpContext): string;
var
  Stream: TStream;
  Bytes: TBytes;
begin
  Result := '';
  Stream := AContext.Request.Body;
  if (Stream = nil) or (Stream.Size <= 0) then
    Exit;
  Stream.Position := 0;
  SetLength(Bytes, Stream.Size);
  if Stream.Read(Bytes[0], Length(Bytes)) <> Length(Bytes) then
    Exit;
  Result := TEncoding.UTF8.GetString(Bytes);
end;

function TIdentityOAuthServer.FormValue(const ABody, AName: string): string;
var
  Parts: TArray<string>;
  Part: string;
  Eq: Integer;
  Key: string;
begin
  Result := '';
  Parts := ABody.Split(['&']);
  for Part in Parts do
  begin
    Eq := Pos('=', Part);
    if Eq <= 0 then
      Continue;
    Key := UrlDecode(Copy(Part, 1, Eq - 1));
    if SameText(Key, AName) then
      Exit(UrlDecode(Copy(Part, Eq + 1, MaxInt)));
  end;
end;

function TIdentityOAuthServer.Param(const AContext: IHttpContext; const AName: string): string;
var
  Body: string;
begin
  Body := ReadBody(AContext);
  if Body <> '' then
  begin
    Result := FormValue(Body, AName);
    if Result <> '' then
      Exit;
  end;
  Result := DecodeIfNeeded(AContext.Request.GetQueryParam(AName));
end;

function TIdentityOAuthServer.HiddenFields(const AContext: IHttpContext;
  const APending: string): string;
  procedure Add(const AName: string);
  var
    Value: string;
  begin
    Value := Param(AContext, AName);
    if Value <> '' then
      Result := Result + '<input type="hidden" name="' + AName + '" value="' +
        HtmlEncode(Value) + '">';
  end;
begin
  Result := '';
  Add('response_type');
  Add('client_id');
  Add('redirect_uri');
  Add('scope');
  Add('state');
  Add('code_challenge');
  Add('code_challenge_method');
  if APending <> '' then
    Result := Result + '<input type="hidden" name="pending_ticket" value="' +
      HtmlEncode(APending) + '">';
end;

function TIdentityOAuthServer.LoginHtml(const AContext: IHttpContext;
  const AError, APending: string; ANeedCode: Boolean): string;
begin
  Result := FProvider.LoginPageHtml(AError);
  if ANeedCode then
    Result := StringReplace(Result, '</form>',
      '<input name="totp" type="text" autocomplete="one-time-code"></form>', []);
  Result := StringReplace(Result, '</form>', HiddenFields(AContext, APending) + '</form>', []);
end;

function TIdentityOAuthServer.RedirectWith(const ARedirect, AQuery: string): string;
begin
  if Pos('?', ARedirect) > 0 then
    Result := ARedirect + '&' + AQuery
  else
    Result := ARedirect + '?' + AQuery;
end;

function TIdentityOAuthServer.AuthorizeFailure(const AContext: IHttpContext;
  out ARedirect, AError: string): Boolean;
var
  ClientId, ResponseType, Challenge, Method: string;
begin
  AError := '';
  ARedirect := Param(AContext, 'redirect_uri');
  ClientId := Param(AContext, 'client_id');
  if (ClientId = '') or (ARedirect = '') or
     (not FProvider.ClientRegistered(ClientId)) or
     (not FProvider.RedirectUriAllowed(ClientId, ARedirect)) then
  begin
    AError := 'invalid_request';
    Exit(True);
  end;
  if Length(Param(AContext, 'state')) > 2048 then
  begin
    AError := 'invalid_request';
    Exit(True);
  end;
  ResponseType := Param(AContext, 'response_type');
  if ResponseType <> 'code' then
  begin
    AError := 'unsupported_response_type';
    Exit(True);
  end;
  Challenge := Param(AContext, 'code_challenge');
  Method := Param(AContext, 'code_challenge_method');
  if (Length(Challenge) <> 43) or (Method <> 'S256') then
  begin
    AError := 'invalid_request';
    Exit(True);
  end;
  Result := False;
end;

function TIdentityOAuthServer.IssueCode(const AClientId, ARedirect, AChallenge,
  AScope, ASubject, AAccess, ARefresh: string): string;
var
  Payload: string;
  IssuedAt: Int64;
begin
  Result := RandomString(32);
  IssuedAt := DateTimeToUnix(Now, False);
  Payload := AClientId + #1 + ARedirect + #1 + AChallenge + #1 + AScope + #1 +
    ASubject + #1 + IntToStr(IssuedAt + FCodeLifetimeSeconds) + #1 +
    AAccess + #1 + ARefresh;
  TCriticalSection(FLock).Enter;
  try
    SweepExpiredCodes(IssuedAt);
    FCodes.AddOrSetValue(Result, Payload);
  finally
    TCriticalSection(FLock).Leave;
  end;
end;

procedure TIdentityOAuthServer.SweepExpiredCodes(ANow: Int64);
var
  Code: string;
  Payload: string;
  Parts: TArray<string>;
begin
  // At most one pass per code lifetime. The caller holds FLock.
  if ANow < FNextCodeSweep then
    Exit;
  for Code in FCodes.Keys do
  begin
    if not FCodes.TryGetValue(Code, Payload) then
      Continue;
    Parts := Payload.Split([#1]);
    if (Length(Parts) < 6) or (ANow > StrToInt64Def(Parts[5], 0)) then
      FCodes.Remove(Code);
  end;
  FNextCodeSweep := ANow + FCodeLifetimeSeconds;
end;

function TIdentityOAuthServer.PendingCodeCount: Integer;
begin
  TCriticalSection(FLock).Enter;
  try
    Result := FCodes.Count;
  finally
    TCriticalSection(FLock).Leave;
  end;
end;

function TIdentityOAuthServer.TakeCode(const ACode: string; out APayload: string): Boolean;
var
  Parts: TArray<string>;
  Expires: Int64;
begin
  Result := False;
  APayload := '';
  if ACode = '' then
    Exit;
  TCriticalSection(FLock).Enter;
  try
    if not FCodes.TryGetValue(ACode, APayload) then
      Exit;
    FCodes.Remove(ACode);
  finally
    TCriticalSection(FLock).Leave;
  end;
  Parts := APayload.Split([#1]);
  if Length(Parts) < 8 then
    Exit;
  Expires := StrToInt64Def(Parts[5], 0);
  if DateTimeToUnix(Now, False) > Expires then
    Exit;
  Result := True;
end;

function TIdentityOAuthServer.SubjectFromAccessToken(const AToken: string): string;
var
  Parts: TArray<string>;
  Json: string;
begin
  Result := '';
  Parts := AToken.Split(['.']);
  if Length(Parts) < 2 then
    Exit;
  try
    Json := TEncoding.UTF8.GetString(Base64UrlDecode(Parts[1]));
  except
    Exit;
  end;
  Result := JsonStringField(Json, 'sub');
end;

function TIdentityOAuthServer.IssueIdToken(const ASubject, AClientId: string): string;
var
  Handler: IJwtTokenHandler;
begin
  Handler := TJwtTokenHandler.Create(FSecretKey, FIssuer, AClientId, 15);
  Result := Handler.GenerateToken([
    TClaim.Create('sub', ASubject),
    TClaim.Create('email', ASubject)
  ]);
end;

function TIdentityOAuthServer.ScopeHasOpenId(const AScope: string): Boolean;
begin
  Result := Pos(' openid ', ' ' + AScope + ' ') > 0;
end;

function TIdentityOAuthServer.TokenResponse(const AAccess, ARefresh, AClientId,
  AScope, ASubject: string): string;
begin
  Result := '{"access_token":"' + JsonEscape(AAccess) +
    '","token_type":"Bearer","expires_in":900';
  if ARefresh <> '' then
    Result := Result + ',"refresh_token":"' + JsonEscape(ARefresh) + '"';
  if AScope <> '' then
    Result := Result + ',"scope":"' + JsonEscape(AScope) + '"';
  if ScopeHasOpenId(AScope) and (ASubject <> '') and (AClientId <> '') then
    Result := Result + ',"id_token":"' + JsonEscape(IssueIdToken(ASubject, AClientId)) + '"';
  Result := Result + '}';
end;

function TIdentityOAuthServer.TokenError(const AError, ADescription: string): string;
begin
  Result := '{"error":"' + JsonEscape(AError) + '","error_description":"' +
    JsonEscape(ADescription) + '"}';
end;

function TIdentityOAuthServer.PkceVerifierValid(const AVerifier: string): Boolean;
var
  i: Integer;
  Ch: Char;
begin
  Result := False;
  if (Length(AVerifier) < 43) or (Length(AVerifier) > 128) then
    Exit;
  for i := 1 to Length(AVerifier) do
  begin
    Ch := AVerifier[i];
    if not (((Ch >= 'A') and (Ch <= 'Z')) or ((Ch >= 'a') and (Ch <= 'z')) or
      ((Ch >= '0') and (Ch <= '9')) or (Ch = '-') or (Ch = '.') or (Ch = '_') or
      (Ch = '~')) then
      Exit;
  end;
  Result := True;
end;

function TIdentityOAuthServer.SameSecret(const ALeft, ARight: string): Boolean;
var
  i: Integer;
  Diff: Integer;
begin
  if Length(ALeft) <> Length(ARight) then
    Exit(False);
  Diff := 0;
  for i := 1 to Length(ALeft) do
    Diff := Diff or (Ord(ALeft[i]) xor Ord(ARight[i]));
  Result := Diff = 0;
end;

procedure TIdentityOAuthServer.HandleDiscovery(const AContext: IHttpContext);
var
  Json: string;
begin
  Json := '{"issuer":"' + JsonEscape(FIssuer) +
    '","authorization_endpoint":"' + JsonEscape(FIssuer) + '/authorize"' +
    ',"token_endpoint":"' + JsonEscape(FIssuer) + '/token"' +
    ',"response_types_supported":["code"]' +
    ',"response_modes_supported":["query"]' +
    ',"introspection_endpoint":"' + JsonEscape(FIssuer) + '/introspect"' +
    ',"grant_types_supported":["authorization_code","refresh_token","client_credentials"]' +
    ',"code_challenge_methods_supported":["S256"]' +
    ',"token_endpoint_auth_methods_supported":["none","client_secret_post","client_secret_basic"]' +
    ',"subject_types_supported":["public"]' +
    ',"id_token_signing_alg_values_supported":["HS256"]' +
    ',"scopes_supported":["openid","profile","email"]}';
  Results.Json(Json, 200).Execute(AContext);
end;

procedure TIdentityOAuthServer.HandleAuthorize(const AContext: IHttpContext);
var
  Redirect, Problem, State, Query: string;
begin
  if not AuthorizeFailure(AContext, Redirect, Problem) then
  begin
    Results.Html(LoginHtml(AContext, '', '', False)).Execute(AContext);
    Exit;
  end;
  if (Redirect = '') or (not FProvider.RedirectUriAllowed(Param(AContext, 'client_id'), Redirect)) then
  begin
    Results.Text('invalid_request', 400).Execute(AContext);
    Exit;
  end;
  State := Param(AContext, 'state');
  if Length(State) > 2048 then
  begin
    Results.Text('invalid_request', 400).Execute(AContext);
    Exit;
  end;
  Query := 'error=' + UrlEncode(Problem);
  if State <> '' then
    Query := Query + '&state=' + UrlEncode(State);
  Results.Redirect(RedirectWith(Redirect, Query), False, False).Execute(AContext);
end;

procedure TIdentityOAuthServer.HandleLogin(const AContext: IHttpContext);
var
  Redirect, Problem, State, Pending, Code, Subject, Scope, Query: string;
  Login: TIdentityLoginResult;
begin
  if Length(Param(AContext, 'state')) > 2048 then
  begin
    Results.Text('invalid_request', 400).Execute(AContext);
    Exit;
  end;
  Pending := Param(AContext, 'pending_ticket');
  if Pending <> '' then
    Login := FProvider.CompleteTwoFactor(Pending, Param(AContext, 'totp'))
  else
    Login := FProvider.Login(Param(AContext, 'email'), Param(AContext, 'password'),
      Param(AContext, 'client_id'));

  if Login.NeedsTwoFactor then
  begin
    Results.Html(LoginHtml(AContext, '', Login.PendingTicket, True)).Execute(AContext);
    Exit;
  end;
  if not Login.Ok then
  begin
    if Login.ErrorCode = 'store_busy' then
    begin
      if Pending <> '' then
        Results.Html(LoginHtml(AContext, Login.ErrorMessage, Pending, True), 503).Execute(AContext)
      else
        Results.Html(LoginHtml(AContext, Login.ErrorMessage, '', False), 503).Execute(AContext);
      Exit;
    end;
    if Pending <> '' then
      Results.Html(LoginHtml(AContext, Login.ErrorMessage, Pending, True), 401).Execute(AContext)
    else
      Results.Html(LoginHtml(AContext, Login.ErrorMessage, '', False), 401).Execute(AContext);
    Exit;
  end;

  if AuthorizeFailure(AContext, Redirect, Problem) then
  begin
    if (Param(AContext, 'client_id') = '') and (Redirect = '') then
    begin
      Results.Json(TokenResponse(Login.AccessToken, Login.RefreshToken, '', '', ''), 200)
        .Execute(AContext);
      Exit;
    end;
    if (Redirect = '') or
       (not FProvider.RedirectUriAllowed(Param(AContext, 'client_id'), Redirect)) then
    begin
      Results.Text('invalid_request', 400).Execute(AContext);
      Exit;
    end;
    State := Param(AContext, 'state');
    if Length(State) > 2048 then
    begin
      Results.Text('invalid_request', 400).Execute(AContext);
      Exit;
    end;
    Query := 'error=' + UrlEncode(Problem);
    if State <> '' then
      Query := Query + '&state=' + UrlEncode(State);
    Results.Redirect(RedirectWith(Redirect, Query), False, False).Execute(AContext);
    Exit;
  end;

  Subject := SubjectFromAccessToken(Login.AccessToken);
  Scope := Param(AContext, 'scope');
  State := Param(AContext, 'state');
  if Length(State) > 2048 then
  begin
    Results.Text('invalid_request', 400).Execute(AContext);
    Exit;
  end;
  Code := IssueCode(Param(AContext, 'client_id'), Redirect,
    Param(AContext, 'code_challenge'), Scope, Subject, Login.AccessToken, Login.RefreshToken);
  Query := 'code=' + UrlEncode(Code);
  if State <> '' then
    Query := Query + '&state=' + UrlEncode(State);
  Results.Redirect(RedirectWith(Redirect, Query), False, False).Execute(AContext);
end;

function TIdentityOAuthServer.ClientCredentials(const AContext: IHttpContext;
  out AClientId, ASecret: string): Boolean;
var
  Header, Decoded, Body: string;
  Colon: Integer;
begin
  AClientId := Param(AContext, 'client_id');
  Body := ReadBody(AContext);
  ASecret := FormValue(Body, 'client_secret');
  Header := AContext.Request.GetHeader('Authorization');
  if (ASecret = '') and Header.StartsWith('Basic ', True) then
  begin
    try
      Decoded := TEncoding.UTF8.GetString(
        TNetEncoding.Base64.DecodeStringToBytes(Trim(Copy(Header, 7, MaxInt))));
    except
      Decoded := '';
    end;
    Colon := Pos(':', Decoded);
    if Colon > 0 then
    begin
      if AClientId = '' then
        AClientId := UrlDecode(Copy(Decoded, 1, Colon - 1));
      ASecret := UrlDecode(Copy(Decoded, Colon + 1, MaxInt));
    end;
  end;
  Result := AClientId <> '';
end;

function TIdentityOAuthServer.ClientAuthenticated(const AContext: IHttpContext;
  ARequireSecret: Boolean; out AClientId: string): Boolean;
var
  Secret: string;
begin
  Result := False;
  if not ClientCredentials(AContext, AClientId, Secret) then
    Exit;
  if not FProvider.ClientRegistered(AClientId) then
    Exit;
  if FProvider.ClientHasSecret(AClientId) or ARequireSecret then
    Result := FProvider.ClientSecretMatches(AClientId, Secret)
  else
    Result := True;
end;

function TIdentityOAuthServer.AccessTokenActive(const AToken: string;
  out ASubject, AClientId: string; out AExpires: Int64): Boolean;
var
  Handler: IJwtTokenHandler;
  Validation: TJwtValidationResult;
  Parts: TArray<string>;
  Json: string;
  Marker: string;
  StartAt, EndAt: Integer;
begin
  Result := False;
  ASubject := '';
  AClientId := '';
  AExpires := 0;
  Handler := TJwtTokenHandler.Create(FSecretKey, 'dext-idp', 'dext', 15);
  Validation := Handler.ValidateToken(AToken);
  if not Validation.IsValid then
    Exit;
  ASubject := SubjectFromAccessToken(AToken);
  Parts := AToken.Split(['.']);
  if Length(Parts) >= 2 then
  begin
    try
      Json := TEncoding.UTF8.GetString(Base64UrlDecode(Parts[1]));
    except
      Json := '';
    end;
    AClientId := JsonStringField(Json, 'client_id');
    Marker := '"exp":';
    StartAt := Pos(Marker, Json);
    if StartAt > 0 then
    begin
      StartAt := StartAt + Length(Marker);
      EndAt := StartAt;
      while (EndAt <= Length(Json)) and CharInSet(Json[EndAt], ['0'..'9']) do
        Inc(EndAt);
      AExpires := StrToInt64Def(Copy(Json, StartAt, EndAt - StartAt), 0);
    end;
  end;
  Result := ASubject <> '';
end;

procedure TIdentityOAuthServer.HandleToken(const AContext: IHttpContext);
var
  Grant, ClientId, Code, Redirect, Verifier, Payload, Refresh, Scope, Subject, Access: string;
  Parts: TArray<string>;
  Login: TIdentityLoginResult;
begin
  if DecodeIfNeeded(AContext.Request.GetQueryParam('client_secret')) <> '' then
  begin
    Results.Json(TokenError('invalid_request',
      'client_secret must not be sent in the query string'), 400).Execute(AContext);
    Exit;
  end;
  Grant := Param(AContext, 'grant_type');
  if not ClientAuthenticated(AContext, Grant = 'client_credentials', ClientId) then
  begin
    Results.Json(TokenError('invalid_client', 'Unknown client'), 401).Execute(AContext);
    Exit;
  end;

  if Grant = 'client_credentials' then
  begin
    Access := FProvider.IssueClientAccess(ClientId);
    Scope := Param(AContext, 'scope');
    Results.Json(TokenResponse(Access, '', ClientId, Scope, ''), 200).Execute(AContext);
    Exit;
  end;

  if Grant = 'refresh_token' then
  begin
    Refresh := Param(AContext, 'refresh_token');
    Login := FProvider.RotateRefresh(Refresh, ClientId,
      function: Boolean
      begin
        Result := (AContext.Connection = nil) or AContext.Connection.IsConnected;
      end);
    if Login.ErrorCode = 'store_busy' then
    begin
      Results.Json(TokenError('temporarily_unavailable', 'Identity store is busy'), 503)
        .Execute(AContext);
      Exit;
    end;
    if not Login.Ok then
    begin
      Results.Json(TokenError('invalid_grant', 'Invalid refresh token'), 400).Execute(AContext);
      Exit;
    end;
    Scope := Param(AContext, 'scope');
    if Scope = '' then
      Scope := 'openid';
    Subject := SubjectFromAccessToken(Login.AccessToken);
    Results.Json(TokenResponse(Login.AccessToken, Login.RefreshToken, ClientId, Scope, Subject), 200)
      .Execute(AContext);
    Exit;
  end;

  if Grant <> 'authorization_code' then
  begin
    Results.Json(TokenError('unsupported_grant_type',
      'Use authorization_code, refresh_token, or client_credentials'), 400).Execute(AContext);
    Exit;
  end;

  Code := Param(AContext, 'code');
  Redirect := Param(AContext, 'redirect_uri');
  Verifier := Param(AContext, 'code_verifier');
  if (Code = '') or (Redirect = '') or (Verifier = '') then
  begin
    Results.Json(TokenError('invalid_request',
      'code, redirect_uri, and code_verifier are required'), 400).Execute(AContext);
    Exit;
  end;
  if not PkceVerifierValid(Verifier) then
  begin
    Results.Json(TokenError('invalid_grant', 'code_verifier is invalid'), 400).Execute(AContext);
    Exit;
  end;
  if not FProvider.RedirectUriAllowed(ClientId, Redirect) then
  begin
    Results.Json(TokenError('invalid_grant', 'redirect_uri does not match'), 400).Execute(AContext);
    Exit;
  end;
  if not TakeCode(Code, Payload) then
  begin
    Results.Json(TokenError('invalid_grant', 'Authorization code is invalid'), 400).Execute(AContext);
    Exit;
  end;
  Parts := Payload.Split([#1]);
  if (Parts[0] <> ClientId) or (Parts[1] <> Redirect) then
  begin
    Results.Json(TokenError('invalid_grant', 'Authorization code does not match the client'), 400)
      .Execute(AContext);
    Exit;
  end;
  if not SameSecret(IdentityPkceS256(Verifier), Parts[2]) then
  begin
    Results.Json(TokenError('invalid_grant', 'PKCE verification failed'), 400).Execute(AContext);
    Exit;
  end;
  Results.Json(TokenResponse(Parts[6], Parts[7], ClientId, Parts[3], Parts[4]), 200)
    .Execute(AContext);
end;

procedure TIdentityOAuthServer.HandleIntrospect(const AContext: IHttpContext);
var
  ClientId, Token, Subject, TokenClient, Email, BoundClient, Json: string;
  Expires: Int64;
begin
  if DecodeIfNeeded(AContext.Request.GetQueryParam('client_secret')) <> '' then
  begin
    Results.Json(TokenError('invalid_request',
      'client_secret must not be sent in the query string'), 400).Execute(AContext);
    Exit;
  end;
  if not ClientAuthenticated(AContext, True, ClientId) then
  begin
    Results.Json(TokenError('invalid_client', 'Unknown client'), 401).Execute(AContext);
    Exit;
  end;
  Token := Param(AContext, 'token');
  if AccessTokenActive(Token, Subject, TokenClient, Expires) then
  begin
    Json := '{"active":true,"token_type":"Bearer","sub":"' + JsonEscape(Subject) + '"';
    if TokenClient <> '' then
      Json := Json + ',"client_id":"' + JsonEscape(TokenClient) + '"';
    if Expires > 0 then
      Json := Json + ',"exp":' + IntToStr(Expires);
    Json := Json + '}';
    Results.Json(Json, 200).Execute(AContext);
    Exit;
  end;
  if FProvider.InspectRefresh(Token, Email, BoundClient) then
  begin
    if (BoundClient <> '') and (BoundClient <> ClientId) then
    begin
      Results.Json('{"active":false}', 200).Execute(AContext);
      Exit;
    end;
    Json := '{"active":true,"token_type":"refresh_token","sub":"' + JsonEscape(Email) + '"';
    if BoundClient <> '' then
      Json := Json + ',"client_id":"' + JsonEscape(BoundClient) + '"';
    Json := Json + '}';
    Results.Json(Json, 200).Execute(AContext);
    Exit;
  end;
  Results.Json('{"active":false}', 200).Execute(AContext);
end;

procedure TIdentityOAuthServer.Map(const ABuilder: IApplicationBuilder);
begin
  ABuilder.MapGet('/.well-known/openid-configuration',
    procedure(C: IHttpContext)
    begin
      HandleDiscovery(C);
    end);
  ABuilder.MapGet('/authorize',
    procedure(C: IHttpContext)
    begin
      HandleAuthorize(C);
    end);
  ABuilder.MapPost('/token',
    procedure(C: IHttpContext)
    begin
      HandleToken(C);
    end);
  ABuilder.MapPost('/introspect',
    procedure(C: IHttpContext)
    begin
      HandleIntrospect(C);
    end);
  ABuilder.MapGet('/idp/login',
    procedure(C: IHttpContext)
    begin
      Results.Html(LoginHtml(C, '', '', False)).Execute(C);
    end);
  ABuilder.MapPost('/idp/login',
    procedure(C: IHttpContext)
    begin
      HandleLogin(C);
    end);
  ABuilder.RegisterForDisposal(Self);
end;

end.
