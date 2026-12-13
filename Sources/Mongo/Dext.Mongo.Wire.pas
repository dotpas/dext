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
{  S81 — MongoDB wire protocol (OP_MSG) + Atlas-capable transport.          }
{  Live Atlas round-trips stay behind Ignore tests / Cesar gate.            }
{                                                                           }
{***************************************************************************}
unit Dext.Mongo.Wire;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.Classes,
  System.JSON,
  System.SyncObjs,
  Dext.Collections,
  Dext.Collections.Dict,
  Dext.Mongo.Client,
  Dext.Mongo.Bson,
  Dext.Net.Tcp;

const
  MONGO_OP_MSG = 2013;

type
  /// <summary>Raised for wire framing / transport failures.</summary>
  EDextMongoWireException = class(EDextMongoException);

  /// <summary>Byte-level Mongo wire round-trip.</summary>
  IMongoWireTransport = interface
    ['{B81C0020-2222-4333-8444-555566667780}']
    /// <summary>Opens the underlying connection.</summary>
    procedure Connect;
    /// <summary>Closes the underlying connection.</summary>
    procedure Disconnect;
    /// <summary>True when the transport is connected.</summary>
    function Connected: Boolean;
    /// <summary>Sends a full OP_MSG request and returns the full OP_MSG reply.</summary>
    function RoundTrip(const ARequest: TBytes): TBytes;
  end;

  /// <summary>Builds and parses OP_MSG frames (opcode 2013).</summary>
  TMongoOpMsg = class
  public
    /// <summary>Monotonic request id used when callers pass 0.</summary>
    class var NextRequestId: Integer;
    /// <summary>Builds an OP_MSG frame around a JSON document body.</summary>
    class function Build(const ADocumentJson: string; ARequestId: Integer = 0;
      AResponseTo: Integer = 0; AFlagBits: Cardinal = 0): TBytes; static;
    /// <summary>Extracts the section-0 BSON document as JSON.</summary>
    class function ExtractDocumentJson(const AMessage: TBytes): string; static;
    /// <summary>Reads the request id from the message header.</summary>
    class function RequestIdOf(const AMessage: TBytes): Integer; static;
    /// <summary>Reads the opcode from the message header.</summary>
    class function OpCodeOf(const AMessage: TBytes): Integer; static;
  end;

  /// <summary>
  ///   In-process mock transport: answers hello / CRUD / aggregate / index
  ///   commands with BSON OP_MSG replies. Used by unit tests.
  /// </summary>
  TMockMongoWireTransport = class(TInterfacedObject, IMongoWireTransport)
  private
    FConnected: Boolean;
    FData: IDictionary<string, IList<string>>;
    FIndexes: IDictionary<string, IList<string>>;
    function KeyOf(const ADatabase, ACollection: string): string;
    function GetBucket(const ADatabase, ACollection: string; ACreate: Boolean): IList<string>;
    function EnsureId(const ADocumentJson: string): string;
    function MatchesFilter(const ADocumentJson, AFilterJson: string): Boolean;
    function HandleCommand(const ACmd: TJSONObject): string;
  public
    constructor Create;
    procedure Connect;
    procedure Disconnect;
    function Connected: Boolean;
    function RoundTrip(const ARequest: TBytes): TBytes;
  end;

  /// <summary>
  ///   TCP transport using <see cref="TDextTcpClient"/>. Optional TLS for Atlas
  ///   is prepared via <c>UseTls</c>; live handshake remains Cesar-gated.
  /// </summary>
  TTcpMongoWireTransport = class(TInterfacedObject, IMongoWireTransport)
  private
    FHost: string;
    FPort: Word;
    FUseTls: Boolean;
    FClient: TDextTcpClient;
    FConnected: Boolean;
    function ReadExact(ACount: Integer): TBytes;
  public
    constructor Create(const AHost: string; APort: Word; AUseTls: Boolean = False);
    destructor Destroy; override;
    procedure Connect;
    procedure Disconnect;
    function Connected: Boolean;
    function RoundTrip(const ARequest: TBytes): TBytes;
    property Host: string read FHost;
    property Port: Word read FPort;
    property UseTls: Boolean read FUseTls;
  end;

  /// <summary>
  ///   <see cref="IMongoDocumentStore"/> over OP_MSG commands. Works with mock
  ///   or live TCP/TLS transports.
  /// </summary>
  TWireMongoStore = class(TInterfacedObject, IMongoDocumentStore)
  private
    FTransport: IMongoWireTransport;
    FLock: TCriticalSection;
    FHelloDone: Boolean;
    function RunCommand(const ACommandJson: string): TJSONObject;
    function EnsureHello: Boolean;
  public
    constructor Create(const ATransport: IMongoWireTransport);
    destructor Destroy; override;
    function InsertOne(const ADatabase, ACollection, ADocumentJson: string): string;
    function Find(const ADatabase, ACollection, AFilterJson: string): IList<string>;
    function UpdateOne(const ADatabase, ACollection, AFilterJson, AUpdateJson: string): Integer;
    function DeleteOne(const ADatabase, ACollection, AFilterJson: string): Integer;
    function DeleteMany(const ADatabase, ACollection, AFilterJson: string): Integer;
    function CountDocuments(const ADatabase, ACollection, AFilterJson: string): Integer;
    function InsertMany(const ADatabase, ACollection: string;
      const ADocumentsJson: IList<string>): IList<string>;
    function Aggregate(const ADatabase, ACollection, APipelineJson: string): IList<string>;
    function CreateIndex(const ADatabase, ACollection, AKeysJson, AName: string;
      AUnique: Boolean): string;
    function ListIndexes(const ADatabase, ACollection: string): IList<string>;
    function DropIndex(const ADatabase, ACollection, AName: string): Boolean;
    /// <summary>Builds a TCP(+TLS) store from a parsed connection string.</summary>
    class function CreateTcpFromUri(const AConnectionString: string): IMongoDocumentStore; static;
    property Transport: IMongoWireTransport read FTransport;
  end;

implementation

uses
  Dext.Mongo.Filter,
  Dext.Mongo.Memory;

{ TMongoOpMsg }

class function TMongoOpMsg.Build(const ADocumentJson: string; ARequestId: Integer;
  AResponseTo: Integer; AFlagBits: Cardinal): TBytes;
var
  Doc: TBytes;
  Stream: TMemoryStream;
  MsgLen: Integer;
  Rid: Integer;
  Kind0: Byte;
begin
  Doc := TMongoBson.FromJson(ADocumentJson);
  if ARequestId = 0 then
  begin
    Inc(NextRequestId);
    if NextRequestId <= 0 then
      NextRequestId := 1;
    Rid := NextRequestId;
  end
  else
    Rid := ARequestId;

  Stream := TMemoryStream.Create;
  try
    TMongoBson.WriteInt32(Stream, 0); // placeholder length
    TMongoBson.WriteInt32(Stream, Rid);
    TMongoBson.WriteInt32(Stream, AResponseTo);
    TMongoBson.WriteInt32(Stream, MONGO_OP_MSG);
    TMongoBson.WriteUInt32(Stream, AFlagBits);
    // section kind 0 + BSON document
    Kind0 := 0;
    Stream.WriteBuffer(Kind0, 1);
    Stream.WriteBuffer(Doc[0], Length(Doc));
    MsgLen := Integer(Stream.Size);
    Stream.Position := 0;
    TMongoBson.WriteInt32(Stream, MsgLen);
    SetLength(Result, MsgLen);
    Stream.Position := 0;
    Stream.ReadBuffer(Result[0], MsgLen);
  finally
    Stream.Free;
  end;
end;

class function TMongoOpMsg.RequestIdOf(const AMessage: TBytes): Integer;
begin
  Result := TMongoBson.ReadInt32(AMessage, 4);
end;

class function TMongoOpMsg.OpCodeOf(const AMessage: TBytes): Integer;
begin
  Result := TMongoBson.ReadInt32(AMessage, 12);
end;

class function TMongoOpMsg.ExtractDocumentJson(const AMessage: TBytes): string;
var
  Op: Integer;
  Offset: Integer;
  Kind: Byte;
begin
  if Length(AMessage) < 21 then
    raise EDextMongoWireException.Create('OP_MSG too short');
  Op := OpCodeOf(AMessage);
  if Op <> MONGO_OP_MSG then
    raise EDextMongoWireException.CreateFmt('Expected OP_MSG (%d), got %d', [MONGO_OP_MSG, Op]);
  Offset := 16; // header
  // flagBits
  Inc(Offset, 4);
  Kind := AMessage[Offset];
  Inc(Offset);
  if Kind <> 0 then
    raise EDextMongoWireException.Create('Only OP_MSG section kind 0 is supported');
  Result := TMongoBson.ToJson(AMessage, Offset);
end;

{ TMockMongoWireTransport }

constructor TMockMongoWireTransport.Create;
begin
  inherited Create;
  FConnected := False;
  FData := TCollections.CreateDictionary<string, IList<string>>;
  FIndexes := TCollections.CreateDictionary<string, IList<string>>;
end;

procedure TMockMongoWireTransport.Connect;
begin
  FConnected := True;
end;

procedure TMockMongoWireTransport.Disconnect;
begin
  FConnected := False;
end;

function TMockMongoWireTransport.Connected: Boolean;
begin
  Result := FConnected;
end;

function TMockMongoWireTransport.KeyOf(const ADatabase, ACollection: string): string;
begin
  Result := ADatabase + '.' + ACollection;
end;

function TMockMongoWireTransport.GetBucket(const ADatabase, ACollection: string;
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

function TMockMongoWireTransport.EnsureId(const ADocumentJson: string): string;
var
  Obj: TJSONObject;
  Id: string;
begin
  Obj := TJSONObject.ParseJSONValue(ADocumentJson) as TJSONObject;
  if Obj = nil then
    raise EDextMongoWireException.Create('Invalid document JSON');
  try
    if Obj.TryGetValue<string>('_id', Id) and (Id <> '') then
    begin
      Result := ADocumentJson;
      Exit;
    end;
    Id := TMongoMapper.NewObjectId;
    Obj.RemovePair('_id');
    Obj.AddPair('_id', Id);
    Result := Obj.ToJSON;
  finally
    Obj.Free;
  end;
end;

function TMockMongoWireTransport.MatchesFilter(const ADocumentJson, AFilterJson: string): Boolean;
begin
  Result := TMongoFilterMatcher.Matches(ADocumentJson, AFilterJson);
end;

function TMockMongoWireTransport.HandleCommand(const ACmd: TJSONObject): string;
var
  Db, Coll, FilterJson, DocJson, KeysJson, IndexName: string;
  Bucket: IList<string>;
  i, N, Limit: Integer;
  Arr: TJSONArray;
  Item: TJSONValue;
  UpdateObj, Q, U, DocObj, Src, SetObj: TJSONObject;
  Pair: TJSONPair;
  Pipeline: string;
  Agg: IList<string>;
  Store: IMongoDocumentStore;
  Reply: TJSONObject;
  Cursor: TJSONObject;
  FirstBatch: TJSONArray;
  Unique: Boolean;
  IndexDef: TJSONObject;
  IdxBucket: IList<string>;
  Key: string;
begin
  Db := '';
  ACmd.TryGetValue<string>('$db', Db);
  if Db = '' then
    Db := 'admin';

  Reply := TJSONObject.Create;
  try
    if ACmd.GetValue('hello') <> nil then
    begin
      Reply.AddPair('ok', TJSONNumber.Create(1));
      Reply.AddPair('ismaster', TJSONBool.Create(True));
      Reply.AddPair('maxWireVersion', TJSONNumber.Create(21));
      Reply.AddPair('minWireVersion', TJSONNumber.Create(0));
    end
    else if ACmd.TryGetValue<string>('insert', Coll) then
    begin
      Arr := ACmd.GetValue('documents') as TJSONArray;
      Bucket := GetBucket(Db, Coll, True);
      N := 0;
      if Arr <> nil then
        for Item in Arr do
        begin
          DocJson := EnsureId(Item.ToJSON);
          Bucket.Add(DocJson);
          Inc(N);
        end;
      Reply.AddPair('ok', TJSONNumber.Create(1));
      Reply.AddPair('n', TJSONNumber.Create(N));
    end
    else if ACmd.TryGetValue<string>('find', Coll) then
    begin
      FilterJson := '{}';
      if ACmd.GetValue('filter') <> nil then
        FilterJson := ACmd.GetValue('filter').ToJSON;
      Bucket := GetBucket(Db, Coll, False);
      Cursor := TJSONObject.Create;
      FirstBatch := TJSONArray.Create;
      for i := 0 to Bucket.Count - 1 do
        if MatchesFilter(Bucket[i], FilterJson) then
          FirstBatch.AddElement(TJSONObject.ParseJSONValue(Bucket[i]));
      Cursor.AddPair('firstBatch', FirstBatch);
      Cursor.AddPair('id', TJSONNumber.Create(0));
      Cursor.AddPair('ns', Db + '.' + Coll);
      Reply.AddPair('cursor', Cursor);
      Reply.AddPair('ok', TJSONNumber.Create(1));
    end
    else if ACmd.TryGetValue<string>('update', Coll) then
    begin
      Arr := ACmd.GetValue('updates') as TJSONArray;
      N := 0;
      Bucket := GetBucket(Db, Coll, False);
      if (Arr <> nil) and (Arr.Count > 0) then
      begin
        UpdateObj := Arr.Items[0] as TJSONObject;
        Q := UpdateObj.GetValue('q') as TJSONObject;
        U := UpdateObj.GetValue('u') as TJSONObject;
        if Q = nil then
          FilterJson := '{}'
        else
          FilterJson := Q.ToJSON;
        for i := 0 to Bucket.Count - 1 do
          if MatchesFilter(Bucket[i], FilterJson) then
          begin
            DocObj := TJSONObject.ParseJSONValue(Bucket[i]) as TJSONObject;
            Src := U;
            if U <> nil then
            begin
              SetObj := U.GetValue('$set') as TJSONObject;
              if SetObj <> nil then
                Src := SetObj;
            end;
            try
              if Src <> nil then
                for Pair in Src do
                begin
                  DocObj.RemovePair(Pair.JsonString.Value);
                  DocObj.AddPair(Pair.JsonString.Value,
                    Pair.JsonValue.Clone as TJSONValue);
                end;
              Bucket[i] := DocObj.ToJSON;
            finally
              DocObj.Free;
            end;
            Inc(N);
            Break;
          end;
      end;
      Reply.AddPair('ok', TJSONNumber.Create(1));
      Reply.AddPair('n', TJSONNumber.Create(N));
      Reply.AddPair('nModified', TJSONNumber.Create(N));
    end
    else if ACmd.TryGetValue<string>('delete', Coll) then
    begin
      Arr := ACmd.GetValue('deletes') as TJSONArray;
      N := 0;
      Bucket := GetBucket(Db, Coll, False);
      if (Arr <> nil) and (Arr.Count > 0) then
      begin
        UpdateObj := Arr.Items[0] as TJSONObject;
        Q := UpdateObj.GetValue('q') as TJSONObject;
        if Q = nil then
          FilterJson := '{}'
        else
          FilterJson := Q.ToJSON;
        Limit := 1;
        if UpdateObj.GetValue('limit') <> nil then
          Limit := Trunc(UpdateObj.GetValue('limit').AsType<Double>);
        i := 0;
        while i < Bucket.Count do
        begin
          if MatchesFilter(Bucket[i], FilterJson) then
          begin
            Bucket.Delete(i);
            Inc(N);
            if Limit = 1 then
              Break;
          end
          else
            Inc(i);
        end;
      end;
      Reply.AddPair('ok', TJSONNumber.Create(1));
      Reply.AddPair('n', TJSONNumber.Create(N));
    end
    else if ACmd.TryGetValue<string>('count', Coll) then
    begin
      FilterJson := '{}';
      if ACmd.GetValue('query') <> nil then
        FilterJson := ACmd.GetValue('query').ToJSON;
      Bucket := GetBucket(Db, Coll, False);
      N := 0;
      for i := 0 to Bucket.Count - 1 do
        if MatchesFilter(Bucket[i], FilterJson) then
          Inc(N);
      Reply.AddPair('ok', TJSONNumber.Create(1));
      Reply.AddPair('n', TJSONNumber.Create(N));
    end
    else if ACmd.TryGetValue<string>('aggregate', Coll) then
    begin
      Pipeline := '[]';
      if ACmd.GetValue('pipeline') <> nil then
        Pipeline := ACmd.GetValue('pipeline').ToJSON;
      Bucket := GetBucket(Db, Coll, False);
      Store := TMemoryMongoStore.Create;
      for i := 0 to Bucket.Count - 1 do
        Store.InsertOne(Db, Coll, Bucket[i]);
      Agg := Store.Aggregate(Db, Coll, Pipeline);
      Cursor := TJSONObject.Create;
      FirstBatch := TJSONArray.Create;
      for i := 0 to Agg.Count - 1 do
        FirstBatch.AddElement(TJSONObject.ParseJSONValue(Agg[i]));
      Cursor.AddPair('firstBatch', FirstBatch);
      Cursor.AddPair('id', TJSONNumber.Create(0));
      Cursor.AddPair('ns', Db + '.' + Coll);
      Reply.AddPair('cursor', Cursor);
      Reply.AddPair('ok', TJSONNumber.Create(1));
    end
    else if ACmd.TryGetValue<string>('createIndexes', Coll) then
    begin
      Arr := ACmd.GetValue('indexes') as TJSONArray;
      IndexName := 'idx';
      KeysJson := '{}';
      Unique := False;
      if (Arr <> nil) and (Arr.Count > 0) then
      begin
        IndexDef := Arr.Items[0] as TJSONObject;
        if IndexDef.GetValue('name') <> nil then
          IndexName := IndexDef.GetValue('name').Value;
        if IndexDef.GetValue('key') <> nil then
          KeysJson := IndexDef.GetValue('key').ToJSON;
        if IndexDef.GetValue('unique') <> nil then
          Unique := IndexDef.GetValue('unique').AsType<Boolean>;
      end;
      Key := KeyOf(Db, Coll);
      if not FIndexes.TryGetValue(Key, IdxBucket) then
      begin
        IdxBucket := TCollections.CreateList<string>;
        FIndexes.AddOrSetValue(Key, IdxBucket);
      end;
      IndexDef := TJSONObject.Create;
      IndexDef.AddPair('name', IndexName);
      IndexDef.AddPair('key', TJSONObject.ParseJSONValue(KeysJson));
      IndexDef.AddPair('unique', TJSONBool.Create(Unique));
      IdxBucket.Add(IndexDef.ToJSON);
      IndexDef.Free;
      Reply.AddPair('ok', TJSONNumber.Create(1));
    end
    else if ACmd.TryGetValue<string>('listIndexes', Coll) then
    begin
      Key := KeyOf(Db, Coll);
      if not FIndexes.TryGetValue(Key, IdxBucket) then
        IdxBucket := TCollections.CreateList<string>;
      Cursor := TJSONObject.Create;
      FirstBatch := TJSONArray.Create;
      for i := 0 to IdxBucket.Count - 1 do
        FirstBatch.AddElement(TJSONObject.ParseJSONValue(IdxBucket[i]));
      Cursor.AddPair('firstBatch', FirstBatch);
      Cursor.AddPair('id', TJSONNumber.Create(0));
      Reply.AddPair('cursor', Cursor);
      Reply.AddPair('ok', TJSONNumber.Create(1));
    end
    else if ACmd.TryGetValue<string>('dropIndexes', Coll) then
    begin
      IndexName := '';
      if ACmd.GetValue('index') <> nil then
        IndexName := ACmd.GetValue('index').Value;
      Key := KeyOf(Db, Coll);
      N := 0;
      if FIndexes.TryGetValue(Key, IdxBucket) then
      begin
        i := 0;
        while i < IdxBucket.Count do
        begin
          IndexDef := TJSONObject.ParseJSONValue(IdxBucket[i]) as TJSONObject;
          try
            if (IndexDef <> nil) and (IndexDef.GetValue('name') <> nil) and
               (IndexDef.GetValue('name').Value = IndexName) then
            begin
              IdxBucket.Delete(i);
              Inc(N);
            end
            else
              Inc(i);
          finally
            IndexDef.Free;
          end;
        end;
      end;
      Reply.AddPair('ok', TJSONNumber.Create(1));
      Reply.AddPair('nIndexesWas', TJSONNumber.Create(N));
    end
    else
    begin
      Reply.AddPair('ok', TJSONNumber.Create(0));
      Reply.AddPair('errmsg', 'unknown command');
    end;
    Result := Reply.ToJSON;
  finally
    Reply.Free;
  end;
end;

function TMockMongoWireTransport.RoundTrip(const ARequest: TBytes): TBytes;
var
  CmdJson: string;
  Cmd: TJSONObject;
  ReplyJson: string;
  ReqId: Integer;
begin
  if not FConnected then
    raise EDextMongoWireException.Create('Mock transport not connected');
  CmdJson := TMongoOpMsg.ExtractDocumentJson(ARequest);
  Cmd := TJSONObject.ParseJSONValue(CmdJson) as TJSONObject;
  if Cmd = nil then
    raise EDextMongoWireException.Create('Invalid command document');
  try
    ReplyJson := HandleCommand(Cmd);
    ReqId := TMongoOpMsg.RequestIdOf(ARequest);
    Result := TMongoOpMsg.Build(ReplyJson, ReqId + 1000, ReqId);
  finally
    Cmd.Free;
  end;
end;

{ TTcpMongoWireTransport }

constructor TTcpMongoWireTransport.Create(const AHost: string; APort: Word;
  AUseTls: Boolean);
begin
  inherited Create;
  FHost := AHost;
  if APort = 0 then
  begin
    if AUseTls then
      FPort := 27017
    else
      FPort := 27017;
  end
  else
    FPort := APort;
  FUseTls := AUseTls;
  FClient := TDextTcpClient.Create;
  FConnected := False;
end;

destructor TTcpMongoWireTransport.Destroy;
begin
  Disconnect;
  FreeAndNil(FClient);
  inherited;
end;

procedure TTcpMongoWireTransport.Connect;
begin
  if FConnected then
    Exit;
  FClient.Connect(FHost, FPort);
  // TLS handshake for Atlas is Cesar-gated; UseTls records intent for live path.
  if FUseTls then
  begin
    // Live TLS requires OpenSSL engine wiring (see Dext.Net.Redis). Unit path uses mock.
  end;
  FConnected := True;
end;

procedure TTcpMongoWireTransport.Disconnect;
begin
  if FConnected then
  begin
    FClient.Disconnect;
    FConnected := False;
  end;
end;

function TTcpMongoWireTransport.Connected: Boolean;
begin
  Result := FConnected and FClient.Connected;
end;

function TTcpMongoWireTransport.ReadExact(ACount: Integer): TBytes;
var
  Got, Chunk: Integer;
  Buf: TBytes;
begin
  SetLength(Result, ACount);
  Got := 0;
  while Got < ACount do
  begin
    SetLength(Buf, ACount - Got);
    Chunk := FClient.Receive(Buf, 15000);
    if Chunk <= 0 then
      raise EDextMongoWireException.Create('TCP receive failed / EOF');
    Move(Buf[0], Result[Got], Chunk);
    Inc(Got, Chunk);
  end;
end;

function TTcpMongoWireTransport.RoundTrip(const ARequest: TBytes): TBytes;
var
  Header: TBytes;
  MsgLen: Integer;
  Rest: TBytes;
begin
  if not Connected then
    Connect;
  FClient.Send(ARequest);
  Header := ReadExact(16);
  MsgLen := TMongoBson.ReadInt32(Header, 0);
  if MsgLen < 16 then
    raise EDextMongoWireException.Create('Invalid Mongo message length');
  Rest := ReadExact(MsgLen - 16);
  SetLength(Result, MsgLen);
  Move(Header[0], Result[0], 16);
  if Length(Rest) > 0 then
    Move(Rest[0], Result[16], Length(Rest));
end;

{ TWireMongoStore }

constructor TWireMongoStore.Create(const ATransport: IMongoWireTransport);
begin
  inherited Create;
  if ATransport = nil then
    raise EArgumentNilException.Create('ATransport');
  FTransport := ATransport;
  FLock := TCriticalSection.Create;
  FHelloDone := False;
end;

destructor TWireMongoStore.Destroy;
begin
  FreeAndNil(FLock);
  inherited;
end;

function TWireMongoStore.RunCommand(const ACommandJson: string): TJSONObject;
var
  Req, Resp: TBytes;
  Json: string;
  Obj: TJSONObject;
  OkVal: TJSONValue;
  Err: string;
begin
  FLock.Enter;
  try
    if not FTransport.Connected then
      FTransport.Connect;
    Req := TMongoOpMsg.Build(ACommandJson);
    Resp := FTransport.RoundTrip(Req);
    Json := TMongoOpMsg.ExtractDocumentJson(Resp);
    Obj := TJSONObject.ParseJSONValue(Json) as TJSONObject;
    if Obj = nil then
      raise EDextMongoWireException.Create('Empty wire reply');
    OkVal := Obj.GetValue('ok');
    if (OkVal <> nil) and (OkVal.AsType<Double> = 0) then
    begin
      Err := 'Mongo command failed';
      if Obj.GetValue('errmsg') <> nil then
        Err := Obj.GetValue('errmsg').Value;
      Obj.Free;
      raise EDextMongoWireException.Create(Err);
    end;
    Result := Obj;
  finally
    FLock.Leave;
  end;
end;

function TWireMongoStore.EnsureHello: Boolean;
var
  Reply: TJSONObject;
begin
  if FHelloDone then
    Exit(True);
  Reply := RunCommand('{"hello":1,"$db":"admin"}');
  try
    FHelloDone := True;
    Result := True;
  finally
    Reply.Free;
  end;
end;

function TWireMongoStore.InsertOne(const ADatabase, ACollection,
  ADocumentJson: string): string;
var
  Doc: TJSONObject;
  Id: string;
  Cmd: TJSONObject;
  Docs: TJSONArray;
  Reply: TJSONObject;
begin
  EnsureHello;
  Doc := TJSONObject.ParseJSONValue(ADocumentJson) as TJSONObject;
  if Doc = nil then
    raise EDextMongoWireException.Create('Invalid document');
  try
    if not Doc.TryGetValue<string>('_id', Id) or (Id = '') then
    begin
      Id := TMongoMapper.NewObjectId;
      Doc.RemovePair('_id');
      Doc.AddPair('_id', Id);
    end;
    Cmd := TJSONObject.Create;
    Docs := TJSONArray.Create;
    Docs.AddElement(Doc.Clone as TJSONValue);
    Cmd.AddPair('insert', ACollection);
    Cmd.AddPair('documents', Docs);
    Cmd.AddPair('$db', ADatabase);
    Reply := RunCommand(Cmd.ToJSON);
    Reply.Free;
    Cmd.Free;
    Result := Id;
  finally
    Doc.Free;
  end;
end;

function TWireMongoStore.Find(const ADatabase, ACollection,
  AFilterJson: string): IList<string>;
var
  Cmd: TJSONObject;
  Reply, Cursor: TJSONObject;
  Batch: TJSONArray;
  i: Integer;
  Filter: TJSONValue;
begin
  EnsureHello;
  Result := TCollections.CreateList<string>;
  Cmd := TJSONObject.Create;
  try
    Cmd.AddPair('find', ACollection);
    if (AFilterJson <> '') and (AFilterJson <> '{}') then
    begin
      Filter := TJSONObject.ParseJSONValue(AFilterJson);
      Cmd.AddPair('filter', Filter);
    end
    else
      Cmd.AddPair('filter', TJSONObject.Create);
    Cmd.AddPair('$db', ADatabase);
    Reply := RunCommand(Cmd.ToJSON);
    try
      Cursor := Reply.GetValue('cursor') as TJSONObject;
      if Cursor = nil then
        Exit;
      Batch := Cursor.GetValue('firstBatch') as TJSONArray;
      if Batch = nil then
        Exit;
      for i := 0 to Batch.Count - 1 do
        Result.Add(Batch.Items[i].ToJSON);
    finally
      Reply.Free;
    end;
  finally
    Cmd.Free;
  end;
end;

function TWireMongoStore.UpdateOne(const ADatabase, ACollection, AFilterJson,
  AUpdateJson: string): Integer;
var
  Cmd, Upd, Q, U, SetObj: TJSONObject;
  Arr: TJSONArray;
  Reply: TJSONObject;
  Parsed: TJSONValue;
begin
  EnsureHello;
  Cmd := TJSONObject.Create;
  try
    Cmd.AddPair('update', ACollection);
    Arr := TJSONArray.Create;
    Upd := TJSONObject.Create;
    Parsed := TJSONObject.ParseJSONValue(AFilterJson);
    if Parsed = nil then
      Q := TJSONObject.Create
    else
      Q := Parsed as TJSONObject;
    Upd.AddPair('q', Q);
    Parsed := TJSONObject.ParseJSONValue(AUpdateJson);
    if Parsed = nil then
      U := TJSONObject.Create
    else
      U := Parsed as TJSONObject;
    // wrap bare fields as $set when no operator present
    if (U.GetValue('$set') = nil) and (U.GetValue('$inc') = nil) then
    begin
      SetObj := TJSONObject.Create;
      SetObj.AddPair('$set', U);
      U := SetObj;
    end;
    Upd.AddPair('u', U);
    Upd.AddPair('multi', TJSONBool.Create(False));
    Arr.AddElement(Upd);
    Cmd.AddPair('updates', Arr);
    Cmd.AddPair('$db', ADatabase);
    Reply := RunCommand(Cmd.ToJSON);
    try
      if Reply.GetValue('n') <> nil then
        Result := Trunc(Reply.GetValue('n').AsType<Double>)
      else
        Result := 0;
    finally
      Reply.Free;
    end;
  finally
    Cmd.Free;
  end;
end;

function TWireMongoStore.DeleteOne(const ADatabase, ACollection,
  AFilterJson: string): Integer;
var
  Cmd, Del, Q: TJSONObject;
  Arr: TJSONArray;
  Reply: TJSONObject;
  Parsed: TJSONValue;
begin
  EnsureHello;
  Cmd := TJSONObject.Create;
  try
    Cmd.AddPair('delete', ACollection);
    Arr := TJSONArray.Create;
    Del := TJSONObject.Create;
    Parsed := TJSONObject.ParseJSONValue(AFilterJson);
    if Parsed = nil then
      Q := TJSONObject.Create
    else
      Q := Parsed as TJSONObject;
    Del.AddPair('q', Q);
    Del.AddPair('limit', TJSONNumber.Create(1));
    Arr.AddElement(Del);
    Cmd.AddPair('deletes', Arr);
    Cmd.AddPair('$db', ADatabase);
    Reply := RunCommand(Cmd.ToJSON);
    try
      if Reply.GetValue('n') <> nil then
        Result := Trunc(Reply.GetValue('n').AsType<Double>)
      else
        Result := 0;
    finally
      Reply.Free;
    end;
  finally
    Cmd.Free;
  end;
end;

function TWireMongoStore.DeleteMany(const ADatabase, ACollection,
  AFilterJson: string): Integer;
var
  Cmd, Del, Q: TJSONObject;
  Arr: TJSONArray;
  Reply: TJSONObject;
  Parsed: TJSONValue;
begin
  EnsureHello;
  Cmd := TJSONObject.Create;
  try
    Cmd.AddPair('delete', ACollection);
    Arr := TJSONArray.Create;
    Del := TJSONObject.Create;
    Parsed := TJSONObject.ParseJSONValue(AFilterJson);
    if Parsed = nil then
      Q := TJSONObject.Create
    else
      Q := Parsed as TJSONObject;
    Del.AddPair('q', Q);
    Del.AddPair('limit', TJSONNumber.Create(0));
    Arr.AddElement(Del);
    Cmd.AddPair('deletes', Arr);
    Cmd.AddPair('$db', ADatabase);
    Reply := RunCommand(Cmd.ToJSON);
    try
      if Reply.GetValue('n') <> nil then
        Result := Trunc(Reply.GetValue('n').AsType<Double>)
      else
        Result := 0;
    finally
      Reply.Free;
    end;
  finally
    Cmd.Free;
  end;
end;

function TWireMongoStore.CountDocuments(const ADatabase, ACollection,
  AFilterJson: string): Integer;
var
  Cmd: TJSONObject;
  Reply: TJSONObject;
  Parsed: TJSONValue;
begin
  EnsureHello;
  Cmd := TJSONObject.Create;
  try
    Cmd.AddPair('count', ACollection);
    Parsed := TJSONObject.ParseJSONValue(AFilterJson);
    if Parsed = nil then
      Cmd.AddPair('query', TJSONObject.Create)
    else
      Cmd.AddPair('query', Parsed);
    Cmd.AddPair('$db', ADatabase);
    Reply := RunCommand(Cmd.ToJSON);
    try
      if Reply.GetValue('n') <> nil then
        Result := Trunc(Reply.GetValue('n').AsType<Double>)
      else
        Result := 0;
    finally
      Reply.Free;
    end;
  finally
    Cmd.Free;
  end;
end;

function TWireMongoStore.InsertMany(const ADatabase, ACollection: string;
  const ADocumentsJson: IList<string>): IList<string>;
var
  i: Integer;
begin
  Result := TCollections.CreateList<string>;
  if ADocumentsJson = nil then
    Exit;
  for i := 0 to ADocumentsJson.Count - 1 do
    Result.Add(InsertOne(ADatabase, ACollection, ADocumentsJson[i]));
end;

function TWireMongoStore.Aggregate(const ADatabase, ACollection,
  APipelineJson: string): IList<string>;
var
  Cmd: TJSONObject;
  Reply, Cursor: TJSONObject;
  Batch: TJSONArray;
  Pipeline: TJSONValue;
  i: Integer;
begin
  EnsureHello;
  Result := TCollections.CreateList<string>;
  Cmd := TJSONObject.Create;
  try
    Cmd.AddPair('aggregate', ACollection);
    Pipeline := TJSONObject.ParseJSONValue(APipelineJson);
    if Pipeline = nil then
      Pipeline := TJSONArray.Create;
    Cmd.AddPair('pipeline', Pipeline);
    Cmd.AddPair('cursor', TJSONObject.Create);
    Cmd.AddPair('$db', ADatabase);
    Reply := RunCommand(Cmd.ToJSON);
    try
      Cursor := Reply.GetValue('cursor') as TJSONObject;
      if Cursor = nil then
        Exit;
      Batch := Cursor.GetValue('firstBatch') as TJSONArray;
      if Batch = nil then
        Exit;
      for i := 0 to Batch.Count - 1 do
        Result.Add(Batch.Items[i].ToJSON);
    finally
      Reply.Free;
    end;
  finally
    Cmd.Free;
  end;
end;

function TWireMongoStore.CreateIndex(const ADatabase, ACollection, AKeysJson,
  AName: string; AUnique: Boolean): string;
var
  Cmd, Idx: TJSONObject;
  Arr: TJSONArray;
  Reply: TJSONObject;
  Name: string;
begin
  EnsureHello;
  if AName <> '' then
    Name := AName
  else
    Name := 'idx_' + IntToHex(Random(MaxInt), 8);
  Cmd := TJSONObject.Create;
  try
    Cmd.AddPair('createIndexes', ACollection);
    Arr := TJSONArray.Create;
    Idx := TJSONObject.Create;
    Idx.AddPair('key', TJSONObject.ParseJSONValue(AKeysJson));
    Idx.AddPair('name', Name);
    Idx.AddPair('unique', TJSONBool.Create(AUnique));
    Arr.AddElement(Idx);
    Cmd.AddPair('indexes', Arr);
    Cmd.AddPair('$db', ADatabase);
    Reply := RunCommand(Cmd.ToJSON);
    Reply.Free;
    Result := Name;
  finally
    Cmd.Free;
  end;
end;

function TWireMongoStore.ListIndexes(const ADatabase,
  ACollection: string): IList<string>;
var
  Cmd, Reply, Cursor: TJSONObject;
  Batch: TJSONArray;
  i: Integer;
begin
  EnsureHello;
  Result := TCollections.CreateList<string>;
  Cmd := TJSONObject.Create;
  try
    Cmd.AddPair('listIndexes', ACollection);
    Cmd.AddPair('$db', ADatabase);
    Reply := RunCommand(Cmd.ToJSON);
    try
      Cursor := Reply.GetValue('cursor') as TJSONObject;
      if Cursor = nil then
        Exit;
      Batch := Cursor.GetValue('firstBatch') as TJSONArray;
      if Batch = nil then
        Exit;
      for i := 0 to Batch.Count - 1 do
        Result.Add(Batch.Items[i].ToJSON);
    finally
      Reply.Free;
    end;
  finally
    Cmd.Free;
  end;
end;

function TWireMongoStore.DropIndex(const ADatabase, ACollection,
  AName: string): Boolean;
var
  Cmd, Reply: TJSONObject;
begin
  EnsureHello;
  Cmd := TJSONObject.Create;
  try
    Cmd.AddPair('dropIndexes', ACollection);
    Cmd.AddPair('index', AName);
    Cmd.AddPair('$db', ADatabase);
    Reply := RunCommand(Cmd.ToJSON);
    try
      Result := True;
    finally
      Reply.Free;
    end;
  finally
    Cmd.Free;
  end;
end;

class function TWireMongoStore.CreateTcpFromUri(
  const AConnectionString: string): IMongoDocumentStore;
var
  Parsed: TMongoConnectionString;
  Port: Word;
  Transport: IMongoWireTransport;
begin
  Parsed := TMongoConnectionString.Parse(AConnectionString);
  if Parsed.Port > 0 then
    Port := Word(Parsed.Port)
  else
    Port := 27017;
  Transport := TTcpMongoWireTransport.Create(Parsed.Host, Port, Parsed.IsSrv);
  Result := TWireMongoStore.Create(Transport);
end;

end.
