{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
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
{  S81 — Atlas Vector Search pipeline builder + memory cosine fallback.     }
{  Live Atlas $vectorSearch stays Cesar-gated (DFE-26).                     }
{                                                                           }
{***************************************************************************}
unit Dext.Mongo.VectorSearch;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.JSON,
  Dext.Collections,
  Dext.Mongo.Client;

type
  /// <summary>Options for an Atlas <c>$vectorSearch</c> stage.</summary>
  TMongoVectorSearchOptions = record
    Index: string;
    Path: string;
    NumCandidates: Integer;
    Limit: Integer;
    FilterJson: string;
    /// <summary>Builds options with defaults for limit / numCandidates.</summary>
    class function Create(const AIndex, APath: string; ALimit: Integer = 5;
      ANumCandidates: Integer = 100): TMongoVectorSearchOptions; static;
  end;

  /// <summary>
  ///   Builds Atlas-shaped <c>$vectorSearch</c> pipelines and runs an in-memory
  ///   cosine fallback over documents that store embedding arrays under Path.
  /// </summary>
  TMongoVectorSearch = class
  public
    /// <summary>JSON array pipeline: <c>[{$vectorSearch:{...}}]</c>.</summary>
    class function BuildPipeline(const AQueryVector: TArray<Double>;
      const AOptions: TMongoVectorSearchOptions): string; static;
    /// <summary>Parse a JSON number array into doubles.</summary>
    class function ParseVector(const AJsonArray: string): TArray<Double>; overload; static;
    class function ParseVector(AArr: TJSONArray): TArray<Double>; overload; static;
    /// <summary>Serialize doubles to a JSON array string.</summary>
    class function VectorToJson(const AVector: TArray<Double>): string; static;
    /// <summary>
    ///   Memory cosine search: documents must contain a JSON array at
    ///   <paramref name="APath"/> (top-level field).
    /// </summary>
    class function SearchMemory(const ADocuments: IList<string>;
      const APath: string; const AQueryVector: TArray<Double>;
      ALimit: Integer = 5): IList<string>; static;
    /// <summary>Cosine similarity in <c>[-1,1]</c> (0 when a vector is empty).</summary>
    class function Cosine(const A, B: TArray<Double>): Double; static;
  end;

implementation

uses
  System.Math;

class function TMongoVectorSearchOptions.Create(const AIndex, APath: string;
  ALimit, ANumCandidates: Integer): TMongoVectorSearchOptions;
begin
  Result.Index := AIndex;
  Result.Path := APath;
  if ALimit <= 0 then
    Result.Limit := 5
  else
    Result.Limit := ALimit;
  if ANumCandidates <= 0 then
    Result.NumCandidates := 100
  else
    Result.NumCandidates := ANumCandidates;
  Result.FilterJson := '';
end;

class function TMongoVectorSearch.VectorToJson(const AVector: TArray<Double>): string;
var
  Arr: TJSONArray;
  i: Integer;
begin
  Arr := TJSONArray.Create;
  try
    for i := 0 to High(AVector) do
      Arr.Add(AVector[i]);
    Result := Arr.ToJSON;
  finally
    Arr.Free;
  end;
end;

class function TMongoVectorSearch.ParseVector(AArr: TJSONArray): TArray<Double>;
var
  i: Integer;
begin
  if AArr = nil then
  begin
    SetLength(Result, 0);
    Exit;
  end;
  SetLength(Result, AArr.Count);
  for i := 0 to AArr.Count - 1 do
    Result[i] := AArr.Items[i].AsType<Double>;
end;

class function TMongoVectorSearch.ParseVector(const AJsonArray: string): TArray<Double>;
var
  V: TJSONValue;
begin
  V := TJSONObject.ParseJSONValue(AJsonArray);
  try
    if V is TJSONArray then
      Result := ParseVector(TJSONArray(V))
    else
      SetLength(Result, 0);
  finally
    V.Free;
  end;
end;

class function TMongoVectorSearch.BuildPipeline(const AQueryVector: TArray<Double>;
  const AOptions: TMongoVectorSearchOptions): string;
var
  Stage, Vs: TJSONObject;
  Arr: TJSONArray;
  i: Integer;
  QueryArr: TJSONArray;
begin
  QueryArr := TJSONArray.Create;
  for i := 0 to High(AQueryVector) do
    QueryArr.Add(AQueryVector[i]);

  Vs := TJSONObject.Create;
  Vs.AddPair('index', AOptions.Index);
  Vs.AddPair('path', AOptions.Path);
  Vs.AddPair('queryVector', QueryArr);
  Vs.AddPair('numCandidates', TJSONNumber.Create(AOptions.NumCandidates));
  Vs.AddPair('limit', TJSONNumber.Create(AOptions.Limit));
  if (AOptions.FilterJson <> '') and (AOptions.FilterJson <> '{}') then
    Vs.AddPair('filter', TJSONObject.ParseJSONValue(AOptions.FilterJson));

  Stage := TJSONObject.Create;
  Stage.AddPair('$vectorSearch', Vs);
  Arr := TJSONArray.Create;
  Arr.AddElement(Stage);
  try
    Result := Arr.ToJSON;
  finally
    Arr.Free;
  end;
end;

class function TMongoVectorSearch.Cosine(const A, B: TArray<Double>): Double;
var
  i, N: Integer;
  Dot, Na, Nb: Double;
begin
  N := Min(Length(A), Length(B));
  if N = 0 then
    Exit(0);
  Dot := 0;
  Na := 0;
  Nb := 0;
  for i := 0 to N - 1 do
  begin
    Dot := Dot + A[i] * B[i];
    Na := Na + A[i] * A[i];
    Nb := Nb + B[i] * B[i];
  end;
  Na := Sqrt(Na);
  Nb := Sqrt(Nb);
  if (Na = 0) or (Nb = 0) then
    Exit(0);
  Result := Dot / (Na * Nb);
end;

class function TMongoVectorSearch.SearchMemory(const ADocuments: IList<string>;
  const APath: string; const AQueryVector: TArray<Double>;
  ALimit: Integer): IList<string>;
type
  TScored = record
    Doc: string;
    Score: Double;
  end;
var
  Scored: TArray<TScored>;
  Count, i, j: Integer;
  DocObj: TJSONObject;
  Field: TJSONValue;
  Vec: TArray<Double>;
  Temp: TScored;
  Cap: Integer;
  Doc: string;
begin
  Result := TCollections.CreateList<string>;
  if (ADocuments = nil) or (APath = '') then
    Exit;
  if ALimit <= 0 then
    ALimit := 5;

  SetLength(Scored, 0);
  Count := 0;
  for Doc in ADocuments do
  begin
    DocObj := TJSONObject.ParseJSONValue(Doc) as TJSONObject;
    if DocObj = nil then
      Continue;
    try
      Field := DocObj.Values[APath];
      if not (Field is TJSONArray) then
        Continue;
      Vec := ParseVector(TJSONArray(Field));
      SetLength(Scored, Count + 1);
      Scored[Count].Doc := Doc;
      Scored[Count].Score := Cosine(AQueryVector, Vec);
      Inc(Count);
    finally
      DocObj.Free;
    end;
  end;

  for i := 0 to High(Scored) - 1 do
    for j := i + 1 to High(Scored) do
      if Scored[j].Score > Scored[i].Score then
      begin
        Temp := Scored[i];
        Scored[i] := Scored[j];
        Scored[j] := Temp;
      end;

  Cap := Min(ALimit, Length(Scored));
  for i := 0 to Cap - 1 do
    Result.Add(Scored[i].Doc);
end;

end.
