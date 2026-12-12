{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
unit Dext.Web.I18n.Tests;

{$I Dext.inc}

interface

uses
  Dext.Testing.Attributes;

type
  [TestFixture('i18n web')]
  TDextWebI18nTests = class
  public
    [Test]
    procedure Middleware_SetsCultureFromAcceptLanguage;
    [Test]
    procedure Middleware_QueryOverridesAcceptLanguage;
    [Test]
    procedure ApplyToViewData_CopiesCultureAndLocalizer;
  end;

implementation

uses
  System.SysUtils,
  System.Rtti,
  Dext.Assertions,
  Dext.Collections,
  Dext.Collections.Dict,
  Dext.I18n,
  Dext.Web.I18n,
  Dext.Web.Interfaces,
  Dext.Web.Mocks,
  Dext.Web.View;

procedure TDextWebI18nTests.Middleware_SetsCultureFromAcceptLanguage;
var
  Opts: TRequestLocalizationOptions;
  Mw: TRequestLocalizationMiddleware;
  Headers: IStringDictionary;
  Ctx: IHttpContext;
  NextCalled: Boolean;
begin
  Opts := TRequestLocalizationOptions.Create;
  Opts.SupportedCultures := TArray<string>.Create('en', 'pt-BR');
  Opts.DefaultCulture := 'en';
  Opts.Catalog := TResourceStringCatalog.Create;
  Opts.OwnsCatalog := True;
  Opts.Catalog.Add('pt-BR', 'hello', 'Olá');
  Opts.Catalog.Add('en', 'hello', 'Hello');

  Headers := TCollections.CreateStringDictionary(True);
  Headers.AddOrSetValue('Accept-Language', 'pt-BR,en;q=0.8');
  Ctx := TMockFactory.CreateHttpContextWithHeaders('', Headers);
  NextCalled := False;

  Mw := TRequestLocalizationMiddleware.Create(Opts, True);
  try
    Mw.Invoke(Ctx,
      procedure(AContext: IHttpContext)
      begin
        NextCalled := True;
        Dext.Assertions.Should(THttpContextI18n.Culture(AContext)).Be('pt-BR');
        Dext.Assertions.Should(THttpContextI18n.T(AContext, 'hello')).Be('Olá');
        Dext.Assertions.Should(AContext.Response.Headers['Content-Language']).Be('pt-BR');
      end);
  finally
    Mw.Free;
  end;
  Dext.Assertions.Should(NextCalled).BeTrue;
end;

procedure TDextWebI18nTests.Middleware_QueryOverridesAcceptLanguage;
var
  Opts: TRequestLocalizationOptions;
  Mw: TRequestLocalizationMiddleware;
  Headers: IStringDictionary;
  Ctx: IHttpContext;
begin
  Opts := TRequestLocalizationOptions.Create;
  Opts.SupportedCultures := TArray<string>.Create('en', 'pt-BR');
  Opts.DefaultCulture := 'en';
  Headers := TCollections.CreateStringDictionary(True);
  Headers.AddOrSetValue('Accept-Language', 'pt-BR');
  Ctx := TMockFactory.CreateHttpContextWithHeaders('culture=en', Headers);
  Mw := TRequestLocalizationMiddleware.Create(Opts, True);
  try
    Mw.Invoke(Ctx,
      procedure(AContext: IHttpContext)
      begin
        Dext.Assertions.Should(THttpContextI18n.Culture(AContext)).Be('en');
      end);
  finally
    Mw.Free;
  end;
end;

procedure TDextWebI18nTests.ApplyToViewData_CopiesCultureAndLocalizer;
var
  Opts: TRequestLocalizationOptions;
  Mw: TRequestLocalizationMiddleware;
  Headers: IStringDictionary;
  Ctx: IHttpContext;
  VD: IViewData;
  Loc: IStringLocalizer;
begin
  Opts := TRequestLocalizationOptions.Create;
  Opts.SupportedCultures := TArray<string>.Create('en', 'pt-BR');
  Opts.Catalog := TResourceStringCatalog.Create;
  Opts.OwnsCatalog := True;
  Opts.Catalog.Add('pt-BR', 'hello', 'Olá');
  Headers := TCollections.CreateStringDictionary(True);
  Headers.AddOrSetValue('Accept-Language', 'pt-BR');
  Ctx := TMockFactory.CreateHttpContextWithHeaders('', Headers);
  Mw := TRequestLocalizationMiddleware.Create(Opts, True);
  try
    Mw.Invoke(Ctx,
      procedure(AContext: IHttpContext)
      begin
        VD := TViewData.Create;
        THttpContextI18n.ApplyToViewData(AContext, VD);
        Dext.Assertions.Should(VD.GetValue('Culture').AsString).Be('pt-BR');
        Loc := VD.GetValue('Localizer').AsType<IStringLocalizer>;
        Dext.Assertions.Should(Loc <> nil).BeTrue;
        Dext.Assertions.Should(Loc.Get('hello')).Be('Olá');
      end);
  finally
    Mw.Free;
  end;
end;

end.
