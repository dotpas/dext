{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2025 Cesar Romero & Dext Contributors             }
{                                                                           }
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
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-12-12                                                      }
{                                                                           }
{  S81 — Shared Mongo filter matching (equality + common query operators).  }
{                                                                           }
{***************************************************************************}
unit Dext.Mongo.Filter;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.JSON;

type
  /// <summary>Evaluates a Mongo-style JSON filter against a document JSON string.</summary>
  TMongoFilterMatcher = class
  public
    /// <summary>
    ///   Supports empty/<c>{}</c>, top-level equality, and operators
    ///   <c>$eq</c>/<c>$ne</c>/<c>$gt</c>/<c>$gte</c>/<c>$lt</c>/<c>$lte</c>/
    ///   <c>$in</c>/<c>$nin</c>/<c>$exists</c>/<c>$and</c>/<c>$or</c>/<c>$nor</c>/<c>$not</c>.
    /// </summary>
    class function Matches(const ADocumentJson, AFilterJson: string): Boolean; static;
  end;

  /// <summary>Normalizes update JSON for stores that merge field patches.</summary>
  TMongoUpdateNormalizer = class
  public
    /// <summary>
    ///   If <paramref name="AUpdateJson"/> is a <c>$set</c> document, returns the
    ///   inner object JSON; otherwise returns the original string.
    /// </summary>
    class function ToMergePatch(const AUpdateJson: string): string; static;
  end;

implementation

uses
  System.Math;

function JsonScalarAsString(const AValue: TJSONValue): string;
begin
  if AValue = nil then
    Exit('');
  if AValue is TJSONNumber then
    Result := TJSONNumber(AValue).ToString
  else if AValue is TJSONTrue then
    Result := 'true'
  else if AValue is TJSONFalse then
    Result := 'false'
  else if AValue.Null then
    Result := ''
  else
    Result := AValue.Value;
end;

function JsonScalarAsDouble(const AValue: TJSONValue; out AOk: Boolean): Double;
begin
  AOk := False;
  Result := 0;
  if AValue = nil then
    Exit;
  if AValue is TJSONNumber then
  begin
    Result := TJSONNumber(AValue).AsDouble;
    AOk := True;
  end
  else
  begin
    AOk := TryStrToFloat(JsonScalarAsString(AValue), Result);
  end;
end;

function CompareScalars(const ALeft, ARight: TJSONValue): Integer;
var
  Ld, Rd: Double;
  Lok, Rok: Boolean;
  Ls, Rs: string;
begin
  Ld := JsonScalarAsDouble(ALeft, Lok);
  Rd := JsonScalarAsDouble(ARight, Rok);
  if Lok and Rok then
    Exit(CompareValue(Ld, Rd));
  Ls := JsonScalarAsString(ALeft);
  Rs := JsonScalarAsString(ARight);
  Result := CompareStr(Ls, Rs);
end;

function ValuesEqual(const ALeft, ARight: TJSONValue): Boolean;
begin
  if (ALeft = nil) and (ARight = nil) then
    Exit(True);
  if (ALeft = nil) or (ARight = nil) then
    Exit(False);
  if ALeft.Null and ARight.Null then
    Exit(True);
  Result := CompareScalars(ALeft, ARight) = 0;
end;

function MatchesFilterObject(const ADoc, AFilter: TJSONObject): Boolean; forward;

function MatchesOperator(const ADocValue: TJSONValue; const AOp: TJSONObject): Boolean;
var
  Pair: TJSONPair;
  OpName: string;
  Arr: TJSONArray;
  i: Integer;
  Found: Boolean;
  Exists: Boolean;
begin
  Result := True;
  for Pair in AOp do
  begin
    OpName := Pair.JsonString.Value;
    if OpName = '$eq' then
    begin
      if not ValuesEqual(ADocValue, Pair.JsonValue) then
        Exit(False);
    end
    else if OpName = '$ne' then
    begin
      if ValuesEqual(ADocValue, Pair.JsonValue) then
        Exit(False);
    end
    else if OpName = '$gt' then
    begin
      if (ADocValue = nil) or (CompareScalars(ADocValue, Pair.JsonValue) <= 0) then
        Exit(False);
    end
    else if OpName = '$gte' then
    begin
      if (ADocValue = nil) or (CompareScalars(ADocValue, Pair.JsonValue) < 0) then
        Exit(False);
    end
    else if OpName = '$lt' then
    begin
      if (ADocValue = nil) or (CompareScalars(ADocValue, Pair.JsonValue) >= 0) then
        Exit(False);
    end
    else if OpName = '$lte' then
    begin
      if (ADocValue = nil) or (CompareScalars(ADocValue, Pair.JsonValue) > 0) then
        Exit(False);
    end
    else if (OpName = '$in') or (OpName = '$nin') then
    begin
      Arr := Pair.JsonValue as TJSONArray;
      if Arr = nil then
        Exit(False);
      Found := False;
      for i := 0 to Arr.Count - 1 do
        if ValuesEqual(ADocValue, Arr.Items[i]) then
        begin
          Found := True;
          Break;
        end;
      if OpName = '$in' then
      begin
        if not Found then
          Exit(False);
      end
      else if Found then
        Exit(False);
    end
    else if OpName = '$exists' then
    begin
      Exists := ADocValue <> nil;
      if Pair.JsonValue is TJSONFalse then
      begin
        if Exists then
          Exit(False);
      end
      else if not Exists then
        Exit(False);
    end
    else if OpName = '$not' then
    begin
      if Pair.JsonValue is TJSONObject then
      begin
        if MatchesOperator(ADocValue, TJSONObject(Pair.JsonValue)) then
          Exit(False);
      end
      else
        Exit(False);
    end
    else
      Exit(False); // unknown operator
  end;
end;

function MatchesFilterObject(const ADoc, AFilter: TJSONObject): Boolean;
var
  Pair: TJSONPair;
  Key: string;
  DocValue: TJSONValue;
  Arr: TJSONArray;
  i: Integer;
  Child: TJSONObject;
  Any: Boolean;
begin
  Result := True;
  for Pair in AFilter do
  begin
    Key := Pair.JsonString.Value;
    if Key = '$and' then
    begin
      Arr := Pair.JsonValue as TJSONArray;
      if Arr = nil then
        Exit(False);
      for i := 0 to Arr.Count - 1 do
      begin
        Child := Arr.Items[i] as TJSONObject;
        if (Child = nil) or not MatchesFilterObject(ADoc, Child) then
          Exit(False);
      end;
    end
    else if Key = '$or' then
    begin
      Arr := Pair.JsonValue as TJSONArray;
      if Arr = nil then
        Exit(False);
      Any := False;
      for i := 0 to Arr.Count - 1 do
      begin
        Child := Arr.Items[i] as TJSONObject;
        if (Child <> nil) and MatchesFilterObject(ADoc, Child) then
        begin
          Any := True;
          Break;
        end;
      end;
      if not Any then
        Exit(False);
    end
    else if Key = '$nor' then
    begin
      Arr := Pair.JsonValue as TJSONArray;
      if Arr = nil then
        Exit(False);
      for i := 0 to Arr.Count - 1 do
      begin
        Child := Arr.Items[i] as TJSONObject;
        if (Child <> nil) and MatchesFilterObject(ADoc, Child) then
          Exit(False);
      end;
    end
    else if Key = '$not' then
    begin
      Child := Pair.JsonValue as TJSONObject;
      if (Child <> nil) and MatchesFilterObject(ADoc, Child) then
        Exit(False);
    end
    else
    begin
      DocValue := ADoc.Values[Key];
      if Pair.JsonValue is TJSONObject then
      begin
        if not MatchesOperator(DocValue, TJSONObject(Pair.JsonValue)) then
          Exit(False);
      end
      else
      begin
        if not ValuesEqual(DocValue, Pair.JsonValue) then
          Exit(False);
      end;
    end;
  end;
end;

class function TMongoFilterMatcher.Matches(const ADocumentJson, AFilterJson: string): Boolean;
var
  Doc: TJSONObject;
  Filter: TJSONObject;
begin
  if (AFilterJson = '') or (AFilterJson = '{}') then
    Exit(True);

  Doc := TJSONObject.ParseJSONValue(ADocumentJson) as TJSONObject;
  Filter := TJSONObject.ParseJSONValue(AFilterJson) as TJSONObject;
  if (Doc = nil) or (Filter = nil) then
  begin
    Doc.Free;
    Filter.Free;
    Exit(False);
  end;
  try
    Result := MatchesFilterObject(Doc, Filter);
  finally
    Doc.Free;
    Filter.Free;
  end;
end;

class function TMongoUpdateNormalizer.ToMergePatch(const AUpdateJson: string): string;
var
  Root: TJSONObject;
  SetNode: TJSONValue;
begin
  Result := AUpdateJson;
  if (AUpdateJson = '') or (AUpdateJson = '{}') then
    Exit;
  Root := TJSONObject.ParseJSONValue(AUpdateJson) as TJSONObject;
  if Root = nil then
    Exit;
  try
    SetNode := Root.Values['$set'];
    if SetNode is TJSONObject then
      Result := TJSONObject(SetNode).ToJSON;
  finally
    Root.Free;
  end;
end;

end.
