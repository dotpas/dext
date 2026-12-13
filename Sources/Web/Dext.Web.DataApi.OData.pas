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
    /// <summary>
    ///   Parses nested <c>$expand</c> into Include paths
    ///   (e.g. <c>Orders($expand=Items)</c> → <c>Orders</c>, <c>Orders.Items</c>).
    /// </summary>
    class function ExpandPaths(const AExpand: string): TArray<string>; static;
  end;

  /// <summary>Minimal CSDL / <c>$metadata</c> document builder (MVP).</summary>
  TOdataMetadata = class
  public
    /// <summary>Returns a tiny Edmx skeleton naming <paramref name="AEntitySet"/>.</summary>
    class function BuildCsdl(const AEntitySet, AEntityType: string): string; static;
  end;

  /// <summary>One part of an OData <c>$batch</c> multipart request (MVP).</summary>
  TOdataBatchPart = record
    Method: string;
    Url: string;
    Body: string;
  end;

  /// <summary>Parses a simplified multipart batch body into parts.</summary>
  TOdataBatch = class
  public
    /// <summary>
    ///   Parses lines shaped as <c>METHOD url</c> optionally followed by a body line
    ///   until a blank line. Enough for unit-level batch MVP without full MIME.
    /// </summary>
    class function ParseSimple(const ABody: string): TArray<TOdataBatchPart>; static;
  end;

implementation

uses
  System.RegularExpressions,
  System.Generics.Collections,
  Dext.Specifications.Parser,
  Dext.Specifications.OrderBy;

function ReplaceWord(const AText, AWord, AReplacement: string): string;
begin
  Result := TRegEx.Replace(AText, '\b' + AWord + '\b', AReplacement, [roIgnoreCase]);
end;

function SplitExpandSegments(const AValue: string): TArray<string>;
var
  Parts: TList<string>;
  i, Depth, Start: Integer;
  Ch: Char;
  S: string;
begin
  Parts := TList<string>.Create;
  try
    S := AValue;
    Start := 1;
    Depth := 0;
    for i := 1 to Length(S) do
    begin
      Ch := S[i];
      if Ch = '(' then
        Inc(Depth)
      else if Ch = ')' then
      begin
        if Depth > 0 then
          Dec(Depth);
      end
      else if (Ch = ',') and (Depth = 0) then
      begin
        Parts.Add(Trim(Copy(S, Start, i - Start)));
        Start := i + 1;
      end;
    end;
    if Start <= Length(S) then
      Parts.Add(Trim(Copy(S, Start, MaxInt)));
    Result := Parts.ToArray;
  finally
    Parts.Free;
  end;
end;

function ExpandRootName(const ASegment: string): string;
var
  P: Integer;
begin
  P := Pos('(', ASegment);
  if P > 0 then
    Result := Trim(Copy(ASegment, 1, P - 1))
  else
    Result := Trim(ASegment);
end;

function NestedExpandInner(const ASegment: string): string;
var
  Open, Close, i: Integer;
  Inner: string;
  Marker: string;
  P: Integer;
begin
  Result := '';
  Open := Pos('(', ASegment);
  if Open <= 0 then
    Exit;
  Close := 0;
  for i := Length(ASegment) downto Open + 1 do
    if ASegment[i] = ')' then
    begin
      Close := i;
      Break;
    end;
  if Close <= Open then
    Exit;
  Inner := Copy(ASegment, Open + 1, Close - Open - 1).Trim;
  Marker := '$expand=';
  P := Pos(Marker.ToLower, Inner.ToLower);
  if P <= 0 then
    Exit;
  Result := Trim(Copy(Inner, P + Length(Marker), MaxInt));
end;

procedure CollectExpandPaths(const APrefix, AExpand: string; const AOut: TList<string>);
var
  Segs: TArray<string>;
  Seg, Root, Nested, Path: string;
begin
  Segs := SplitExpandSegments(AExpand);
  for Seg in Segs do
  begin
    Root := ExpandRootName(Seg);
    if Root = '' then
      Continue;
    if APrefix <> '' then
      Path := APrefix + '.' + Root
    else
      Path := Root;
    AOut.Add(Path);
    Nested := NestedExpandInner(Seg);
    if Nested <> '' then
      CollectExpandPaths(Path, Nested, AOut);
  end;
end;

class function TOdataQuery.ExpandPaths(const AExpand: string): TArray<string>;
var
  List: TList<string>;
begin
  List := TList<string>.Create;
  try
    CollectExpandPaths('', AExpand, List);
    Result := List.ToArray;
  finally
    List.Free;
  end;
end;

function ExpandStringFunction(const AFilter, AFuncName, ALeftWild, ARightWild: string): string;
var
  Pattern: string;
  Matches: TMatchCollection;
  Match: TMatch;
  Field, Literal, Replacement: string;
  i: Integer;
begin
  // contains(Name,'Ada') / startswith(Name,'Ad') / endswith(Name,'a')
  Pattern := AFuncName + '\s*\(\s*([A-Za-z_][\w\.]*)\s*,\s*''((?:''''|[^''])*)''\s*\)';
  Result := AFilter;
  Matches := TRegEx.Matches(Result, Pattern, [roIgnoreCase]);
  // Replace from the end so earlier offsets stay valid.
  for i := Matches.Count - 1 downto 0 do
  begin
    Match := Matches[i];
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
    // Nesting: Orders($expand=Items),Customer → Include Orders, Orders.Items, Customer
    Parts := ExpandPaths(AValue);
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

{ TOdataMetadata }

class function TOdataMetadata.BuildCsdl(const AEntitySet, AEntityType: string): string;
var
  SetName, TypeName: string;
begin
  SetName := Trim(AEntitySet);
  TypeName := Trim(AEntityType);
  if SetName = '' then
    SetName := 'Entities';
  if TypeName = '' then
    TypeName := 'Entity';
  Result :=
    '<?xml version="1.0" encoding="utf-8"?>' + sLineBreak +
    '<edmx:Edmx Version="4.0" xmlns:edmx="http://docs.oasis-open.org/odata/ns/edmx">' + sLineBreak +
    '  <edmx:DataServices>' + sLineBreak +
    '    <Schema Namespace="Dext" xmlns="http://docs.oasis-open.org/odata/ns/edm">' + sLineBreak +
    '      <EntityType Name="' + TypeName + '">' + sLineBreak +
    '        <Key><PropertyRef Name="Id"/></Key>' + sLineBreak +
    '        <Property Name="Id" Type="Edm.String" Nullable="false"/>' + sLineBreak +
    '      </EntityType>' + sLineBreak +
    '      <EntityContainer Name="Container">' + sLineBreak +
    '        <EntitySet Name="' + SetName + '" EntityType="Dext.' + TypeName + '"/>' + sLineBreak +
    '      </EntityContainer>' + sLineBreak +
    '    </Schema>' + sLineBreak +
    '  </edmx:DataServices>' + sLineBreak +
    '</edmx:Edmx>';
end;

{ TOdataBatch }

class function TOdataBatch.ParseSimple(const ABody: string): TArray<TOdataBatchPart>;
var
  Lines: TArray<string>;
  i: Integer;
  Line: string;
  Part: TOdataBatchPart;
  Parts: TList<TOdataBatchPart>;
  Tokens: TArray<string>;
begin
  Parts := TList<TOdataBatchPart>.Create;
  try
    Lines := ABody.Replace(#13#10, #10).Replace(#13, #10).Split([#10]);
    i := 0;
    while i < Length(Lines) do
    begin
      Line := Trim(Lines[i]);
      Inc(i);
      if Line = '' then
        Continue;
      if Line.StartsWith('--') then
        Continue;
      Tokens := Line.Split([' ']);
      if Length(Tokens) < 2 then
        Continue;
      Part := Default(TOdataBatchPart);
      Part.Method := UpperCase(Trim(Tokens[0]));
      Part.Url := Trim(Tokens[1]);
      Part.Body := '';
      if (i < Length(Lines)) and (Trim(Lines[i]) <> '') and not Trim(Lines[i]).StartsWith('--') then
      begin
        // Optional single body line for MVP
        if not (SameText(Copy(Trim(Lines[i]), 1, 4), 'GET ') or
                SameText(Copy(Trim(Lines[i]), 1, 5), 'POST ') or
                SameText(Copy(Trim(Lines[i]), 1, 4), 'PUT ') or
                SameText(Copy(Trim(Lines[i]), 1, 7), 'DELETE ')) then
        begin
          Part.Body := Trim(Lines[i]);
          Inc(i);
        end;
      end;
      Parts.Add(Part);
    end;
    Result := Parts.ToArray;
  finally
    Parts.Free;
  end;
end;

end.
