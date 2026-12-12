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
{           software distributed under the LICENSE is distributed on an     }
{           "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND,    }
{           either express or implied. See the License for the specific     }
{           language governing permissions and limitations under the        }
{           License.                                                        }
{                                                                           }
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-11-15                                                      }
{                                                                           }
{  S84 — OData query options mapped onto DataAPI / ISpecification.          }
{                                                                           }
{***************************************************************************}
unit Dext.Web.DataApi.OData;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  Dext.Specifications.Interfaces;

type
  /// <summary>Resolves a client property token to the entity property name.</summary>
  TOdataPropertyResolver = reference to function(const AName: string): string;

  /// <summary>Translates OData <c>$filter</c> operators into TFilterParser syntax.</summary>
  TOdataFilterTranslator = class
  public
    /// <summary>
    ///   Converts <c>contains(Name,'Ada')</c> / <c>startswith</c> / <c>endswith</c>
    ///   into <c>LIKE</c> patterns, then maps <c>eq/ne/gt/…</c> to legacy operators.
    /// </summary>
    class function ToLegacyFilter(const AOdataFilter: string): string; static;
  end;

  /// <summary>Applies OData query options onto a specification.</summary>
  TOdataQuery = class
  public
    /// <summary>True when <paramref name="AValue"/> is an OData true literal.</summary>
    class function IsTrueLiteral(const AValue: string): Boolean; static;
    /// <summary>
    ///   Wraps a JSON array payload as <c>{"@odata.count":N,"value":[…]}</c>.
    /// </summary>
    class function WrapCountPayload(ACount: Integer; const AValueJson: string): string; static;
    /// <summary>
    ///   Handles <c>$top</c>, <c>$skip</c>, <c>$filter</c>, <c>$orderby</c>,
    ///   <c>$select</c>, <c>$expand</c>, and <c>$count</c>. Returns True when the
    ///   key was an OData option (caller should skip legacy handling for that key).
    ///   When <c>$count=true</c>, sets <paramref name="AWantCount"/>.
    /// </summary>
    class function TryApplyParam(const AKey, AValue: string; const ASpec: ISpecification;
      const AResolve: TOdataPropertyResolver; AMaxPageSize: Integer;
      var AWantCount: Boolean): Boolean; overload; static;
    class function TryApplyParam(const AKey, AValue: string; const ASpec: ISpecification;
      const AResolve: TOdataPropertyResolver; AMaxPageSize: Integer): Boolean; overload; static;
  end;

implementation

uses
  System.RegularExpressions,
  Dext.Specifications.Parser,
  Dext.Specifications.OrderBy;

function ReplaceWord(const AText, AWord, AReplacement: string): string;
begin
  Result := TRegEx.Replace(AText, '\b' + AWord + '\b', AReplacement, [roIgnoreCase]);
end;

function ExpandStringFunction(const AFilter, AFuncName, ALeftWild, ARightWild: string): string;
var
  Pattern: string;
  Matches: TMatchCollection;
  Match: TMatch;
  Field, Literal, Replacement: string;
  I: Integer;
begin
  // contains(Name,'Ada') / startswith(Name,'Ad') / endswith(Name,'a')
  Pattern := AFuncName + '\s*\(\s*([A-Za-z_][\w\.]*)\s*,\s*''((?:''''|[^''])*)''\s*\)';
  Result := AFilter;
  Matches := TRegEx.Matches(Result, Pattern, [roIgnoreCase]);
  // Replace from the end so earlier offsets stay valid.
  for I := Matches.Count - 1 downto 0 do
  begin
    Match := Matches[I];
    Field := Match.Groups[1].Value;
    Literal := StringReplace(Match.Groups[2].Value, '''''', '''', [rfReplaceAll]);
    Replacement := Field + ' LIKE ''' + ALeftWild + Literal + ARightWild + '''';
    Result := Copy(Result, 1, Match.Index - 1) + Replacement +
      Copy(Result, Match.Index + Match.Length, MaxInt);
  end;
end;

{ TOdataFilterTranslator }

class function TOdataFilterTranslator.ToLegacyFilter(const AOdataFilter: string): string;
begin
  Result := Trim(AOdataFilter);
  if Result = '' then
    Exit;

  Result := ExpandStringFunction(Result, 'contains', '%', '%');
  Result := ExpandStringFunction(Result, 'startswith', '', '%');
  Result := ExpandStringFunction(Result, 'endswith', '%', '');

  Result := ReplaceWord(Result, 'eq', '=');
  Result := ReplaceWord(Result, 'ne', '<>');
  Result := ReplaceWord(Result, 'gt', '>');
  Result := ReplaceWord(Result, 'ge', '>=');
  Result := ReplaceWord(Result, 'lt', '<');
  Result := ReplaceWord(Result, 'le', '<=');
  Result := ReplaceWord(Result, 'and', 'AND');
  Result := ReplaceWord(Result, 'or', 'OR');
  Result := ReplaceWord(Result, 'not', 'NOT');
end;

{ TOdataQuery }

class function TOdataQuery.IsTrueLiteral(const AValue: string): Boolean;
var
  V: string;
begin
  V := Trim(AValue).ToLower;
  Result := (V = 'true') or (V = '1');
end;

class function TOdataQuery.WrapCountPayload(ACount: Integer; const AValueJson: string): string;
var
  ValuePart: string;
begin
  ValuePart := Trim(AValueJson);
  if ValuePart = '' then
    ValuePart := '[]';
  Result := Format('{"@odata.count":%d,"value":%s}', [ACount, ValuePart]);
end;

class function TOdataQuery.TryApplyParam(const AKey, AValue: string; const ASpec: ISpecification;
  const AResolve: TOdataPropertyResolver; AMaxPageSize: Integer): Boolean;
var
  WantCount: Boolean;
begin
  WantCount := False;
  Result := TryApplyParam(AKey, AValue, ASpec, AResolve, AMaxPageSize, WantCount);
end;

class function TOdataQuery.TryApplyParam(const AKey, AValue: string; const ASpec: ISpecification;
  const AResolve: TOdataPropertyResolver; AMaxPageSize: Integer;
  var AWantCount: Boolean): Boolean;
var
  Key: string;
  LimitValue: Integer;
  LegacyFilter: string;
  Expr: IExpression;
  Parts: TArray<string>;
  Part: string;
  Trimmed: string;
  Field: string;
  Ascending: Boolean;
  Tokens: TArray<string>;
  Resolved: string;
begin
  Result := False;
  Key := AKey.Trim;
  if (Key = '') or (Key[1] <> '$') then
    Exit;

  Result := True;
  if SameText(Key, '$top') then
  begin
    LimitValue := StrToIntDef(AValue, 50);
    if (AMaxPageSize > 0) and (LimitValue > AMaxPageSize) then
      LimitValue := AMaxPageSize;
    if LimitValue < 0 then
      LimitValue := 0;
    ASpec.Take(LimitValue);
  end
  else if SameText(Key, '$skip') then
    ASpec.Skip(StrToIntDef(AValue, 0))
  else if SameText(Key, '$filter') then
  begin
    LegacyFilter := TOdataFilterTranslator.ToLegacyFilter(AValue);
    if LegacyFilter <> '' then
    begin
      Expr := TFilterParser.Parse(LegacyFilter);
      if Expr <> nil then
        ASpec.Where(Expr);
    end;
  end
  else if SameText(Key, '$orderby') then
  begin
    Parts := AValue.Split([',']);
    for Part in Parts do
    begin
      Trimmed := Trim(Part);
      if Trimmed = '' then
        Continue;
      Tokens := Trimmed.Split([' ']);
      Field := Trim(Tokens[0]);
      Ascending := True;
      if (Length(Tokens) > 1) and SameText(Trim(Tokens[1]), 'desc') then
        Ascending := False;
      if Assigned(AResolve) then
      begin
        Resolved := AResolve(Field);
        if Resolved <> '' then
          Field := Resolved;
      end;
      ASpec.OrderBy(TOrderBy.Create(Field, Ascending));
    end;
  end
  else if SameText(Key, '$select') then
  begin
    Parts := AValue.Split([',']);
    for Part in Parts do
    begin
      Field := Trim(Part);
      if Field = '' then
        Continue;
      if Assigned(AResolve) then
      begin
        Resolved := AResolve(Field);
        if Resolved <> '' then
          Field := Resolved;
      end;
      ASpec.Select(Field);
    end;
  end
  else if SameText(Key, '$expand') then
  begin
    Parts := AValue.Split([',']);
    for Part in Parts do
    begin
      Field := Trim(Part);
      if Field <> '' then
        ASpec.Include(Field);
    end;
  end
  else if SameText(Key, '$count') then
  begin
    if IsTrueLiteral(AValue) then
      AWantCount := True;
  end;
end;

end.
