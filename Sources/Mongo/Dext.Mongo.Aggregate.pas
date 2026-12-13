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
{  S81 phase 2 — In-memory aggregation pipeline ($match/$project/$group/    }
{  $sort/$skip/$limit/$count).                                              }
{                                                                           }
{***************************************************************************}
unit Dext.Mongo.Aggregate;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.JSON,
  Dext.Collections,
  Dext.Mongo.Client;

type
  /// <summary>Runs a JSON aggregation pipeline over document JSON strings.</summary>
  TMongoAggregateRunner = class
  public
    /// <summary>
    ///   <paramref name="APipelineJson"/> is a JSON array of stage objects
    ///   (<c>$match</c>, <c>$project</c>, <c>$group</c>, <c>$sort</c>,
    ///   <c>$skip</c>, <c>$limit</c>, <c>$count</c>, <c>$vectorSearch</c>).
    /// </summary>
    class function Run(const ADocuments: IList<string>;
      const APipelineJson: string): IList<string>; static;
  end;

implementation

uses
  System.Math,
  Dext.Collections.Dict,
  Dext.Mongo.VectorSearch;

function ApplyVectorSearch(const ADocs: IList<string>;
  const ASpec: TJSONValue): IList<string>;
var
  Spec: TJSONObject;
  Path: string;
  Limit: Integer;
  QueryArr: TJSONArray;
  Query: TArray<Double>;
begin
  Spec := ASpec as TJSONObject;
  if Spec = nil then
    Exit(ADocs);
  Path := 'embedding';
  if Spec.Values['path'] <> nil then
    Path := Spec.Values['path'].Value;
  Limit := 5;
  if Spec.Values['limit'] <> nil then
    Limit := Trunc(Spec.Values['limit'].AsType<Double>);
  QueryArr := Spec.Values['queryVector'] as TJSONArray;
  Query := TMongoVectorSearch.ParseVector(QueryArr);
  Result := TMongoVectorSearch.SearchMemory(ADocs, Path, Query, Limit);
end;

type
  TGroupBucket = class
    Key: string;
    Doc: TJSONObject;
    SumFields: TArray<string>;
    SumValues: TArray<Double>;
    Count: Integer;
  end;

function FieldPath(const AExpr: string): string;
begin
  Result := AExpr;
  if (Result <> '') and (Result[1] = '$') then
    Delete(Result, 1, 1);
end;

function DocField(const ADoc: TJSONObject; const AName: string): TJSONValue;
begin
  if AName = '' then
    Exit(nil);
  Result := ADoc.Values[AName];
end;

function DocFieldAsString(const ADoc: TJSONObject; const AName: string): string;
var
  V: TJSONValue;
begin
  V := DocField(ADoc, AName);
  if V = nil then
    Exit('');
  if V is TJSONNumber then
    Result := TJSONNumber(V).ToString
  else if V is TJSONTrue then
    Result := 'true'
  else if V is TJSONFalse then
    Result := 'false'
  else if V.Null then
    Result := ''
  else
    Result := V.Value;
end;

function DocFieldAsDouble(const ADoc: TJSONObject; const AName: string): Double;
var
  V: TJSONValue;
begin
  V := DocField(ADoc, AName);
  if V = nil then
    Exit(0);
  if V is TJSONNumber then
    Exit(TJSONNumber(V).AsDouble);
  Result := StrToFloatDef(V.Value, 0);
end;

function MatchesEquality(const ADocumentJson, AFilterJson: string): Boolean;
var
  Doc: TJSONObject;
  Filter: TJSONObject;
  Pair: TJSONPair;
  DocValue: TJSONValue;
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
    for Pair in Filter do
    begin
      DocValue := Doc.Values[Pair.JsonString.Value];
      if DocValue = nil then
        Exit(False);
      if DocValue.Value <> Pair.JsonValue.Value then
        Exit(False);
    end;
    Result := True;
  finally
    Doc.Free;
    Filter.Free;
  end;
end;

function ApplyMatch(const ADocs: IList<string>; const AFilter: TJSONValue): IList<string>;
var
  Doc: string;
  FilterJson: string;
begin
  Result := TCollections.CreateList<string>;
  if AFilter = nil then
  begin
    for Doc in ADocs do
      Result.Add(Doc);
    Exit;
  end;
  FilterJson := AFilter.ToJSON;
  for Doc in ADocs do
    if MatchesEquality(Doc, FilterJson) then
      Result.Add(Doc);
end;

function ApplyProject(const ADocs: IList<string>; const ASpec: TJSONValue): IList<string>;
var
  SpecObj: TJSONObject;
  DocJson: string;
  Doc: TJSONObject;
  OutDoc: TJSONObject;
  Pair: TJSONPair;
  IncludeId: Boolean;
  FieldName: string;
  Keep: Boolean;
  Source: TJSONValue;
begin
  Result := TCollections.CreateList<string>;
  SpecObj := ASpec as TJSONObject;
  if SpecObj = nil then
  begin
    for DocJson in ADocs do
      Result.Add(DocJson);
    Exit;
  end;

  IncludeId := True;
  if SpecObj.Values['_id'] <> nil then
    IncludeId := not ((SpecObj.Values['_id'] is TJSONNumber) and
      (TJSONNumber(SpecObj.Values['_id']).AsInt = 0));

  for DocJson in ADocs do
  begin
    Doc := TJSONObject.ParseJSONValue(DocJson) as TJSONObject;
    if Doc = nil then
      Continue;
    OutDoc := TJSONObject.Create;
    try
      if IncludeId and (Doc.Values['_id'] <> nil) then
        OutDoc.AddPair('_id', Doc.Values['_id'].Clone as TJSONValue);

      for Pair in SpecObj do
      begin
        FieldName := Pair.JsonString.Value;
        if FieldName = '_id' then
          Continue;
        Keep := False;
        if Pair.JsonValue is TJSONNumber then
          Keep := TJSONNumber(Pair.JsonValue).AsInt <> 0
        else if Pair.JsonValue is TJSONTrue then
          Keep := True
        else if Pair.JsonValue is TJSONString then
        begin
          // rename / include from path: "alias": "$field"
          Source := DocField(Doc, FieldPath(TJSONString(Pair.JsonValue).Value));
          if Source <> nil then
            OutDoc.AddPair(FieldName, Source.Clone as TJSONValue);
          Continue;
        end;
        if Keep then
        begin
          Source := Doc.Values[FieldName];
          if Source <> nil then
            OutDoc.AddPair(FieldName, Source.Clone as TJSONValue);
        end;
      end;
      Result.Add(OutDoc.ToJSON);
    finally
      OutDoc.Free;
      Doc.Free;
    end;
  end;
end;

function ApplyGroup(const ADocs: IList<string>; const ASpec: TJSONValue): IList<string>;
var
  SpecObj: TJSONObject;
  IdExpr: TJSONValue;
  IdField: string;
  Buckets: IDictionary<string, TGroupBucket>;
  DocJson: string;
  Doc: TJSONObject;
  Key: string;
  Bucket: TGroupBucket;
  Pair: TJSONPair;
  Acc: TJSONObject;
  AccField: string;
  AccExpr: string;
  Idx: Integer;
  OutDoc: TJSONObject;
  i: Integer;
begin
  Result := TCollections.CreateList<string>;
  SpecObj := ASpec as TJSONObject;
  if SpecObj = nil then
    Exit;

  IdExpr := SpecObj.Values['_id'];
  if (IdExpr <> nil) and (IdExpr is TJSONString) then
    IdField := FieldPath(TJSONString(IdExpr).Value)
  else
    IdField := '';

  Buckets := TCollections.CreateDictionary<string, TGroupBucket>;
  for DocJson in ADocs do
  begin
    Doc := TJSONObject.ParseJSONValue(DocJson) as TJSONObject;
    if Doc = nil then
      Continue;
    try
      if IdField = '' then
        Key := ''
      else
        Key := DocFieldAsString(Doc, IdField);

      if not Buckets.TryGetValue(Key, Bucket) then
      begin
        Bucket := TGroupBucket.Create;
        Bucket.Key := Key;
        Bucket.Doc := TJSONObject.Create;
        if IdField = '' then
          Bucket.Doc.AddPair('_id', TJSONNull.Create)
        else
          Bucket.Doc.AddPair('_id', TJSONString.Create(Key));
        Bucket.Count := 0;
        SetLength(Bucket.SumFields, 0);
        SetLength(Bucket.SumValues, 0);
        Buckets.AddOrSetValue(Key, Bucket);
      end;
      Inc(Bucket.Count);

      for Pair in SpecObj do
      begin
        if Pair.JsonString.Value = '_id' then
          Continue;
        Acc := Pair.JsonValue as TJSONObject;
        if Acc = nil then
          Continue;
        AccField := Pair.JsonString.Value;
        if Acc.Values['$sum'] <> nil then
        begin
          if Acc.Values['$sum'] is TJSONNumber then
          begin
            // $sum: 1 → count
            Idx := -1;
            for i := 0 to High(Bucket.SumFields) do
              if Bucket.SumFields[i] = AccField then
              begin
                Idx := i;
                Break;
              end;
            if Idx < 0 then
            begin
              Idx := Length(Bucket.SumFields);
              SetLength(Bucket.SumFields, Idx + 1);
              SetLength(Bucket.SumValues, Idx + 1);
              Bucket.SumFields[Idx] := AccField;
              Bucket.SumValues[Idx] := 0;
            end;
            Bucket.SumValues[Idx] := Bucket.SumValues[Idx] +
              TJSONNumber(Acc.Values['$sum']).AsDouble;
          end
          else if Acc.Values['$sum'] is TJSONString then
          begin
            AccExpr := FieldPath(TJSONString(Acc.Values['$sum']).Value);
            Idx := -1;
            for i := 0 to High(Bucket.SumFields) do
              if Bucket.SumFields[i] = AccField then
              begin
                Idx := i;
                Break;
              end;
            if Idx < 0 then
            begin
              Idx := Length(Bucket.SumFields);
              SetLength(Bucket.SumFields, Idx + 1);
              SetLength(Bucket.SumValues, Idx + 1);
              Bucket.SumFields[Idx] := AccField;
              Bucket.SumValues[Idx] := 0;
            end;
            Bucket.SumValues[Idx] := Bucket.SumValues[Idx] + DocFieldAsDouble(Doc, AccExpr);
          end;
        end;
      end;
    finally
      Doc.Free;
    end;
  end;

  for Bucket in Buckets.Values do
  begin
    try
      OutDoc := Bucket.Doc;
      for i := 0 to High(Bucket.SumFields) do
        OutDoc.AddPair(Bucket.SumFields[i], TJSONNumber.Create(Bucket.SumValues[i]));
      Result.Add(OutDoc.ToJSON);
    finally
      Bucket.Doc.Free;
      Bucket.Free;
    end;
  end;
end;

function ApplySort(const ADocs: IList<string>; const ASpec: TJSONValue): IList<string>;
var
  SpecObj: TJSONObject;
  FieldName: string;
  Asc: Boolean;
  Pair: TJSONPair;
  Items: TArray<string>;
  i, j: Integer;
  DocA, DocB: TJSONObject;
  VA, VB: string;
  Tmp: string;
begin
  Result := TCollections.CreateList<string>;
  SpecObj := ASpec as TJSONObject;
  if (SpecObj = nil) or (SpecObj.Count = 0) then
  begin
    for Tmp in ADocs do
      Result.Add(Tmp);
    Exit;
  end;

  Pair := nil;
  for Pair in SpecObj do
    Break;
  if Pair = nil then
  begin
    for Tmp in ADocs do
      Result.Add(Tmp);
    Exit;
  end;
  FieldName := Pair.JsonString.Value;
  Asc := True;
  if Pair.JsonValue is TJSONNumber then
    Asc := TJSONNumber(Pair.JsonValue).AsInt >= 0;

  SetLength(Items, ADocs.Count);
  for i := 0 to ADocs.Count - 1 do
    Items[i] := ADocs[i];

  for i := 0 to High(Items) - 1 do
    for j := i + 1 to High(Items) do
    begin
      DocA := TJSONObject.ParseJSONValue(Items[i]) as TJSONObject;
      DocB := TJSONObject.ParseJSONValue(Items[j]) as TJSONObject;
      try
        if DocA = nil then
          VA := ''
        else
          VA := DocFieldAsString(DocA, FieldName);
        if DocB = nil then
          VB := ''
        else
          VB := DocFieldAsString(DocB, FieldName);
        if Asc then
        begin
          if VA > VB then
          begin
            Tmp := Items[i];
            Items[i] := Items[j];
            Items[j] := Tmp;
          end;
        end
        else if VA < VB then
        begin
          Tmp := Items[i];
          Items[i] := Items[j];
          Items[j] := Tmp;
        end;
      finally
        DocA.Free;
        DocB.Free;
      end;
    end;

  for i := 0 to High(Items) do
    Result.Add(Items[i]);
end;

function ApplySkip(const ADocs: IList<string>; const ACount: Integer): IList<string>;
var
  i: Integer;
begin
  Result := TCollections.CreateList<string>;
  for i := Max(0, ACount) to ADocs.Count - 1 do
    Result.Add(ADocs[i]);
end;

function ApplyLimit(const ADocs: IList<string>; const ACount: Integer): IList<string>;
var
  i: Integer;
  Cap: Integer;
begin
  Result := TCollections.CreateList<string>;
  if ACount <= 0 then
    Exit;
  Cap := Min(ACount, ADocs.Count);
  for i := 0 to Cap - 1 do
    Result.Add(ADocs[i]);
end;

function ApplyCount(const ADocs: IList<string>; const AName: string): IList<string>;
var
  OutDoc: TJSONObject;
  Field: string;
begin
  Result := TCollections.CreateList<string>;
  if AName = '' then
    Field := 'count'
  else
    Field := AName;
  OutDoc := TJSONObject.Create;
  try
    OutDoc.AddPair(Field, TJSONNumber.Create(ADocs.Count));
    Result.Add(OutDoc.ToJSON);
  finally
    OutDoc.Free;
  end;
end;

class function TMongoAggregateRunner.Run(const ADocuments: IList<string>;
  const APipelineJson: string): IList<string>;
var
  Pipeline: TJSONArray;
  Stage: TJSONValue;
  StageObj: TJSONObject;
  Pair: TJSONPair;
  Current: IList<string>;
  Doc: string;
  N: Integer;
begin
  if ADocuments = nil then
    raise EArgumentNilException.Create('ADocuments');

  Current := TCollections.CreateList<string>;
  for Doc in ADocuments do
    Current.Add(Doc);

  if (APipelineJson = '') or (APipelineJson = '[]') then
    Exit(Current);

  Pipeline := TJSONObject.ParseJSONValue(APipelineJson) as TJSONArray;
  if Pipeline = nil then
    raise EDextMongoException.Create('Aggregate pipeline must be a JSON array');
  try
    for Stage in Pipeline do
    begin
      StageObj := Stage as TJSONObject;
      if (StageObj = nil) or (StageObj.Count = 0) then
        Continue;
      Pair := nil;
      for Pair in StageObj do
        Break;
      if Pair = nil then
        Continue;
      if Pair.JsonString.Value = '$match' then
        Current := ApplyMatch(Current, Pair.JsonValue)
      else if Pair.JsonString.Value = '$project' then
        Current := ApplyProject(Current, Pair.JsonValue)
      else if Pair.JsonString.Value = '$group' then
        Current := ApplyGroup(Current, Pair.JsonValue)
      else if Pair.JsonString.Value = '$sort' then
        Current := ApplySort(Current, Pair.JsonValue)
      else if Pair.JsonString.Value = '$skip' then
      begin
        if Pair.JsonValue is TJSONNumber then
          N := TJSONNumber(Pair.JsonValue).AsInt
        else
          N := StrToIntDef(Pair.JsonValue.Value, 0);
        Current := ApplySkip(Current, N);
      end
      else if Pair.JsonString.Value = '$limit' then
      begin
        if Pair.JsonValue is TJSONNumber then
          N := TJSONNumber(Pair.JsonValue).AsInt
        else
          N := StrToIntDef(Pair.JsonValue.Value, 0);
        Current := ApplyLimit(Current, N);
      end
      else if Pair.JsonString.Value = '$count' then
      begin
        if Pair.JsonValue is TJSONString then
          Current := ApplyCount(Current, TJSONString(Pair.JsonValue).Value)
        else
          Current := ApplyCount(Current, 'count');
      end
      else if Pair.JsonString.Value = '$vectorSearch' then
        Current := ApplyVectorSearch(Current, Pair.JsonValue)
      else
        raise EDextMongoException.CreateFmt('Unsupported aggregation stage: %s',
          [Pair.JsonString.Value]);
    end;
  finally
    Pipeline.Free;
  end;
  Result := Current;
end;

end.
