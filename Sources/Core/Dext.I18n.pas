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
unit Dext.I18n;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.Classes,
  System.JSON,
  System.Generics.Collections,
  System.IOUtils,
  System.StrUtils;

type
  /// <summary>Parsed BCP 47-ish culture tag (e.g. <c>pt-BR</c>).</summary>
  TCultureInfo = record
    Name: string;
    Language: string;
    class function Create(const AName: string): TCultureInfo; static;
    class function Parse(const ATag: string): TCultureInfo; static;
    function IsEmpty: Boolean;
  end;

  /// <summary>In-memory string catalog keyed by culture then message key.</summary>
  TResourceStringCatalog = class
  private
    FMap: TObjectDictionary<string, TDictionary<string, string>>;
    function CultureMap(const ACulture: string; ACreate: Boolean): TDictionary<string, string>;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Clear;
    procedure Add(const ACulture, AKey, AValue: string);
    procedure LoadFromJson(const AJson: string);
    procedure LoadFromJsonFile(const APath: string);
    function TryGet(const ACulture, AKey: string; out AValue: string): Boolean;
    function Get(const ACulture, AKey: string; const AFallbackCulture: string = 'en'): string;
    function Format(const ACulture, AKey: string; const Args: array of const;
      const AFallbackCulture: string = 'en'): string;
    function Cultures: TArray<string>;
  end;

  /// <summary>Resolves localized strings for the active culture.</summary>
  IStringLocalizer = interface
    ['{A7C2E91B-4D55-4F1A-9B3E-2E8F0C1D4A77}']
    function GetCulture: string;
    procedure SetCulture(const ACulture: string);
    function Get(const AKey: string): string; overload;
    function Get(const AKey, ACulture: string): string; overload;
    function Format(const AKey: string; const Args: array of const): string;
    property Culture: string read GetCulture write SetCulture;
  end;

  /// <summary>Default <see cref="IStringLocalizer"/> over a <see cref="TResourceStringCatalog"/>.</summary>
  TStringLocalizer = class(TInterfacedObject, IStringLocalizer)
  private
    FCatalog: TResourceStringCatalog;
    FOwnsCatalog: Boolean;
    FCulture: string;
    FFallbackCulture: string;
  protected
    function GetCulture: string;
    procedure SetCulture(const ACulture: string);
  public
    constructor Create(ACatalog: TResourceStringCatalog; AOwnsCatalog: Boolean = False;
      const AFallbackCulture: string = 'en');
    destructor Destroy; override;
    function Get(const AKey: string): string; overload;
    function Get(const AKey, ACulture: string): string; overload;
    function Format(const AKey: string; const Args: array of const): string;
  end;

  /// <summary>Accept-Language negotiation helpers.</summary>
  TAcceptLanguage = class
  public
    /// <summary>
    ///   Picks the best culture from an Accept-Language header against
    ///   <c>ASupported</c>. Falls back to <c>ADefault</c>.
    /// </summary>
    class function Negotiate(const AHeader: string;
      const ASupported: TArray<string>; const ADefault: string = 'en'): string; static;
  end;

  /// <summary>Replaces <c>{0}</c>, <c>{1}</c>, … in a template.</summary>
  function FormatMessageTemplate(const ATemplate: string; const Args: array of const): string;

implementation

function ArgToString(const AArg: TVarRec): string;
begin
  case AArg.VType of
    vtInteger: Result := IntToStr(AArg.VInteger);
    vtBoolean: Result := BoolToStr(AArg.VBoolean, True);
    vtChar: Result := string(AArg.VChar);
    vtExtended: Result := FloatToStr(AArg.VExtended^);
    vtString: Result := string(AArg.VString^);
    vtPChar: Result := string(AArg.VPChar);
    vtAnsiString: Result := string(AnsiString(AArg.VAnsiString));
    vtCurrency: Result := CurrToStr(AArg.VCurrency^);
    vtWideString: Result := WideString(AArg.VWideString);
    vtInt64: Result := IntToStr(AArg.VInt64^);
    vtUnicodeString: Result := string(AArg.VUnicodeString);
  else
    Result := '';
  end;
end;

function FormatMessageTemplate(const ATemplate: string; const Args: array of const): string;
var
  i: Integer;
begin
  Result := ATemplate;
  for i := 0 to High(Args) do
    Result := StringReplace(Result, '{' + IntToStr(i) + '}', ArgToString(Args[i]),
      [rfReplaceAll]);
end;

{ TCultureInfo }

class function TCultureInfo.Create(const AName: string): TCultureInfo;
begin
  Result := Parse(AName);
end;

class function TCultureInfo.Parse(const ATag: string): TCultureInfo;
var
  Tag, Lang: string;
  Dash: Integer;
begin
  Result.Name := '';
  Result.Language := '';
  Tag := Trim(ATag);
  if Tag = '' then
    Exit;
  // Drop ;q=…
  if Tag.Contains(';') then
    Tag := Trim(Tag.Substring(0, Tag.IndexOf(';')));
  if Tag = '*' then
    Exit;
  Result.Name := Tag;
  Dash := Tag.IndexOf('-');
  if Dash > 0 then
    Lang := Tag.Substring(0, Dash)
  else
    Lang := Tag;
  Result.Language := Lang.ToLower;
  // Normalize region casing: pt-br → pt-BR
  if Dash > 0 then
    Result.Name := Result.Language + '-' + Tag.Substring(Dash + 1).ToUpper
  else
    Result.Name := Result.Language;
end;

function TCultureInfo.IsEmpty: Boolean;
begin
  Result := Name = '';
end;

{ TResourceStringCatalog }

constructor TResourceStringCatalog.Create;
begin
  inherited Create;
  FMap := TObjectDictionary<string, TDictionary<string, string>>.Create([doOwnsValues]);
end;

destructor TResourceStringCatalog.Destroy;
begin
  FMap.Free;
  inherited;
end;

procedure TResourceStringCatalog.Clear;
begin
  FMap.Clear;
end;

function TResourceStringCatalog.CultureMap(const ACulture: string;
  ACreate: Boolean): TDictionary<string, string>;
var
  Key: string;
begin
  Key := TCultureInfo.Parse(ACulture).Name;
  if Key = '' then
    Key := 'en';
  if not FMap.TryGetValue(Key, Result) then
  begin
    if not ACreate then
      Exit(nil);
    Result := TDictionary<string, string>.Create;
    FMap.Add(Key, Result);
  end;
end;

procedure TResourceStringCatalog.Add(const ACulture, AKey, AValue: string);
var
  Map: TDictionary<string, string>;
begin
  Map := CultureMap(ACulture, True);
  Map.AddOrSetValue(AKey, AValue);
end;

procedure TResourceStringCatalog.LoadFromJson(const AJson: string);
var
  Root, CultureObj: TJSONObject;
  Pair, KeyPair: TJSONPair;
  Culture: string;
begin
  Root := TJSONObject.ParseJSONValue(AJson) as TJSONObject;
  if Root = nil then
    raise Exception.Create('i18n catalog JSON must be an object of cultures');
  try
    for Pair in Root do
    begin
      Culture := Pair.JsonString.Value;
      CultureObj := Pair.JsonValue as TJSONObject;
      if CultureObj = nil then
        Continue;
      for KeyPair in CultureObj do
        Add(Culture, KeyPair.JsonString.Value, KeyPair.JsonValue.Value);
    end;
  finally
    Root.Free;
  end;
end;

procedure TResourceStringCatalog.LoadFromJsonFile(const APath: string);
begin
  LoadFromJson(TFile.ReadAllText(APath, TEncoding.UTF8));
end;

function TResourceStringCatalog.TryGet(const ACulture, AKey: string;
  out AValue: string): Boolean;
var
  Map: TDictionary<string, string>;
  Cult: TCultureInfo;
begin
  Result := False;
  AValue := '';
  Cult := TCultureInfo.Parse(ACulture);
  Map := CultureMap(Cult.Name, False);
  if (Map <> nil) and Map.TryGetValue(AKey, AValue) then
    Exit(True);
  // Language-only fallback: pt-BR → pt
  if (Cult.Language <> '') and not SameText(Cult.Name, Cult.Language) then
  begin
    Map := CultureMap(Cult.Language, False);
    if (Map <> nil) and Map.TryGetValue(AKey, AValue) then
      Exit(True);
  end;
end;

function TResourceStringCatalog.Get(const ACulture, AKey: string;
  const AFallbackCulture: string): string;
begin
  if TryGet(ACulture, AKey, Result) then
    Exit;
  if (AFallbackCulture <> '') and not SameText(AFallbackCulture, ACulture) then
    if TryGet(AFallbackCulture, AKey, Result) then
      Exit;
  Result := AKey;
end;

function TResourceStringCatalog.Format(const ACulture, AKey: string;
  const Args: array of const; const AFallbackCulture: string): string;
begin
  Result := FormatMessageTemplate(Get(ACulture, AKey, AFallbackCulture), Args);
end;

function TResourceStringCatalog.Cultures: TArray<string>;
begin
  Result := FMap.Keys.ToArray;
end;

{ TStringLocalizer }

constructor TStringLocalizer.Create(ACatalog: TResourceStringCatalog;
  AOwnsCatalog: Boolean; const AFallbackCulture: string);
begin
  inherited Create;
  FCatalog := ACatalog;
  FOwnsCatalog := AOwnsCatalog;
  FFallbackCulture := AFallbackCulture;
  FCulture := AFallbackCulture;
end;

destructor TStringLocalizer.Destroy;
begin
  if FOwnsCatalog then
    FCatalog.Free;
  inherited;
end;

function TStringLocalizer.GetCulture: string;
begin
  Result := FCulture;
end;

procedure TStringLocalizer.SetCulture(const ACulture: string);
begin
  FCulture := TCultureInfo.Parse(ACulture).Name;
  if FCulture = '' then
    FCulture := FFallbackCulture;
end;

function TStringLocalizer.Get(const AKey: string): string;
begin
  Result := FCatalog.Get(FCulture, AKey, FFallbackCulture);
end;

function TStringLocalizer.Get(const AKey, ACulture: string): string;
begin
  Result := FCatalog.Get(ACulture, AKey, FFallbackCulture);
end;

function TStringLocalizer.Format(const AKey: string; const Args: array of const): string;
begin
  Result := FCatalog.Format(FCulture, AKey, Args, FFallbackCulture);
end;

{ TAcceptLanguage }

type
  TLangCandidate = record
    Tag: string;
    Q: Double;
  end;

class function TAcceptLanguage.Negotiate(const AHeader: string;
  const ASupported: TArray<string>; const ADefault: string): string;
var
  Parts: TArray<string>;
  Part, Tag, QPart: string;
  Candidates: TArray<TLangCandidate>;
  Cand: TLangCandidate;
  i, j: Integer;
  Q: Double;
  SupportedNorm: TArray<string>;
  Cult: TCultureInfo;
  BestQ: Double;
  Best: string;

  function IsSupported(const AName: string): string;
  var
    S: string;
    C: TCultureInfo;
  begin
    Result := '';
    C := TCultureInfo.Parse(AName);
    for S in SupportedNorm do
      if SameText(S, C.Name) then
        Exit(S);
    // language-only match against supported (en matches en-US if only en listed, or reverse)
    for S in SupportedNorm do
      if SameText(TCultureInfo.Parse(S).Language, C.Language) then
        Exit(S);
  end;

begin
  if Length(ASupported) = 0 then
    Exit(ADefault);

  SetLength(SupportedNorm, Length(ASupported));
  for i := 0 to High(ASupported) do
    SupportedNorm[i] := TCultureInfo.Parse(ASupported[i]).Name;

  if Trim(AHeader) = '' then
    Exit(TCultureInfo.Parse(ADefault).Name);

  Parts := AHeader.Split([',']);
  SetLength(Candidates, 0);
  for Part in Parts do
  begin
    Tag := Trim(Part);
    if Tag = '' then
      Continue;
    Q := 1.0;
    if Tag.Contains(';') then
    begin
      QPart := Trim(Tag.Substring(Tag.IndexOf(';') + 1));
      Tag := Trim(Tag.Substring(0, Tag.IndexOf(';')));
      if QPart.StartsWith('q=', True) then
        Q := StrToFloatDef(StringReplace(QPart.Substring(2), ',', '.', []), 0);
    end;
    Cand.Tag := Tag;
    Cand.Q := Q;
    Candidates := Candidates + [Cand];
  end;

  // Sort by q descending (simple insertion)
  for i := 0 to High(Candidates) - 1 do
    for j := i + 1 to High(Candidates) do
      if Candidates[j].Q > Candidates[i].Q then
      begin
        Cand := Candidates[i];
        Candidates[i] := Candidates[j];
        Candidates[j] := Cand;
      end;

  Best := '';
  BestQ := -1;
  for Cand in Candidates do
  begin
    Cult := TCultureInfo.Parse(Cand.Tag);
    if Cult.IsEmpty and (Cand.Tag <> '*') then
      Continue;
    Tag := IsSupported(Cult.Name);
    if (Tag = '') and (Cand.Tag = '*') and (Length(SupportedNorm) > 0) then
      Tag := SupportedNorm[0];
    if (Tag <> '') and (Cand.Q > BestQ) then
    begin
      BestQ := Cand.Q;
      Best := Tag;
    end;
  end;

  if Best <> '' then
    Result := Best
  else
    Result := TCultureInfo.Parse(ADefault).Name;
end;

end.
