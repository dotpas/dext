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
  Dext.Mongo.Client,
  Dext.Mongo.ChangeStreams,
  Dext.Mongo.Filter;

type
  /// <summary>
  ///   Process-local document store implementing <see cref="IMongoDocumentStore"/>
  ///   and <see cref="IMongoChangeStreamHub"/> for in-process change streams.
  /// </summary>
  TMemoryMongoStore = class(TInterfacedObject, IMongoDocumentStore, IMongoChangeStreamHub)
  private
    FLock: TCriticalSection;
    FData: IDictionary<string, IList<string>>;
    FIndexes: IDictionary<string, IList<string>>;
    FHub: IMongoChangeStreamHub;
    function KeyOf(const ADatabase, ACollection: string): string;
    function GetBucket(const ADatabase, ACollection: string; ACreate: Boolean): IList<string>;
    function GetIndexBucket(const ADatabase, ACollection: string; ACreate: Boolean): IList<string>;
    function MatchesFilter(const ADocumentJson, AFilterJson: string): Boolean;
    function EnsureId(const ADocumentJson: string): string;
    function MergeUpdate(const ADocumentJson, AUpdateJson: string): string;
    procedure EnforceUniqueIndexes(const ADatabase, ACollection, ADocumentJson: string);
    function DefaultIndexName(const AKeysJson: string): string;
    function ExtractId(const ADocumentJson: string): string;
    procedure Emit(AOp: TMongoChangeOperation; const ADatabase, ACollection,
      ADocumentJson: string);
  public
    /// <summary>Creates an empty in-memory store with a change-stream hub.</summary>
    constructor Create;
    destructor Destroy; override;
    /// <summary>Inserts one document; returns the <c>_id</c>.</summary>
    function InsertOne(const ADatabase, ACollection, ADocumentJson: string): string;
    /// <summary>Finds documents matching filter JSON.</summary>
    function Find(const ADatabase, ACollection, AFilterJson: string): IList<string>;
    /// <summary>Updates the first matching document; returns matched count.</summary>
    function UpdateOne(const ADatabase, ACollection, AFilterJson, AUpdateJson: string): Integer;
    /// <summary>Deletes the first matching document; returns deleted count.</summary>
    function DeleteOne(const ADatabase, ACollection, AFilterJson: string): Integer;
    /// <summary>Deletes all matching documents; returns deleted count.</summary>
    function DeleteMany(const ADatabase, ACollection, AFilterJson: string): Integer;
    /// <summary>Counts documents matching filter JSON.</summary>
    function CountDocuments(const ADatabase, ACollection, AFilterJson: string): Integer;
    /// <summary>Inserts many documents; returns their <c>_id</c> values.</summary>
    function InsertMany(const ADatabase, ACollection: string;
      const ADocumentsJson: IList<string>): IList<string>;
    /// <summary>Runs an aggregation pipeline (JSON array of stages).</summary>
    function Aggregate(const ADatabase, ACollection, APipelineJson: string): IList<string>;
    /// <summary>Creates an index; returns the index name.</summary>
    function CreateIndex(const ADatabase, ACollection, AKeysJson, AName: string;
      AUnique: Boolean): string;
    /// <summary>Lists index definitions as JSON objects.</summary>
    function ListIndexes(const ADatabase, ACollection: string): IList<string>;
    /// <summary>Drops an index by name.</summary>
    function DropIndex(const ADatabase, ACollection, AName: string): Boolean;
    /// <summary>Opens an in-process change stream for the collection.</summary>
    function Watch(const ADatabase, ACollection: string;
      const APipelineJson: string = '[]'): IMongoChangeStream;
    /// <summary>Publishes a change event to watchers (hub).</summary>
    procedure Publish(const AEvent: TMongoChangeEvent);
  end;

implementation

uses
  Dext.Mongo.Aggregate;

constructor TMemoryMongoStore.Create;
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FData := TCollections.CreateDictionary<string, IList<string>>;
  FIndexes := TCollections.CreateDictionary<string, IList<string>>;
  FHub := TMemoryChangeStreamHub.Create;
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

function TMemoryMongoStore.GetIndexBucket(const ADatabase, ACollection: string;
  ACreate: Boolean): IList<string>;
var
  Key: string;
begin
  Key := KeyOf(ADatabase, ACollection);
  if not FIndexes.TryGetValue(Key, Result) then
  begin
    if not ACreate then
    begin
      Result := TCollections.CreateList<string>;
      Exit;
    end;
    Result := TCollections.CreateList<string>;
    FIndexes.AddOrSetValue(Key, Result);
  end;
end;

function TMemoryMongoStore.MatchesFilter(const ADocumentJson, AFilterJson: string): Boolean;
begin
  Result := TMongoFilterMatcher.Matches(ADocumentJson, AFilterJson);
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
  PatchJson: string;
begin
  PatchJson := TMongoUpdateNormalizer.ToMergePatch(AUpdateJson);
  Doc := TJSONObject.ParseJSONValue(ADocumentJson) as TJSONObject;
  Patch := TJSONObject.ParseJSONValue(PatchJson) as TJSONObject;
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

function TMemoryMongoStore.DefaultIndexName(const AKeysJson: string): string;
var
  Keys: TJSONObject;
  Pair: TJSONPair;
  Parts: string;
begin
  Keys := TJSONObject.ParseJSONValue(AKeysJson) as TJSONObject;
  if Keys = nil then
    Exit('idx_1');
  try
    Parts := '';
    for Pair in Keys do
    begin
      if Parts <> '' then
        Parts := Parts + '_';
      Parts := Parts + Pair.JsonString.Value + '_1';
    end;
    if Parts = '' then
      Result := 'idx_1'
    else
      Result := Parts;
  finally
    Keys.Free;
  end;
end;

procedure TMemoryMongoStore.EnforceUniqueIndexes(const ADatabase, ACollection,
  ADocumentJson: string);
var
  Indexes: IList<string>;
  Bucket: IList<string>;
  IndexJson: string;
  IndexObj: TJSONObject;
  Keys: TJSONObject;
  UniqueVal: TJSONValue;
  Pair: TJSONPair;
  Filter: TJSONObject;
  Doc: TJSONObject;
  FieldVal: TJSONValue;
  Existing: string;
  FilterJson: string;
begin
  // Caller must already hold FLock.
  Indexes := GetIndexBucket(ADatabase, ACollection, False);
  Bucket := GetBucket(ADatabase, ACollection, False);
  Doc := TJSONObject.ParseJSONValue(ADocumentJson) as TJSONObject;
  if Doc = nil then
    Exit;
  try
    for IndexJson in Indexes do
    begin
      IndexObj := TJSONObject.ParseJSONValue(IndexJson) as TJSONObject;
      if IndexObj = nil then
        Continue;
      try
        UniqueVal := IndexObj.Values['unique'];
        if not ((UniqueVal is TJSONTrue) or
          ((UniqueVal is TJSONBool) and TJSONBool(UniqueVal).AsBoolean)) then
          Continue;
        Keys := IndexObj.Values['key'] as TJSONObject;
        if Keys = nil then
          Continue;
        Filter := TJSONObject.Create;
        try
          for Pair in Keys do
          begin
            FieldVal := Doc.Values[Pair.JsonString.Value];
            if FieldVal = nil then
              Continue;
            Filter.AddPair(Pair.JsonString.Value, FieldVal.Clone as TJSONValue);
          end;
          if Filter.Count = 0 then
            Continue;
          FilterJson := Filter.ToJSON;
          for Existing in Bucket do
            if MatchesFilter(Existing, FilterJson) then
              raise EDextMongoException.CreateFmt(
                'Duplicate key for unique index "%s"',
                [IndexObj.Values['name'].Value]);
        finally
          Filter.Free;
        end;
      finally
        IndexObj.Free;
      end;
    end;
  finally
    Doc.Free;
  end;
end;

function TMemoryMongoStore.ExtractId(const ADocumentJson: string): string;
var
  Doc: TJSONObject;
  IdVal: TJSONValue;
begin
  Result := '';
  Doc := TJSONObject.ParseJSONValue(ADocumentJson) as TJSONObject;
  if Doc = nil then
    Exit;
  try
    IdVal := Doc.Values['_id'];
    if IdVal <> nil then
      Result := IdVal.Value;
  finally
    Doc.Free;
  end;
end;

procedure TMemoryMongoStore.Emit(AOp: TMongoChangeOperation; const ADatabase,
  ACollection, ADocumentJson: string);
begin
  Publish(TMongoChangeStreams.BuildEvent(AOp, ADatabase, ACollection,
    ExtractId(ADocumentJson), ADocumentJson));
end;

function TMemoryMongoStore.Watch(const ADatabase, ACollection,
  APipelineJson: string): IMongoChangeStream;
begin
  Result := FHub.Watch(ADatabase, ACollection, APipelineJson);
end;

procedure TMemoryMongoStore.Publish(const AEvent: TMongoChangeEvent);
begin
  FHub.Publish(AEvent);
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
    EnforceUniqueIndexes(ADatabase, ACollection, Stored);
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
  Emit(mcoInsert, ADatabase, ACollection, Stored);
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
  Updated: string;
begin
  Result := 0;
  Updated := '';
  FLock.Enter;
  try
    Bucket := GetBucket(ADatabase, ACollection, False);
    for Index := 0 to Bucket.Count - 1 do
      if MatchesFilter(Bucket[Index], AFilterJson) then
      begin
        Updated := MergeUpdate(Bucket[Index], AUpdateJson);
        Bucket[Index] := Updated;
        Result := 1;
        Break;
      end;
  finally
    FLock.Leave;
  end;
  if Result = 1 then
    Emit(mcoUpdate, ADatabase, ACollection, Updated);
end;

function TMemoryMongoStore.DeleteOne(const ADatabase, ACollection,
  AFilterJson: string): Integer;
var
  Bucket: IList<string>;
  Index: Integer;
  Removed: string;
begin
  Result := 0;
  Removed := '';
  FLock.Enter;
  try
    Bucket := GetBucket(ADatabase, ACollection, False);
    for Index := 0 to Bucket.Count - 1 do
      if MatchesFilter(Bucket[Index], AFilterJson) then
      begin
        Removed := Bucket[Index];
        Bucket.Delete(Index);
        Result := 1;
        Break;
      end;
  finally
    FLock.Leave;
  end;
  if Result = 1 then
    Emit(mcoDelete, ADatabase, ACollection, Removed);
end;

function TMemoryMongoStore.DeleteMany(const ADatabase, ACollection,
  AFilterJson: string): Integer;
var
  Bucket: IList<string>;
  Index: Integer;
  Removed: IList<string>;
  Doc: string;
begin
  Result := 0;
  Removed := TCollections.CreateList<string>;
  FLock.Enter;
  try
    Bucket := GetBucket(ADatabase, ACollection, False);
    Index := 0;
    while Index < Bucket.Count do
    begin
      if MatchesFilter(Bucket[Index], AFilterJson) then
      begin
        Removed.Add(Bucket[Index]);
        Bucket.Delete(Index);
        Inc(Result);
      end
      else
        Inc(Index);
    end;
  finally
    FLock.Leave;
  end;
  for Doc in Removed do
    Emit(mcoDelete, ADatabase, ACollection, Doc);
end;

function TMemoryMongoStore.CountDocuments(const ADatabase, ACollection,
  AFilterJson: string): Integer;
begin
  Result := Find(ADatabase, ACollection, AFilterJson).Count;
end;

function TMemoryMongoStore.InsertMany(const ADatabase, ACollection: string;
  const ADocumentsJson: IList<string>): IList<string>;
var
  Doc: string;
  Bucket: IList<string>;
  Stored: string;
  Parsed: TJSONObject;
  Id: string;
  Emitted: IList<string>;
begin
  if ADocumentsJson = nil then
    raise EArgumentNilException.Create('ADocumentsJson');
  Result := TCollections.CreateList<string>;
  Emitted := TCollections.CreateList<string>;
  FLock.Enter;
  try
    Bucket := GetBucket(ADatabase, ACollection, True);
    for Doc in ADocumentsJson do
    begin
      Stored := EnsureId(Doc);
      EnforceUniqueIndexes(ADatabase, ACollection, Stored);
      Parsed := TJSONObject.ParseJSONValue(Stored) as TJSONObject;
      try
        Id := Parsed.Values['_id'].Value;
      finally
        Parsed.Free;
      end;
      Bucket.Add(Stored);
      Result.Add(Id);
      Emitted.Add(Stored);
    end;
  finally
    FLock.Leave;
  end;
  for Doc in Emitted do
    Emit(mcoInsert, ADatabase, ACollection, Doc);
end;

function TMemoryMongoStore.Aggregate(const ADatabase, ACollection,
  APipelineJson: string): IList<string>;
var
  Docs: IList<string>;
begin
  Docs := Find(ADatabase, ACollection, '{}');
  Result := TMongoAggregateRunner.Run(Docs, APipelineJson);
end;

function TMemoryMongoStore.CreateIndex(const ADatabase, ACollection, AKeysJson,
  AName: string; AUnique: Boolean): string;
var
  Bucket: IList<string>;
  Name: string;
  Def: TJSONObject;
  Keys: TJSONValue;
begin
  Keys := TJSONObject.ParseJSONValue(AKeysJson);
  if not (Keys is TJSONObject) then
  begin
    Keys.Free;
    raise EDextMongoException.Create('CreateIndex keys must be a JSON object');
  end;
  if AName = '' then
    Name := DefaultIndexName(AKeysJson)
  else
    Name := AName;
  Result := Name;
  Def := TJSONObject.Create;
  try
    Def.AddPair('name', Name);
    Def.AddPair('key', Keys);
    if AUnique then
      Def.AddPair('unique', TJSONTrue.Create)
    else
      Def.AddPair('unique', TJSONFalse.Create);
    FLock.Enter;
    try
      Bucket := GetIndexBucket(ADatabase, ACollection, True);
      Bucket.Add(Def.ToJSON);
    finally
      FLock.Leave;
    end;
  finally
    Def.Free;
  end;
end;

function TMemoryMongoStore.ListIndexes(const ADatabase,
  ACollection: string): IList<string>;
var
  Bucket: IList<string>;
  Item: string;
begin
  Result := TCollections.CreateList<string>;
  FLock.Enter;
  try
    Bucket := GetIndexBucket(ADatabase, ACollection, False);
    for Item in Bucket do
      Result.Add(Item);
  finally
    FLock.Leave;
  end;
end;

function TMemoryMongoStore.DropIndex(const ADatabase, ACollection,
  AName: string): Boolean;
var
  Bucket: IList<string>;
  Index: Integer;
  IndexObj: TJSONObject;
begin
  Result := False;
  FLock.Enter;
  try
    Bucket := GetIndexBucket(ADatabase, ACollection, False);
    for Index := 0 to Bucket.Count - 1 do
    begin
      IndexObj := TJSONObject.ParseJSONValue(Bucket[Index]) as TJSONObject;
      if IndexObj = nil then
        Continue;
      try
        if (IndexObj.Values['name'] <> nil) and
          (IndexObj.Values['name'].Value = AName) then
        begin
          Bucket.Delete(Index);
          Exit(True);
        end;
      finally
        IndexObj.Free;
      end;
    end;
  finally
    FLock.Leave;
  end;
end;

end.
