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
{                                                                           }
{***************************************************************************}
unit Dext.Web.I18n;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.Rtti,
  Dext.I18n,
  Dext.Web.Interfaces,
  Dext.Web.Middleware,
  Dext.Web.Builder,
  Dext.Web.View;

const
  /// <summary>Context.Items key for the negotiated culture name.</summary>
  DextCultureItemKey = 'Dext.Culture';
  /// <summary>Context.Items key for the request <see cref="IStringLocalizer"/>.</summary>
  DextLocalizerItemKey = 'Dext.Localizer';

type
  /// <summary>Options for <see cref="TRequestLocalizationMiddleware"/>.</summary>
  TRequestLocalizationOptions = class
  private
    FDefaultCulture: string;
    FSupportedCultures: TArray<string>;
    FCatalog: TResourceStringCatalog;
    FOwnsCatalog: Boolean;
    FQueryKeys: TArray<string>;
    FSetContentLanguage: Boolean;
  public
    constructor Create;
    destructor Destroy; override;
    /// <summary>Fallback culture when negotiation finds nothing (default <c>en</c>).</summary>
    property DefaultCulture: string read FDefaultCulture write FDefaultCulture;
    /// <summary>Cultures the app serves (e.g. <c>en</c>, <c>pt-BR</c>).</summary>
    property SupportedCultures: TArray<string> read FSupportedCultures write FSupportedCultures;
    /// <summary>Shared string catalog (optional; localization still sets culture without it).</summary>
    property Catalog: TResourceStringCatalog read FCatalog write FCatalog;
    property OwnsCatalog: Boolean read FOwnsCatalog write FOwnsCatalog;
    /// <summary>Query keys that override Accept-Language (default <c>culture</c>, <c>lang</c>).</summary>
    property QueryKeys: TArray<string> read FQueryKeys write FQueryKeys;
    /// <summary>When True (default), sets response <c>Content-Language</c>.</summary>
    property SetContentLanguage: Boolean read FSetContentLanguage write FSetContentLanguage;
  end;

  /// <summary>
  ///   Negotiates culture from query / Accept-Language, stores it on the context,
  ///   and attaches an <see cref="IStringLocalizer"/> when a catalog is configured.
  /// </summary>
  TRequestLocalizationMiddleware = class(TMiddleware)
  private
    FOptions: TRequestLocalizationOptions;
    FOwnsOptions: Boolean;
    function ResolveCulture(AContext: IHttpContext): string;
  public
    constructor Create(AOptions: TRequestLocalizationOptions; AOwnsOptions: Boolean = True);
    destructor Destroy; override;
    procedure Invoke(AContext: IHttpContext; ANext: TRequestDelegate); override;
  end;

  /// <summary>Helpers to read culture / localizer from <see cref="IHttpContext"/>.</summary>
  THttpContextI18n = class
  public
    class function Culture(AContext: IHttpContext; const ADefault: string = 'en'): string; static;
    class function Localizer(AContext: IHttpContext): IStringLocalizer; static;
    class function T(AContext: IHttpContext; const AKey: string): string; static;
    class function Format(AContext: IHttpContext; const AKey: string;
      const Args: array of const): string; static;
    /// <summary>
    ///   SSR hook: copies <c>Culture</c> and a localizer proxy key into view data
    ///   so templates can read <c>Culture</c> / call into request strings.
    /// </summary>
    class procedure ApplyToViewData(AContext: IHttpContext; AViewData: IViewData); static;
  end;

  /// <summary>Application builder extensions for request localization.</summary>
  TApplicationBuilderI18nExtensions = class
  public
    class function UseRequestLocalization(ABuilder: IApplicationBuilder;
      AOptions: TRequestLocalizationOptions): IApplicationBuilder; overload; static;
    class function UseRequestLocalization(ABuilder: IApplicationBuilder;
      AConfigure: TProc<TRequestLocalizationOptions>): IApplicationBuilder; overload; static;
  end;

implementation

{ TRequestLocalizationOptions }

constructor TRequestLocalizationOptions.Create;
begin
  inherited Create;
  FDefaultCulture := 'en';
  FSupportedCultures := TArray<string>.Create('en');
  FQueryKeys := TArray<string>.Create('culture', 'lang');
  FSetContentLanguage := True;
  FOwnsCatalog := False;
end;

destructor TRequestLocalizationOptions.Destroy;
begin
  if FOwnsCatalog then
    FCatalog.Free;
  inherited;
end;

{ TRequestLocalizationMiddleware }

constructor TRequestLocalizationMiddleware.Create(AOptions: TRequestLocalizationOptions;
  AOwnsOptions: Boolean);
begin
  inherited Create;
  FOptions := AOptions;
  FOwnsOptions := AOwnsOptions;
end;

destructor TRequestLocalizationMiddleware.Destroy;
begin
  if FOwnsOptions then
    FOptions.Free;
  inherited;
end;

function TRequestLocalizationMiddleware.ResolveCulture(AContext: IHttpContext): string;
var
  Key, Q: string;
  Header: string;
begin
  // 1) Query override
  for Key in FOptions.QueryKeys do
  begin
    if AContext.Request.Query <> nil then
      Q := AContext.Request.Query.GetValue(Key)
    else
      Q := '';
    if Q <> '' then
    begin
      Result := TAcceptLanguage.Negotiate(Q, FOptions.SupportedCultures, FOptions.DefaultCulture);
      Exit;
    end;
  end;
  // 2) Accept-Language
  if AContext.Request.Headers <> nil then
    Header := AContext.Request.Headers.GetValue('Accept-Language')
  else
    Header := '';
  Result := TAcceptLanguage.Negotiate(Header, FOptions.SupportedCultures, FOptions.DefaultCulture);
end;

procedure TRequestLocalizationMiddleware.Invoke(AContext: IHttpContext; ANext: TRequestDelegate);
var
  Culture: string;
  Loc: IStringLocalizer;
begin
  Culture := ResolveCulture(AContext);
  AContext.Items.AddOrSetValue(DextCultureItemKey, TValue.From<string>(Culture));

  if FOptions.Catalog <> nil then
  begin
    Loc := TStringLocalizer.Create(FOptions.Catalog, False, FOptions.DefaultCulture);
    Loc.Culture := Culture;
    AContext.Items.AddOrSetValue(DextLocalizerItemKey, TValue.From<IStringLocalizer>(Loc));
  end;

  if FOptions.SetContentLanguage then
    AContext.Response.Headers.AddOrSetValue('Content-Language', Culture);

  ANext(AContext);
end;

{ THttpContextI18n }

class function THttpContextI18n.Culture(AContext: IHttpContext; const ADefault: string): string;
var
  V: TValue;
begin
  Result := ADefault;
  if (AContext = nil) or not AContext.Items.TryGetValue(DextCultureItemKey, V) then
    Exit;
  if not V.IsEmpty then
    Result := V.AsString;
end;

class function THttpContextI18n.Localizer(AContext: IHttpContext): IStringLocalizer;
var
  V: TValue;
begin
  Result := nil;
  if (AContext = nil) or not AContext.Items.TryGetValue(DextLocalizerItemKey, V) then
    Exit;
  if not V.IsEmpty then
    Result := V.AsType<IStringLocalizer>;
end;

class function THttpContextI18n.T(AContext: IHttpContext; const AKey: string): string;
var
  Loc: IStringLocalizer;
begin
  Loc := Localizer(AContext);
  if Loc <> nil then
    Result := Loc.Get(AKey)
  else
    Result := AKey;
end;

class function THttpContextI18n.Format(AContext: IHttpContext; const AKey: string;
  const Args: array of const): string;
var
  Loc: IStringLocalizer;
begin
  Loc := Localizer(AContext);
  if Loc <> nil then
    Result := Loc.Format(AKey, Args)
  else
    Result := FormatMessageTemplate(AKey, Args);
end;

class procedure THttpContextI18n.ApplyToViewData(AContext: IHttpContext; AViewData: IViewData);
var
  Loc: IStringLocalizer;
begin
  if AViewData = nil then
    Exit;
  AViewData.SetValue('Culture', Culture(AContext));
  Loc := Localizer(AContext);
  if Loc <> nil then
    AViewData.SetValue('Localizer', TValue.From<IStringLocalizer>(Loc));
end;

{ TApplicationBuilderI18nExtensions }

class function TApplicationBuilderI18nExtensions.UseRequestLocalization(
  ABuilder: IApplicationBuilder; AOptions: TRequestLocalizationOptions): IApplicationBuilder;
begin
  Result := ABuilder.UseMiddleware(TRequestLocalizationMiddleware.Create(AOptions, True));
end;

class function TApplicationBuilderI18nExtensions.UseRequestLocalization(
  ABuilder: IApplicationBuilder; AConfigure: TProc<TRequestLocalizationOptions>): IApplicationBuilder;
var
  Options: TRequestLocalizationOptions;
begin
  Options := TRequestLocalizationOptions.Create;
  if Assigned(AConfigure) then
    AConfigure(Options);
  Result := UseRequestLocalization(ABuilder, Options);
end;

end.
