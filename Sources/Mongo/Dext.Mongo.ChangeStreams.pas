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
{  S81 — Mongo change streams (memory hub + watch API). Live Atlas pending. }
{                                                                           }
{***************************************************************************}
unit Dext.Mongo.ChangeStreams;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.Classes,
  System.JSON,
  System.SyncObjs,
  Dext.Collections,
  Dext.Collections.Dict,
  Dext.Mongo.Client;

type
  /// <summary>Change stream operation kinds (subset of MongoDB).</summary>
  TMongoChangeOperation = (
    mcoInsert,
    mcoUpdate,
    mcoReplace,
    mcoDelete
  );

  /// <summary>One change event (JSON document + typed fields).</summary>
  TMongoChangeEvent = record
    Operation: TMongoChangeOperation;
    Database: string;
    Collection: string;
    DocumentKey: string;
    FullDocumentJson: string;
    /// <summary>Raw change event JSON (Mongo-shaped).</summary>
    RawJson: string;
    class function OperationName(AOp: TMongoChangeOperation): string; static;
  end;

  /// <summary>Pull-style cursor over buffered change events.</summary>
  IMongoChangeStream = interface
    ['{B81C0030-2222-4333-8444-555566667790}']
    /// <summary>Pulls the next buffered event when available.</summary>
    function TryNext(out AEvent: TMongoChangeEvent): Boolean;
    /// <summary>Drains all buffered events into a list.</summary>
    function Drain: IList<TMongoChangeEvent>;
    /// <summary>Closes the cursor and unregisters from the hub.</summary>
    procedure Close;
    /// <summary>True while the cursor accepts events.</summary>
    function GetIsOpen: Boolean;
    /// <summary>True while the cursor accepts events.</summary>
    property IsOpen: Boolean read GetIsOpen;
  end;

  /// <summary>Internal sink so the hub can enqueue without hard casts.</summary>
  IMongoChangeStreamSink = interface
    ['{B81C0032-2222-4333-8444-555566667792}']
    procedure Enqueue(const AEvent: TMongoChangeEvent);
  end;

  /// <summary>
  ///   Store-side hub that publishes mutations and opens watch cursors.
  ///   Memory store implements this; wire/$changeStream is Cesar-gated live.
  /// </summary>
  IMongoChangeStreamHub = interface
    ['{B81C0031-2222-4333-8444-555566667791}']
    function Watch(const ADatabase, ACollection: string;
      const APipelineJson: string = '[]'): IMongoChangeStream;
    procedure Publish(const AEvent: TMongoChangeEvent);
  end;

  /// <summary>Helpers to open a watch against a store that exposes the hub.</summary>
  TMongoChangeStreams = class
  public
    /// <summary>Opens a watch when the store implements the hub; otherwise False.</summary>
    class function TryWatch(const AStore: IMongoDocumentStore;
      const ADatabase, ACollection: string;
      out AStream: IMongoChangeStream;
      const APipelineJson: string = '[]'): Boolean; static;
    /// <summary>Opens a watch or raises when the store has no hub.</summary>
    class function WatchOrRaise(const AStore: IMongoDocumentStore;
      const ADatabase, ACollection: string;
      const APipelineJson: string = '[]'): IMongoChangeStream; static;
    /// <summary>Builds a Mongo-shaped change event record.</summary>
    class function BuildEvent(AOp: TMongoChangeOperation;
      const ADatabase, ACollection, ADocumentKey, AFullDocumentJson: string): TMongoChangeEvent; static;
  end;

  /// <summary>In-process change stream hub used by <see cref="TMemoryMongoStore"/>.</summary>
  TMemoryChangeStreamHub = class(TInterfacedObject, IMongoChangeStreamHub)
  private
    FLock: TCriticalSection;
    FStreams: IList<IMongoChangeStream>;
  public
    /// <summary>Creates an empty hub.</summary>
    constructor Create;
    destructor Destroy; override;
    /// <summary>Opens a pull cursor for the collection.</summary>
    function Watch(const ADatabase, ACollection: string;
      const APipelineJson: string = '[]'): IMongoChangeStream;
    /// <summary>Fan-out a mutation to open cursors.</summary>
    procedure Publish(const AEvent: TMongoChangeEvent);
  end;

implementation

type
  TMemoryChangeStream = class(TInterfacedObject, IMongoChangeStream, IMongoChangeStreamSink)
  private
    FLock: TCriticalSection;
    FEvents: IList<TMongoChangeEvent>;
    FOpen: Boolean;
    FDatabase: string;
    FCollection: string;
    FMatchInsert: Boolean;
    FMatchUpdate: Boolean;
    FMatchDelete: Boolean;
    function MatchesOp(AOp: TMongoChangeOperation): Boolean;
  public
    constructor Create(const ADatabase, ACollection, APipelineJson: string);
    destructor Destroy; override;
    procedure Enqueue(const AEvent: TMongoChangeEvent);
    function TryNext(out AEvent: TMongoChangeEvent): Boolean;
    function Drain: IList<TMongoChangeEvent>;
    procedure Close;
    function GetIsOpen: Boolean;
  end;

{ TMongoChangeEvent }

class function TMongoChangeEvent.OperationName(AOp: TMongoChangeOperation): string;
begin
  case AOp of
    mcoInsert: Result := 'insert';
    mcoUpdate: Result := 'update';
    mcoReplace: Result := 'replace';
    mcoDelete: Result := 'delete';
  else
    Result := 'unknown';
  end;
end;

{ TMongoChangeStreams }

class function TMongoChangeStreams.BuildEvent(AOp: TMongoChangeOperation;
  const ADatabase, ACollection, ADocumentKey, AFullDocumentJson: string): TMongoChangeEvent;
var
  Obj, Ns, Key: TJSONObject;
begin
  Result.Operation := AOp;
  Result.Database := ADatabase;
  Result.Collection := ACollection;
  Result.DocumentKey := ADocumentKey;
  Result.FullDocumentJson := AFullDocumentJson;
  Obj := TJSONObject.Create;
  try
    Obj.AddPair('operationType', TMongoChangeEvent.OperationName(AOp));
    Ns := TJSONObject.Create;
    Ns.AddPair('db', ADatabase);
    Ns.AddPair('coll', ACollection);
    Obj.AddPair('ns', Ns);
    Key := TJSONObject.Create;
    Key.AddPair('_id', ADocumentKey);
    Obj.AddPair('documentKey', Key);
    if (AFullDocumentJson <> '') and (AOp <> mcoDelete) then
      Obj.AddPair('fullDocument', TJSONObject.ParseJSONValue(AFullDocumentJson));
    Result.RawJson := Obj.ToJSON;
  finally
    Obj.Free;
  end;
end;

class function TMongoChangeStreams.TryWatch(const AStore: IMongoDocumentStore;
  const ADatabase, ACollection: string; out AStream: IMongoChangeStream;
  const APipelineJson: string): Boolean;
var
  Hub: IMongoChangeStreamHub;
begin
  AStream := nil;
  Result := Supports(AStore, IMongoChangeStreamHub, Hub);
  if Result then
    AStream := Hub.Watch(ADatabase, ACollection, APipelineJson);
end;

class function TMongoChangeStreams.WatchOrRaise(const AStore: IMongoDocumentStore;
  const ADatabase, ACollection, APipelineJson: string): IMongoChangeStream;
begin
  if not TryWatch(AStore, ADatabase, ACollection, Result, APipelineJson) then
    raise EDextMongoException.Create(
      'Document store does not support change streams (IMongoChangeStreamHub)');
end;

{ TMemoryChangeStream }

constructor TMemoryChangeStream.Create(const ADatabase, ACollection,
  APipelineJson: string);
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FEvents := TCollections.CreateList<TMongoChangeEvent>;
  FOpen := True;
  FDatabase := ADatabase;
  FCollection := ACollection;
  // Default: all ops. Pipeline may restrict via [{"$match":{"operationType":"insert"}}]
  FMatchInsert := True;
  FMatchUpdate := True;
  FMatchDelete := True;
  if (APipelineJson <> '') and (APipelineJson <> '[]') then
  begin
    if Pos('"insert"', APipelineJson) > 0 then
    begin
      FMatchInsert := True;
      FMatchUpdate := Pos('"update"', APipelineJson) > 0;
      FMatchDelete := Pos('"delete"', APipelineJson) > 0;
      if (not FMatchUpdate) and (not FMatchDelete) and (Pos('"operationType"', APipelineJson) > 0) then
      begin
        // only insert mentioned
      end;
    end;
    if (Pos('"operationType":"insert"', APipelineJson) > 0) or
       (Pos('"operationType": "insert"', APipelineJson) > 0) then
    begin
      FMatchInsert := True;
      FMatchUpdate := False;
      FMatchDelete := False;
    end
    else if (Pos('"operationType":"update"', APipelineJson) > 0) or
            (Pos('"operationType": "update"', APipelineJson) > 0) then
    begin
      FMatchInsert := False;
      FMatchUpdate := True;
      FMatchDelete := False;
    end
    else if (Pos('"operationType":"delete"', APipelineJson) > 0) or
            (Pos('"operationType": "delete"', APipelineJson) > 0) then
    begin
      FMatchInsert := False;
      FMatchUpdate := False;
      FMatchDelete := True;
    end;
  end;
end;

destructor TMemoryChangeStream.Destroy;
begin
  FreeAndNil(FLock);
  inherited;
end;

function TMemoryChangeStream.MatchesOp(AOp: TMongoChangeOperation): Boolean;
begin
  case AOp of
    mcoInsert: Result := FMatchInsert;
    mcoUpdate, mcoReplace: Result := FMatchUpdate;
    mcoDelete: Result := FMatchDelete;
  else
    Result := False;
  end;
end;

procedure TMemoryChangeStream.Enqueue(const AEvent: TMongoChangeEvent);
begin
  if not FOpen then
    Exit;
  if not SameText(AEvent.Database, FDatabase) then
    Exit;
  if not SameText(AEvent.Collection, FCollection) then
    Exit;
  if not MatchesOp(AEvent.Operation) then
    Exit;
  FLock.Enter;
  try
    FEvents.Add(AEvent);
  finally
    FLock.Leave;
  end;
end;

function TMemoryChangeStream.TryNext(out AEvent: TMongoChangeEvent): Boolean;
begin
  FLock.Enter;
  try
    Result := FOpen and (FEvents.Count > 0);
    if Result then
    begin
      AEvent := FEvents[0];
      FEvents.Delete(0);
    end;
  finally
    FLock.Leave;
  end;
end;

function TMemoryChangeStream.Drain: IList<TMongoChangeEvent>;
var
  i: Integer;
begin
  Result := TCollections.CreateList<TMongoChangeEvent>;
  FLock.Enter;
  try
    for i := 0 to FEvents.Count - 1 do
      Result.Add(FEvents[i]);
    FEvents.Clear;
  finally
    FLock.Leave;
  end;
end;

procedure TMemoryChangeStream.Close;
begin
  FLock.Enter;
  try
    FOpen := False;
    FEvents.Clear;
  finally
    FLock.Leave;
  end;
end;

function TMemoryChangeStream.GetIsOpen: Boolean;
begin
  Result := FOpen;
end;

{ TMemoryChangeStreamHub }

constructor TMemoryChangeStreamHub.Create;
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FStreams := TCollections.CreateList<IMongoChangeStream>;
end;

destructor TMemoryChangeStreamHub.Destroy;
begin
  FreeAndNil(FLock);
  inherited;
end;

function TMemoryChangeStreamHub.Watch(const ADatabase, ACollection,
  APipelineJson: string): IMongoChangeStream;
var
  Stream: TMemoryChangeStream;
begin
  Stream := TMemoryChangeStream.Create(ADatabase, ACollection, APipelineJson);
  Result := Stream;
  FLock.Enter;
  try
    FStreams.Add(Result);
  finally
    FLock.Leave;
  end;
end;

procedure TMemoryChangeStreamHub.Publish(const AEvent: TMongoChangeEvent);
var
  S: IMongoChangeStream;
  Sink: IMongoChangeStreamSink;
  Alive: IList<IMongoChangeStream>;
begin
  Alive := TCollections.CreateList<IMongoChangeStream>;
  FLock.Enter;
  try
    for S in FStreams do
    begin
      if not S.IsOpen then
        Continue;
      if Supports(S, IMongoChangeStreamSink, Sink) then
        Sink.Enqueue(AEvent);
      Alive.Add(S);
    end;
    FStreams := Alive;
  finally
    FLock.Leave;
  end;
end;

end.
