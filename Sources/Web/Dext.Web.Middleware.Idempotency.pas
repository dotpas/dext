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
{  S85 — HTTP Idempotency-Key middleware.                                   }
{                                                                           }
{***************************************************************************}
unit Dext.Web.Middleware.Idempotency;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.Classes,
  Dext.Web.Interfaces,
  Dext.Web.Builder,
  Dext.Caching,
  Dext.Json;

type
  /// <summary>Options for Idempotency-Key handling.</summary>
  TIdempotencyOptions = record
    /// <summary>Request header name (default Idempotency-Key).</summary>
    HeaderName: string;
    /// <summary>How long to retain successful responses (seconds).</summary>
    DurationSeconds: Integer;
    /// <summary>Backing store (default in-memory).</summary>
    Store: ICacheStore;
    /// <summary>HTTP methods that participate (default POST, PUT, PATCH).</summary>
    Methods: TArray<string>;
    /// <summary>Default options.</summary>
    class function Default: TIdempotencyOptions; static;
  end;

  /// <summary>Fluent builder for idempotency options.</summary>
  TIdempotencyBuilder = record
  private
    FOptions: TIdempotencyOptions;
  public
    /// <summary>Starts from defaults.</summary>
    class function Create: TIdempotencyBuilder; static;
    /// <summary>Sets the header name.</summary>
    function HeaderName(const AName: string): TIdempotencyBuilder;
    /// <summary>Sets retention duration in seconds.</summary>
    function DurationSeconds(AValue: Integer): TIdempotencyBuilder;
    /// <summary>Sets the cache/store implementation.</summary>
    function Store(const AStore: ICacheStore): TIdempotencyBuilder;
    /// <summary>Final options.</summary>
    function Build: TIdempotencyOptions;
  end;

  TIdempotencyBuilderProc = reference to procedure(var ABuilder: TIdempotencyBuilder);

  /// <summary>
  ///   Replays a stored response when the same Idempotency-Key is seen again.
  /// </summary>
  TIdempotencyMiddleware = class(TMiddleware)
  private
    FOptions: TIdempotencyOptions;
    FStore: ICacheStore;
    function IsProtectedMethod(const AMethod: string): Boolean;
    function CacheKey(const AKey: string): string;
    function TryReplay(AContext: IHttpContext; const AKey: string): Boolean;
    procedure StoreResponse(const AKey: string; AWrapper: TResponseCaptureWrapper);
  public
    /// <summary>Creates middleware from options.</summary>
    constructor Create(const AOptions: TIdempotencyOptions);
    procedure Invoke(AContext: IHttpContext; ANext: TRequestDelegate); override;
  end;

  /// <summary>Extension methods for Idempotency-Key middleware.</summary>
  TIdempotencyExtensions = class
  public
    class function UseIdempotency(App: IApplicationBuilder): IApplicationBuilder; overload; static;
    class function UseIdempotency(App: IApplicationBuilder;
      const AOptions: TIdempotencyOptions): IApplicationBuilder; overload; static;
    class function UseIdempotency(App: IApplicationBuilder;
      AConfigurator: TIdempotencyBuilderProc): IApplicationBuilder; overload; static;
  end;

implementation

{ TIdempotencyOptions }

class function TIdempotencyOptions.Default: TIdempotencyOptions;
begin
  Result.HeaderName := 'Idempotency-Key';
  Result.DurationSeconds := 86400;
  Result.Store := nil;
  SetLength(Result.Methods, 3);
  Result.Methods[0] := 'POST';
  Result.Methods[1] := 'PUT';
  Result.Methods[2] := 'PATCH';
end;

{ TIdempotencyBuilder }

class function TIdempotencyBuilder.Create: TIdempotencyBuilder;
begin
  Result.FOptions := TIdempotencyOptions.Default;
end;

function TIdempotencyBuilder.HeaderName(const AName: string): TIdempotencyBuilder;
begin
  Result := Self;
  Result.FOptions.HeaderName := AName;
end;

function TIdempotencyBuilder.DurationSeconds(AValue: Integer): TIdempotencyBuilder;
begin
  Result := Self;
  Result.FOptions.DurationSeconds := AValue;
end;

function TIdempotencyBuilder.Store(const AStore: ICacheStore): TIdempotencyBuilder;
begin
  Result := Self;
  Result.FOptions.Store := AStore;
end;

function TIdempotencyBuilder.Build: TIdempotencyOptions;
begin
  Result := FOptions;
end;

{ TIdempotencyMiddleware }

constructor TIdempotencyMiddleware.Create(const AOptions: TIdempotencyOptions);
begin
  inherited Create;
  FOptions := AOptions;
  if FOptions.HeaderName = '' then
    FOptions.HeaderName := 'Idempotency-Key';
  if FOptions.DurationSeconds <= 0 then
    FOptions.DurationSeconds := 86400;
  if Assigned(FOptions.Store) then
    FStore := FOptions.Store
  else
    FStore := TMemoryCacheStore.Create;
  if Length(FOptions.Methods) = 0 then
    FOptions.Methods := TIdempotencyOptions.Default.Methods;
end;

function TIdempotencyMiddleware.IsProtectedMethod(const AMethod: string): Boolean;
var
  Candidate: string;
begin
  for Candidate in FOptions.Methods do
    if SameText(Candidate, AMethod) then
      Exit(True);
  Result := False;
end;

function TIdempotencyMiddleware.CacheKey(const AKey: string): string;
begin
  Result := 'idem:' + AKey;
end;

function TIdempotencyMiddleware.TryReplay(AContext: IHttpContext; const AKey: string): Boolean;
var
  CachedValue: string;
  CachedResponse: TCachedResponse;
begin
  Result := False;
  if not FStore.TryGet(CacheKey(AKey), CachedValue) then
    Exit;
  CachedResponse := TDextJson.Deserialize<TCachedResponse>(CachedValue);
  AContext.Response.SetStatusCode(CachedResponse.StatusCode);
  if CachedResponse.ContentType <> '' then
    AContext.Response.SetContentType(CachedResponse.ContentType);
  AContext.Response.AddHeader('Idempotency-Replayed', 'true');
  AContext.Response.Write(CachedResponse.Body);
  Result := True;
end;

procedure TIdempotencyMiddleware.StoreResponse(const AKey: string;
  AWrapper: TResponseCaptureWrapper);
var
  Cached: TCachedResponse;
  Json: string;
begin
  if (AWrapper.GetStatusCode < 200) or (AWrapper.GetStatusCode >= 300) then
    Exit;
  Cached.StatusCode := AWrapper.GetStatusCode;
  Cached.ContentType := AWrapper.GetContentType;
  Cached.Body := AWrapper.GetCapturedBody;
  Json := TDextJson.Serialize<TCachedResponse>(Cached);
  FStore.SetValue(CacheKey(AKey), Json, FOptions.DurationSeconds);
end;

procedure TIdempotencyMiddleware.Invoke(AContext: IHttpContext; ANext: TRequestDelegate);
var
  Key: string;
  OriginalResponse: IHttpResponse;
  Wrapper: TResponseCaptureWrapper;
begin
  if not IsProtectedMethod(AContext.Request.Method) then
  begin
    ANext(AContext);
    Exit;
  end;

  Key := Trim(AContext.Request.GetHeader(FOptions.HeaderName));
  if Key = '' then
  begin
    ANext(AContext);
    Exit;
  end;

  if TryReplay(AContext, Key) then
    Exit;

  OriginalResponse := AContext.Response;
  Wrapper := TResponseCaptureWrapper.Create(OriginalResponse);
  AContext.Response := Wrapper;
  try
    ANext(AContext);
    StoreResponse(Key, Wrapper);
  finally
    AContext.Response := OriginalResponse;
  end;
end;

{ TIdempotencyExtensions }

class function TIdempotencyExtensions.UseIdempotency(App: IApplicationBuilder): IApplicationBuilder;
begin
  Result := UseIdempotency(App, TIdempotencyOptions.Default);
end;

class function TIdempotencyExtensions.UseIdempotency(App: IApplicationBuilder;
  const AOptions: TIdempotencyOptions): IApplicationBuilder;
begin
  Result := App.UseMiddleware(TIdempotencyMiddleware.Create(AOptions));
end;

class function TIdempotencyExtensions.UseIdempotency(App: IApplicationBuilder;
  AConfigurator: TIdempotencyBuilderProc): IApplicationBuilder;
var
  Builder: TIdempotencyBuilder;
begin
  Builder := TIdempotencyBuilder.Create;
  if Assigned(AConfigurator) then
    AConfigurator(Builder);
  Result := UseIdempotency(App, Builder.Build);
end;

end.
