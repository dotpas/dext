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
    ///   Converts <c>Age eq 18 and Name eq 'Ada'</c> into
    ///   <c>Age = 18 AND Name = 'Ada'</c> for <see cref="TFilterParser"/>.
    /// </summary>
    class function ToLegacyFilter(const AOdataFilter: string): string; static;
  end;

  /// <summary>Applies OData query options onto a specification.</summary>
  TOdataQuery = class
  public
    /// <summary>
    ///   Handles <c>$top</c>, <c>$skip</c>, <c>$filter</c>, <c>$orderby</c>,
    ///   <c>$select</c>, and <c>$expand</c>. Returns True when the key was an
    ///   OData option (caller should skip legacy handling for that key).
    /// </summary>
    class function TryApplyParam(const AKey, AValue: string; const ASpec: ISpecification;
      const AResolve: TOdataPropertyResolver; AMaxPageSize: Integer): Boolean; static;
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

{ TOdataFilterTranslator }

class function TOdataFilterTranslator.ToLegacyFilter(const AOdataFilter: string): string;
begin
  Result := Trim(AOdataFilter);
  if Result = '' then
    Exit;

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

class function TOdataQuery.TryApplyParam(const AKey, AValue: string; const ASpec: ISpecification;
  const AResolve: TOdataPropertyResolver; AMaxPageSize: Integer): Boolean;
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
  end;
  // $count deferred — list handler still returns the page payload only
end;

end.
