{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2025 Cesar Romero & Dext Contributors             }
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
{                                                                           }
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-11-15                                                      }
{                                                                           }
{  S81 — In-memory Mongo document store (local / unit tests).               }
{                                                                           }
{***************************************************************************}
unit Dext.Mongo.Memory;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.SyncObjs,
  System.JSON,
  Dext.Collections,
  Dext.Collections.Dict,
  Dext.Mongo.Client;

type
  /// <summary>
  ///   Process-local document store implementing <see cref="IMongoDocumentStore"/>.
  ///   Suitable for tests and offline development; swap for a wire transport later.
  /// </summary>
  TMemoryMongoStore = class(TInterfacedObject, IMongoDocumentStore)
  private
    FLock: TCriticalSection;
    FData: IDictionary<string, IList<string>>;
    function KeyOf(const ADatabase, ACollection: string): string;
    function GetBucket(const ADatabase, ACollection: string; ACreate: Boolean): IList<string>;
    function MatchesFilter(const ADocumentJson, AFilterJson: string): Boolean;
    function EnsureId(const ADocumentJson: string): string;
    function MergeUpdate(const ADocumentJson, AUpdateJson: string): string;
  public
    constructor Create;
    destructor Destroy; override;
    function InsertOne(const ADatabase, ACollection, ADocumentJson: string): string;
    function Find(const ADatabase, ACollection, AFilterJson: string): IList<string>;
    function UpdateOne(const ADatabase, ACollection, AFilterJson, AUpdateJson: string): Integer;
    function DeleteOne(const ADatabase, ACollection, AFilterJson: string): Integer;
    function DeleteMany(const ADatabase, ACollection, AFilterJson: string): Integer;
    function CountDocuments(const ADatabase, ACollection, AFilterJson: string): Integer;
  end;

implementation

constructor TMemoryMongoStore.Create;
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FData := TCollections.CreateDictionary<string, IList<string>>;
end;

destructor TMemoryMongoStore.Destroy;
begin
  FreeAndNil(FLock);
  inherited Destroy;
end;

function TMemoryMongoStore.KeyOf(const ADatabase, ACollection: string): string;
begin
  Result := ADatabase + '.' + ACollection;
end;

function TMemoryMongoStore.GetBucket(const ADatabase, ACollection: string;
  ACreate: Boolean): IList<string>;
var
  Key: string;
begin
  Key := KeyOf(ADatabase, ACollection);
  if not FData.TryGetValue(Key, Result) then
  begin
    if not ACreate then
    begin
      Result := TCollections.CreateList<string>;
      Exit;
    end;
    Result := TCollections.CreateList<string>;
    FData.AddOrSetValue(Key, Result);
  end;
end;

function TMemoryMongoStore.MatchesFilter(const ADocumentJson, AFilterJson: string): Boolean;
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

function TMemoryMongoStore.EnsureId(const ADocumentJson: string): string;
var
  Doc: TJSONObject;
  IdValue: TJSONValue;
  Id: string;
begin
  Doc := TJSONObject.ParseJSONValue(ADocumentJson) as TJSONObject;
  if Doc = nil then
    raise EDextMongoException.Create('InsertOne requires a JSON object');
  try
    IdValue := Doc.Values['_id'];
    if (IdValue = nil) or IdValue.Null or (IdValue.Value = '') then
    begin
      if IdValue <> nil then
        Doc.RemovePair('_id').Free;
      Id := TMongoMapper.NewObjectId;
      Doc.AddPair('_id', Id);
    end
    else
      Id := IdValue.Value;
    Result := Doc.ToJSON;
  finally
    Doc.Free;
  end;
end;

function TMemoryMongoStore.MergeUpdate(const ADocumentJson, AUpdateJson: string): string;
var
  Doc: TJSONObject;
  Patch: TJSONObject;
  Pair: TJSONPair;
  Existing: TJSONPair;
begin
  Doc := TJSONObject.ParseJSONValue(ADocumentJson) as TJSONObject;
  Patch := TJSONObject.ParseJSONValue(AUpdateJson) as TJSONObject;
  if (Doc = nil) or (Patch = nil) then
  begin
    Doc.Free;
    Patch.Free;
    raise EDextMongoException.Create('UpdateOne requires JSON objects');
  end;
  try
    for Pair in Patch do
    begin
      if Pair.JsonString.Value = '_id' then
        Continue;
      Existing := Doc.RemovePair(Pair.JsonString.Value);
      Existing.Free;
      Doc.AddPair(Pair.JsonString.Value, Pair.JsonValue.Clone as TJSONValue);
    end;
    Result := Doc.ToJSON;
  finally
    Doc.Free;
    Patch.Free;
  end;
end;

function TMemoryMongoStore.InsertOne(const ADatabase, ACollection,
  ADocumentJson: string): string;
var
  Bucket: IList<string>;
  Stored: string;
  Doc: TJSONObject;
begin
  FLock.Enter;
  try
    Stored := EnsureId(ADocumentJson);
    Doc := TJSONObject.ParseJSONValue(Stored) as TJSONObject;
    try
      Result := Doc.Values['_id'].Value;
    finally
      Doc.Free;
    end;
    Bucket := GetBucket(ADatabase, ACollection, True);
    Bucket.Add(Stored);
  finally
    FLock.Leave;
  end;
end;

function TMemoryMongoStore.Find(const ADatabase, ACollection,
  AFilterJson: string): IList<string>;
var
  Bucket: IList<string>;
  Doc: string;
begin
  Result := TCollections.CreateList<string>;
  FLock.Enter;
  try
    Bucket := GetBucket(ADatabase, ACollection, False);
    for Doc in Bucket do
      if MatchesFilter(Doc, AFilterJson) then
        Result.Add(Doc);
  finally
    FLock.Leave;
  end;
end;

function TMemoryMongoStore.UpdateOne(const ADatabase, ACollection, AFilterJson,
  AUpdateJson: string): Integer;
var
  Bucket: IList<string>;
  Index: Integer;
begin
  Result := 0;
  FLock.Enter;
  try
    Bucket := GetBucket(ADatabase, ACollection, False);
    for Index := 0 to Bucket.Count - 1 do
      if MatchesFilter(Bucket[Index], AFilterJson) then
      begin
        Bucket[Index] := MergeUpdate(Bucket[Index], AUpdateJson);
        Exit(1);
      end;
  finally
    FLock.Leave;
  end;
end;

function TMemoryMongoStore.DeleteOne(const ADatabase, ACollection,
  AFilterJson: string): Integer;
var
  Bucket: IList<string>;
  Index: Integer;
begin
  Result := 0;
  FLock.Enter;
  try
    Bucket := GetBucket(ADatabase, ACollection, False);
    for Index := 0 to Bucket.Count - 1 do
      if MatchesFilter(Bucket[Index], AFilterJson) then
      begin
        Bucket.Delete(Index);
        Exit(1);
      end;
  finally
    FLock.Leave;
  end;
end;

function TMemoryMongoStore.DeleteMany(const ADatabase, ACollection,
  AFilterJson: string): Integer;
var
  Bucket: IList<string>;
  Index: Integer;
begin
  Result := 0;
  FLock.Enter;
  try
    Bucket := GetBucket(ADatabase, ACollection, False);
    Index := 0;
    while Index < Bucket.Count do
    begin
      if MatchesFilter(Bucket[Index], AFilterJson) then
      begin
        Bucket.Delete(Index);
        Inc(Result);
      end
      else
        Inc(Index);
    end;
  finally
    FLock.Leave;
  end;
end;

function TMemoryMongoStore.CountDocuments(const ADatabase, ACollection,
  AFilterJson: string): Integer;
begin
  Result := Find(ADatabase, ACollection, AFilterJson).Count;
end;

end.
