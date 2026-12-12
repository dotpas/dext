{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
unit Dext.I18n.Tests;

{$I Dext.inc}

interface

uses
  Dext.Testing.Attributes;

type
  [TestFixture('i18n core')]
  TDextI18nTests = class
  public
    [Test]
    procedure CultureInfo_Parse_NormalizesRegion;
    [Test]
    procedure AcceptLanguage_NegotiatesPreferredSupported;
    [Test]
    procedure AcceptLanguage_FallsBackToDefault;
    [Test]
    procedure Catalog_LoadsJsonAndFormats;
    [Test]
    procedure Catalog_FallsBackLanguageThenDefault;
    [Test]
    procedure StringLocalizer_UsesActiveCulture;
  end;

implementation

uses
  System.SysUtils,
  Dext.Assertions,
  Dext.I18n;

procedure TDextI18nTests.CultureInfo_Parse_NormalizesRegion;
var
  C: TCultureInfo;
begin
  C := TCultureInfo.Parse('pt-br');
  Dext.Assertions.Should(C.Name).Be('pt-BR');
  Dext.Assertions.Should(C.Language).Be('pt');
  C := TCultureInfo.Parse('en-US;q=0.8');
  Dext.Assertions.Should(C.Name).Be('en-US');
end;

procedure TDextI18nTests.AcceptLanguage_NegotiatesPreferredSupported;
var
  Chosen: string;
begin
  Chosen := TAcceptLanguage.Negotiate(
    'fr-FR,pt-BR;q=0.9,en;q=0.8',
    TArray<string>.Create('en', 'pt-BR'),
    'en');
  Dext.Assertions.Should(Chosen).Be('pt-BR');
end;

procedure TDextI18nTests.AcceptLanguage_FallsBackToDefault;
begin
  Dext.Assertions.Should(
    TAcceptLanguage.Negotiate('de-DE,fr;q=0.9',
      TArray<string>.Create('en', 'pt-BR'), 'en')).Be('en');
end;

procedure TDextI18nTests.Catalog_LoadsJsonAndFormats;
var
  Cat: TResourceStringCatalog;
begin
  Cat := TResourceStringCatalog.Create;
  try
    Cat.LoadFromJson(
      '{"en":{"hello":"Hello","welcome":"Welcome, {0}"},' +
      '"pt-BR":{"hello":"Olá","welcome":"Bem-vindo, {0}"}}');
    Dext.Assertions.Should(Cat.Get('en', 'hello')).Be('Hello');
    Dext.Assertions.Should(Cat.Get('pt-BR', 'hello')).Be('Olá');
    Dext.Assertions.Should(Cat.Format('pt-BR', 'welcome', ['Cesar'])).Be('Bem-vindo, Cesar');
  finally
    Cat.Free;
  end;
end;

procedure TDextI18nTests.Catalog_FallsBackLanguageThenDefault;
var
  Cat: TResourceStringCatalog;
begin
  Cat := TResourceStringCatalog.Create;
  try
    Cat.Add('en', 'only-en', 'English only');
    Cat.Add('pt', 'greet', 'Oi');
    Dext.Assertions.Should(Cat.Get('pt-BR', 'greet', 'en')).Be('Oi');
    Dext.Assertions.Should(Cat.Get('pt-BR', 'only-en', 'en')).Be('English only');
    Dext.Assertions.Should(Cat.Get('de', 'missing', 'en')).Be('missing');
  finally
    Cat.Free;
  end;
end;

procedure TDextI18nTests.StringLocalizer_UsesActiveCulture;
var
  Cat: TResourceStringCatalog;
  Loc: IStringLocalizer;
begin
  Cat := TResourceStringCatalog.Create;
  Cat.Add('en', 'bye', 'Bye');
  Cat.Add('pt-BR', 'bye', 'Tchau');
  Loc := TStringLocalizer.Create(Cat, True, 'en');
  Loc.Culture := 'pt-BR';
  Dext.Assertions.Should(Loc.Get('bye')).Be('Tchau');
  Loc.Culture := 'en';
  Dext.Assertions.Should(Loc.Get('bye')).Be('Bye');
end;

end.
