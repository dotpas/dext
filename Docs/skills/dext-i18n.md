---
name: dext-i18n
description: Localize Dext apps with Accept-Language negotiation, JSON catalogs, UseRequestLocalization, and SSR view-data hooks. Use for multi-culture web or desktop strings.
---

# Localization (i18n)

## Catalog

```pascal
uses Dext.I18n;

Catalog := TResourceStringCatalog.Create;
Catalog.LoadFromJson(
  '{"en":{"hello":"Hello","welcome":"Welcome, {0}"},' +
  '"pt-BR":{"hello":"Olá","welcome":"Bem-vindo, {0}"}}');
// or Catalog.LoadFromJsonFile('i18n.json');

Loc := TStringLocalizer.Create(Catalog, True {owns}, 'en');
Loc.Culture := 'pt-BR';
Writeln(Loc.Get('hello'));                 // Olá
Writeln(Loc.Format('welcome', ['Cesar'])); // Bem-vindo, Cesar
```

`TAcceptLanguage.Negotiate` picks the best culture (exact, then language fallback).

## Web middleware

```pascal
uses Dext.I18n, Dext.Web.I18n;

App.UseRequestLocalization(
  procedure(O: TRequestLocalizationOptions)
  begin
    O.DefaultCulture := 'en';
    O.SupportedCultures := TArray<string>.Create('en', 'pt-BR');
    O.Catalog := Catalog;
    O.OwnsCatalog := False;
  end);
```

Per request: `?culture=` / `?lang=` → else `Accept-Language` → `Items['Dext.Culture']` + optional `IStringLocalizer` on `Dext.Localizer` → response `Content-Language`.

```pascal
THttpContextI18n.Culture(Context);
THttpContextI18n.T(Context, 'hello');
THttpContextI18n.ApplyToViewData(Context, ViewData);
```

## JSON shape

```json
{
  "en": { "hello": "Hello", "welcome": "Welcome, {0}" },
  "pt-BR": { "hello": "Olá", "welcome": "Bem-vindo, {0}" }
}
```

Placeholders are `{0}`, `{1}`, … (not `%s`).

## Rules

- Always negotiate against an explicit supported list.
- Do not hard-code UI strings when a catalog key exists.

## Refs

- Book `02-web-framework/i18n.md`
