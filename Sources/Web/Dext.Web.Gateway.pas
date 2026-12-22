{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2025 Cesar Romero & Dext Contributors             }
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
{                                                                           }
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-11-15                                                      }
{                                                                           }
{  S83 — Gateway Lite sketch (YARP-like path routing + upstream proxy).     }
{                                                                           }
{***************************************************************************}
unit Dext.Web.Gateway;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.Classes,
  Dext.Collections,
  Dext.Collections.Dict,
  Dext.Web.Builder,
  Dext.Web.Interfaces,
  Dext.Auth.JWT,
  Dext.Auth.Identity,
  Dext.Web.Gateway.Jwt,
  Dext.RateLimiting.Core,
  Dext.RateLimiting.Limiters,
  Dext.Logging.Tracing,
  Dext.Types.UUID;

type
  /// <summary>Upstream HTTP response captured by the gateway.</summary>
  TGatewayUpstreamResponse = record
    StatusCode: Integer;
    ContentType: string;
    Body: string;
  end;

  /// <summary>Pluggable upstream caller (HTTP or in-memory fake).</summary>
  IGatewayUpstream = interface
    ['{A8A30001-8330-4B11-9C01-ABCDEF000083}']
    function Send(const AMethod, AUrl: string; const AHeaders: IDictionary<string, string>;
      const ABody: string): TGatewayUpstreamResponse;
  end;

  /// <summary>One path/host route to an upstream base URL.</summary>
  TGatewayRoute = record
    /// <summary>Logical route name (metrics / rate-limit partition).</summary>
    Name: string;
    /// <summary>Path prefix to match (e.g. /orders).</summary>
    PathPrefix: string;
    /// <summary>Optional Host header match (empty = any).</summary>
    Host: string;
    /// <summary>Upstream base URL without trailing slash.</summary>
    UpstreamBaseUrl: string;
    /// <summary>Per-route permit limit (0 = unlimited).</summary>
    PermitLimit: Integer;
    /// <summary>Window seconds for the fixed-window limiter.</summary>
    WindowSeconds: Integer;
    class function Create(const AName, APathPrefix, AUpstreamBaseUrl: string;
      APermitLimit: Integer = 0; AWindowSeconds: Integer = 60): TGatewayRoute; static;
  end;

  /// <summary>Gateway options (routes + trace header + optional edge JWT).</summary>
  TGatewayOptions = record
    Routes: TArray<TGatewayRoute>;
    /// <summary>Header used for distributed tracing (default X-Trace-Id).</summary>
    TraceHeaderName: string;
    /// <summary>Upstream transport (nil = HTTP client).</summary>
    Upstream: IGatewayUpstream;
    /// <summary>When True, matched routes require a valid Bearer JWT (401 otherwise).</summary>
    RequireJwt: Boolean;
    /// <summary>JWT validation options used when <see cref="RequireJwt"/> is True.</summary>
    Jwt: TJwtOptions;
    /// <summary>
    ///   When True, the inbound Authorization header is copied to the upstream
    ///   request. Default False so a gateway does not forward credentials blindly.
    /// </summary>
    ForwardAuthorization: Boolean;
    class function Default: TGatewayOptions; static;
  end;

  TGatewayBuilder = record
  private
    FOptions: TGatewayOptions;
    FRoutes: IList<TGatewayRoute>;
  public
    class function Create: TGatewayBuilder; static;
    function TraceHeader(const AName: string): TGatewayBuilder;
    function Upstream(const AUpstream: IGatewayUpstream): TGatewayBuilder;
    /// <summary>Require a valid HS256 Bearer JWT on every matched route.</summary>
    function RequireJwt(const AOptions: TJwtOptions): TGatewayBuilder; overload;
    function RequireJwt(const ASecretKey: string): TGatewayBuilder; overload;
    /// <summary>Allows the gateway to copy Authorization to the upstream.</summary>
    function ForwardAuthorization(AValue: Boolean = True): TGatewayBuilder;
    function Map(const AName, APathPrefix, AUpstreamBaseUrl: string;
      APermitLimit: Integer = 0; AWindowSeconds: Integer = 60): TGatewayBuilder; overload;
    function Map(const ARoute: TGatewayRoute): TGatewayBuilder; overload;
    function Build: TGatewayOptions;
  end;

  TGatewayBuilderProc = reference to procedure(var ABuilder: TGatewayBuilder);

  /// <summary>In-memory upstream for unit tests (path → canned response).</summary>
  TMemoryGatewayUpstream = class(TInterfacedObject, IGatewayUpstream)
  private
    FHandlers: IDictionary<string, TGatewayUpstreamResponse>;
    FCalls: IList<string>;
  public
    constructor Create;
    procedure On(const AMethodAndPath: string; AStatus: Integer; const ABody: string;
      const AContentType: string = 'application/json');
    function Send(const AMethod, AUrl: string; const AHeaders: IDictionary<string, string>;
      const ABody: string): TGatewayUpstreamResponse;
    property Calls: IList<string> read FCalls;
  end;

  /// <summary>HTTP upstream using System.Net.HttpClient.</summary>
  THttpGatewayUpstream = class(TInterfacedObject, IGatewayUpstream)
  public
    function Send(const AMethod, AUrl: string; const AHeaders: IDictionary<string, string>;
      const ABody: string): TGatewayUpstreamResponse;
  end;

  /// <summary>
  ///   Matches PathPrefix/Host, applies per-route rate limit, proxies to upstream,
  ///   and propagates/creates a trace id.
  /// </summary>
  TGatewayMiddleware = class(TMiddleware)
  private
    FOptions: TGatewayOptions;
    FUpstream: IGatewayUpstream;
    FLimiters: IDictionary<string, IRateLimiter>;
    FTokenHandler: IJwtTokenHandler;
    function MatchRoute(AContext: IHttpContext; out ARoute: TGatewayRoute;
      out ARemainder: string): Boolean;
    function EnsureTraceId(AContext: IHttpContext): string;
    function TryRateLimit(const ARoute: TGatewayRoute; AContext: IHttpContext): Boolean;
    function TryAuthenticateJwt(AContext: IHttpContext): Boolean;
    procedure Proxy(AContext: IHttpContext; const ARoute: TGatewayRoute;
      const ARemainder, ATraceId: string);
  public
    constructor Create(const AOptions: TGatewayOptions);
    procedure Invoke(AContext: IHttpContext; ANext: TRequestDelegate); override;
  end;

  /// <summary>Application builder extensions for Gateway Lite.</summary>
  TGatewayExtensions = class
  public
    class function UseGateway(App: IApplicationBuilder;
      const AOptions: TGatewayOptions): IApplicationBuilder; overload; static;
    class function UseGateway(App: IApplicationBuilder;
      AConfigurator: TGatewayBuilderProc): IApplicationBuilder; overload; static;
  end;

implementation

{$IFDEF DEXT_HAS_NETHTTP}
uses
  System.Net.HttpClient,
  System.Net.URLClient;
{$ENDIF}

function NormalizePrefix(const APrefix: string): string;
begin
  Result := APrefix;
  if Result = '' then
    Result := '/';
  if not Result.StartsWith('/') then
    Result := '/' + Result;
  if (Result.Length > 1) and Result.EndsWith('/') then
    Result := Copy(Result, 1, Result.Length - 1);
end;

{ TGatewayRoute }

class function TGatewayRoute.Create(const AName, APathPrefix, AUpstreamBaseUrl: string;
  APermitLimit, AWindowSeconds: Integer): TGatewayRoute;
begin
  Result.Name := AName;
  Result.PathPrefix := NormalizePrefix(APathPrefix);
  Result.Host := '';
  Result.UpstreamBaseUrl := AUpstreamBaseUrl.TrimRight(['/']);
  Result.PermitLimit := APermitLimit;
  if AWindowSeconds <= 0 then
    Result.WindowSeconds := 60
  else
    Result.WindowSeconds := AWindowSeconds;
end;

{ TGatewayOptions }

class function TGatewayOptions.Default: TGatewayOptions;
begin
  SetLength(Result.Routes, 0);
  Result.TraceHeaderName := 'X-Trace-Id';
  Result.Upstream := nil;
  Result.RequireJwt := False;
  Result.Jwt := TJwtOptions.Create;
  Result.ForwardAuthorization := False;
end;

{ TGatewayBuilder }

class function TGatewayBuilder.Create: TGatewayBuilder;
begin
  Result.FOptions := TGatewayOptions.Default;
  Result.FRoutes := TCollections.CreateList<TGatewayRoute>;
end;

function TGatewayBuilder.TraceHeader(const AName: string): TGatewayBuilder;
begin
  Result := Self;
  Result.FOptions.TraceHeaderName := AName;
end;

function TGatewayBuilder.Upstream(const AUpstream: IGatewayUpstream): TGatewayBuilder;
begin
  Result := Self;
  Result.FOptions.Upstream := AUpstream;
end;

function TGatewayBuilder.RequireJwt(const AOptions: TJwtOptions): TGatewayBuilder;
begin
  Result := Self;
  Result.FOptions.RequireJwt := True;
  Result.FOptions.Jwt := AOptions;
end;

function TGatewayBuilder.RequireJwt(const ASecretKey: string): TGatewayBuilder;
begin
  Result := RequireJwt(TJwtOptions.Create(ASecretKey));
end;

function TGatewayBuilder.ForwardAuthorization(AValue: Boolean): TGatewayBuilder;
begin
  Result := Self;
  Result.FOptions.ForwardAuthorization := AValue;
end;

function TGatewayBuilder.Map(const AName, APathPrefix, AUpstreamBaseUrl: string;
  APermitLimit, AWindowSeconds: Integer): TGatewayBuilder;
begin
  Result := Map(TGatewayRoute.Create(AName, APathPrefix, AUpstreamBaseUrl,
    APermitLimit, AWindowSeconds));
end;

function TGatewayBuilder.Map(const ARoute: TGatewayRoute): TGatewayBuilder;
begin
  Result := Self;
  Result.FRoutes.Add(ARoute);
end;

function TGatewayBuilder.Build: TGatewayOptions;
var
  Index: Integer;
begin
  Result := FOptions;
  SetLength(Result.Routes, FRoutes.Count);
  for Index := 0 to FRoutes.Count - 1 do
    Result.Routes[Index] := FRoutes[Index];
end;

{ TMemoryGatewayUpstream }

constructor TMemoryGatewayUpstream.Create;
begin
  inherited Create;
  FHandlers := TCollections.CreateDictionary<string, TGatewayUpstreamResponse>;
  FCalls := TCollections.CreateList<string>;
end;

procedure TMemoryGatewayUpstream.On(const AMethodAndPath: string; AStatus: Integer;
  const ABody, AContentType: string);
var
  Response: TGatewayUpstreamResponse;
begin
  Response.StatusCode := AStatus;
  Response.Body := ABody;
  Response.ContentType := AContentType;
  FHandlers.AddOrSetValue(AMethodAndPath.ToUpper, Response);
end;

function TMemoryGatewayUpstream.Send(const AMethod, AUrl: string;
  const AHeaders: IDictionary<string, string>; const ABody: string): TGatewayUpstreamResponse;
var
  Key: string;
  Path: string;
  Slash: Integer;
begin
  // Url is absolute; use path for match key
  Slash := Pos('://', AUrl);
  if Slash > 0 then
  begin
    Path := Copy(AUrl, Slash + 3, MaxInt);
    Slash := Pos('/', Path);
    if Slash > 0 then
      Path := Copy(Path, Slash, MaxInt)
    else
      Path := '/';
  end
  else
    Path := AUrl;

  Key := (AMethod + ' ' + Path).ToUpper;
  FCalls.Add(Key);
  if not FHandlers.TryGetValue(Key, Result) then
  begin
    Result.StatusCode := 404;
    Result.ContentType := 'application/json';
    Result.Body := '{"error":"upstream not found","key":"' + Key + '"}';
  end;
end;

{ THttpGatewayUpstream }

function THttpGatewayUpstream.Send(const AMethod, AUrl: string;
  const AHeaders: IDictionary<string, string>; const ABody: string): TGatewayUpstreamResponse;
{$IFDEF DEXT_HAS_NETHTTP}
var
  Client: THTTPClient;
  Response: IHTTPResponse;
  Stream: TStringStream;
  Headers: TNetHeaders;
  Key: string;
  Index: Integer;
  Keys: TArray<string>;
begin
  Client := THTTPClient.Create;
  try
    SetLength(Headers, 0);
    if AHeaders <> nil then
    begin
      Keys := AHeaders.Keys;
      SetLength(Headers, Length(Keys));
      for Index := 0 to High(Keys) do
      begin
        Key := Keys[Index];
        Headers[Index].Name := Key;
        Headers[Index].Value := AHeaders[Key];
      end;
    end;

    if SameText(AMethod, 'GET') then
      Response := Client.Get(AUrl, nil, Headers)
    else if SameText(AMethod, 'DELETE') then
      Response := Client.Delete(AUrl, nil, Headers)
    else
    begin
      Stream := TStringStream.Create(ABody, TEncoding.UTF8);
      try
        if SameText(AMethod, 'PUT') then
          Response := Client.Put(AUrl, Stream, nil, Headers)
{$IFDEF DEXT_DELPHI103_UP}
        else if SameText(AMethod, 'PATCH') then
          Response := Client.Patch(AUrl, Stream, nil, Headers)
{$ENDIF}
        else
          Response := Client.Post(AUrl, Stream, nil, Headers);
      finally
        Stream.Free;
      end;
    end;

    Result.StatusCode := Response.StatusCode;
    Result.ContentType := Response.HeaderValue['Content-Type'];
    Result.Body := Response.ContentAsString;
  finally
    Client.Free;
  end;
{$ELSE}
begin
  raise ENotSupportedException.Create(
    'THttpGatewayUpstream requires Delphi XE8+ (System.Net.HttpClient). Use TMemoryGatewayUpstream in tests.');
{$ENDIF}
end;

{ TGatewayMiddleware }

constructor TGatewayMiddleware.Create(const AOptions: TGatewayOptions);
begin
  inherited Create;
  FOptions := AOptions;
  if FOptions.TraceHeaderName = '' then
    FOptions.TraceHeaderName := 'X-Trace-Id';
  if FOptions.Upstream <> nil then
    FUpstream := FOptions.Upstream
  else
    FUpstream := THttpGatewayUpstream.Create;
  FLimiters := TCollections.CreateDictionary<string, IRateLimiter>;
  FTokenHandler := nil;
  if FOptions.RequireJwt then
    FTokenHandler := TJwtTokenHandler.Create(
      FOptions.Jwt.SecretKey,
      FOptions.Jwt.Issuer,
      FOptions.Jwt.Audience,
      FOptions.Jwt.ExpirationMinutes);
end;

function TGatewayMiddleware.MatchRoute(AContext: IHttpContext; out ARoute: TGatewayRoute;
  out ARemainder: string): Boolean;
var
  Path: string;
  Host: string;
  Candidate: TGatewayRoute;
  Prefix: string;
begin
  Result := False;
  Path := AContext.Request.Path;
  Host := AContext.Request.GetHeader('Host');
  for Candidate in FOptions.Routes do
  begin
    if (Candidate.Host <> '') and not SameText(Candidate.Host, Host) then
      Continue;
    Prefix := NormalizePrefix(Candidate.PathPrefix);
    if SameText(Path, Prefix) or Path.StartsWith(Prefix + '/', True) then
    begin
      ARoute := Candidate;
      ARemainder := Copy(Path, Length(Prefix) + 1, MaxInt);
      if ARemainder = '' then
        ARemainder := '/';
      if not ARemainder.StartsWith('/') then
        ARemainder := '/' + ARemainder;
      Exit(True);
    end;
  end;
end;

function TGatewayMiddleware.EnsureTraceId(AContext: IHttpContext): string;
begin
  Result := Trim(AContext.Request.GetHeader(FOptions.TraceHeaderName));
  if Result = '' then
    Result := TUUID.NewV7.ToString;
  AContext.Response.AddHeader(FOptions.TraceHeaderName, Result);
end;

function TGatewayMiddleware.TryAuthenticateJwt(AContext: IHttpContext): Boolean;
var
  Principal: IClaimsPrincipal;
  ErrorJson: string;
begin
  Result := False;
  if FTokenHandler = nil then
    Exit(True);

  if not TGatewayJwtAuth.TryValidate(FTokenHandler,
    AContext.Request.GetHeader('Authorization'), Principal, ErrorJson) then
  begin
    AContext.Response.SetStatusCode(401);
    AContext.Response.SetContentType('application/json');
    AContext.Response.Write(ErrorJson);
    Exit;
  end;

  AContext.User := Principal;
  Result := True;
end;

function TGatewayMiddleware.TryRateLimit(const ARoute: TGatewayRoute;
  AContext: IHttpContext): Boolean;
var
  Limiter: IRateLimiter;
  Partition: string;
  LimitResult: TRateLimitResult;
begin
  Result := True;
  if ARoute.PermitLimit <= 0 then
    Exit;

  if not FLimiters.TryGetValue(ARoute.Name, Limiter) then
  begin
    Limiter := TFixedWindowLimiter.Create(ARoute.PermitLimit, ARoute.WindowSeconds);
    FLimiters.AddOrSetValue(ARoute.Name, Limiter);
  end;

  Partition := ARoute.Name + '|' + AContext.Request.RemoteIpAddress;
  LimitResult := Limiter.TryAcquire(Partition);
  if not LimitResult.IsAllowed then
  begin
    AContext.Response.SetStatusCode(429);
    if LimitResult.RetryAfter > 0 then
      AContext.Response.AddHeader('Retry-After', IntToStr(LimitResult.RetryAfter));
    AContext.Response.SetContentType('application/json');
    AContext.Response.Write('{"error":"rate limit exceeded","route":"' + ARoute.Name + '"}');
    Result := False;
  end;
end;

procedure TGatewayMiddleware.Proxy(AContext: IHttpContext; const ARoute: TGatewayRoute;
  const ARemainder, ATraceId: string);
var
  Url: string;
  Headers: IDictionary<string, string>;
  Upstream: TGatewayUpstreamResponse;
  Span: TSpan;
  Body: string;
  BodyStream: TStream;
  BodyBytes: TBytes;
begin
  Url := ARoute.UpstreamBaseUrl + ARemainder;

  Headers := TCollections.CreateDictionary<string, string>;
  Headers.AddOrSetValue(FOptions.TraceHeaderName, ATraceId);
  if FOptions.ForwardAuthorization and
     (AContext.Request.GetHeader('Authorization') <> '') then
    Headers.AddOrSetValue('Authorization', AContext.Request.GetHeader('Authorization'));
  if AContext.Request.GetHeader('Content-Type') <> '' then
    Headers.AddOrSetValue('Content-Type', AContext.Request.GetHeader('Content-Type'));

  Body := '';
  if not SameText(AContext.Request.Method, 'GET') and
     not SameText(AContext.Request.Method, 'HEAD') then
  begin
    BodyStream := AContext.Request.Body;
    if (BodyStream <> nil) and (BodyStream.Size > 0) then
    begin
      BodyStream.Position := 0;
      SetLength(BodyBytes, BodyStream.Size - BodyStream.Position);
      if Length(BodyBytes) > 0 then
      begin
        BodyStream.ReadBuffer(BodyBytes[0], Length(BodyBytes));
        Body := TEncoding.UTF8.GetString(BodyBytes);
      end;
    end;
  end;

  Span := TTracer.BeginSpan('Gateway.Proxy', 'GATEWAY');
  try
    Span.SetAttribute('gateway.route', ARoute.Name);
    Span.SetAttribute('http.url', Url);
    Upstream := FUpstream.Send(AContext.Request.Method, Url, Headers, Body);
  finally
    Span.Finish;
  end;

  AContext.Response.SetStatusCode(Upstream.StatusCode);
  if Upstream.ContentType <> '' then
    AContext.Response.SetContentType(Upstream.ContentType);
  AContext.Response.AddHeader('X-Gateway-Route', ARoute.Name);
  AContext.Response.Write(Upstream.Body);
end;

procedure TGatewayMiddleware.Invoke(AContext: IHttpContext; ANext: TRequestDelegate);
var
  Route: TGatewayRoute;
  Remainder: string;
  TraceId: string;
begin
  if not MatchRoute(AContext, Route, Remainder) then
  begin
    ANext(AContext);
    Exit;
  end;

  TraceId := EnsureTraceId(AContext);
  if FOptions.RequireJwt and not TryAuthenticateJwt(AContext) then
    Exit;
  if not TryRateLimit(Route, AContext) then
    Exit;

  Proxy(AContext, Route, Remainder, TraceId);
end;

{ TGatewayExtensions }

class function TGatewayExtensions.UseGateway(App: IApplicationBuilder;
  const AOptions: TGatewayOptions): IApplicationBuilder;
begin
  Result := App.UseMiddleware(TGatewayMiddleware.Create(AOptions));
end;

class function TGatewayExtensions.UseGateway(App: IApplicationBuilder;
  AConfigurator: TGatewayBuilderProc): IApplicationBuilder;
var
  Builder: TGatewayBuilder;
begin
  Builder := TGatewayBuilder.Create;
  if Assigned(AConfigurator) then
    AConfigurator(Builder);
  Result := UseGateway(App, Builder.Build);
end;

end.
