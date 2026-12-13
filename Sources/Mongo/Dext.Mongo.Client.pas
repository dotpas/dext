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
{  S81 — Document-oriented Mongo client surfaces (C# driver mental model).  }
{                                                                           }
{***************************************************************************}
unit Dext.Mongo.Client;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.Classes,
  System.Rtti,
  System.TypInfo,
  System.JSON,
  Dext.Collections,
  Dext.Json,
  Dext.Mongo.Attributes,
  Dext.Logging.Tracing,
  Dext.Types.UUID;

type
  /// <summary>Raised for Mongo client / store errors.</summary>
  EDextMongoException = class(Exception);

  /// <summary>Parsed MongoDB connection string (mongodb / mongodb+srv).</summary>
  TMongoConnectionString = record
    /// <summary>Original connection string.</summary>
    Raw: string;
    /// <summary>True when scheme is mongodb+srv.</summary>
    IsSrv: Boolean;
    /// <summary>Primary host (first host in the URI).</summary>
    Host: string;
    /// <summary>Port when present (0 for srv defaults).</summary>
    Port: Integer;
    /// <summary>Database path segment when present.</summary>
    Database: string;
    /// <summary>User name when present.</summary>
    Username: string;
    /// <summary>Parses a Mongo URI. Raises when the scheme is invalid.</summary>
    class function Parse(const AConnectionString: string): TMongoConnectionString; static;
    /// <summary>True when Raw is a mongodb or mongodb+srv URI.</summary>
    class function IsMongoUri(const AConnectionString: string): Boolean; static;
  end;

  /// <summary>Low-level JSON document collection (wire/backend agnostic).</summary>
  IMongoCollection = interface
    ['{B81C0011-2222-4333-8444-555566667777}']
    /// <summary>Collection name.</summary>
    function GetName: string;
    /// <summary>Inserts one JSON document; returns the <c>_id</c>.</summary>
    function InsertOne(const ADocumentJson: string): string;
    /// <summary>Finds documents matching a JSON filter (top-level equality).</summary>
    function Find(const AFilterJson: string = '{}'): IList<string>;
    /// <summary>Returns the first matching document JSON, or empty.</summary>
    function FindOne(const AFilterJson: string): string;
    /// <summary>Replaces matching fields from AUpdateJson on the first match. Returns 0 or 1.</summary>
    function UpdateOne(const AFilterJson, AUpdateJson: string): Integer;
    /// <summary>Deletes the first matching document. Returns 0 or 1.</summary>
    function DeleteOne(const AFilterJson: string): Integer;
    /// <summary>Deletes all matching documents.</summary>
    function DeleteMany(const AFilterJson: string): Integer;
    /// <summary>Counts documents matching the filter.</summary>
    function CountDocuments(const AFilterJson: string = '{}'): Integer;
    /// <summary>Inserts many JSON documents; returns their <c>_id</c> values.</summary>
    function InsertMany(const ADocumentsJson: IList<string>): IList<string>;
    /// <summary>Runs an aggregation pipeline (JSON array of stages).</summary>
    function Aggregate(const APipelineJson: string): IList<string>;
    /// <summary>Creates an index; returns the index name.</summary>
    function CreateIndex(const AKeysJson: string; const AName: string = '';
      AUnique: Boolean = False): string;
    /// <summary>Lists index definitions as JSON objects.</summary>
    function ListIndexes: IList<string>;
    /// <summary>Drops an index by name.</summary>
    function DropIndex(const AName: string): Boolean;
    property Name: string read GetName;
  end;

  /// <summary>Database handle that opens named collections.</summary>
  IMongoDatabase = interface
    ['{B81C0012-2222-4333-8444-555566667778}']
    /// <summary>Database name.</summary>
    function GetName: string;
    /// <summary>Returns (or creates) a collection by name.</summary>
    function GetCollection(const AName: string): IMongoCollection;
    property Name: string read GetName;
  end;

  /// <summary>Root client (one process-wide or scoped registration).</summary>
  IMongoClient = interface
    ['{B81C0013-2222-4333-8444-555566667779}']
    /// <summary>Connection string used to create the client.</summary>
    function GetConnectionString: string;
    /// <summary>Opens a database by name.</summary>
    function GetDatabase(const AName: string): IMongoDatabase;
    property ConnectionString: string read GetConnectionString;
  end;

  /// <summary>Backend that stores JSON documents for a database/collection pair.</summary>
  IMongoDocumentStore = interface
    ['{B81C0014-2222-4333-8444-55556666777A}']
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
  end;

  /// <summary>Maps POCOs to/from Mongo JSON documents using BSON attributes.</summary>
  TMongoMapper = class
  public
    /// <summary>Creates a 24-hex ObjectId-shaped identifier.</summary>
    class function NewObjectId: string; static;
    /// <summary>Serializes a POCO; remaps <see cref="BsonIdAttribute"/> to <c>_id</c>.</summary>
    class function ToDocument<T: class>(const AValue: T): string; static;
    /// <summary>Deserializes a document into a new POCO instance.</summary>
    class function FromDocument<T: class>(const ADocumentJson: string): T; static;
  end;

  /// <summary>Typed helper over <see cref="IMongoCollection"/>.</summary>
  TMongoCollectionOf<T: class> = class
  private
    FInner: IMongoCollection;
  public
    /// <summary>Wraps an untyped collection with POCO mapping.</summary>
    constructor Create(const AInner: IMongoCollection);
    /// <summary>Inserts a POCO; returns the assigned <c>_id</c>.</summary>
    function InsertOne(const ADocument: T): string;
    /// <summary>Finds and maps matching documents.</summary>
    function Find(const AFilterJson: string = '{}'): IList<T>;
    /// <summary>Returns the first match or nil.</summary>
    function FindOne(const AFilterJson: string): T;
    /// <summary>Replaces/patches the first match from a POCO.</summary>
    function UpdateOne(const AFilterJson: string; const ADocument: T): Integer;
    /// <summary>Deletes the first match.</summary>
    function DeleteOne(const AFilterJson: string): Integer;
    /// <summary>Deletes all matches.</summary>
    function DeleteMany(const AFilterJson: string): Integer;
    /// <summary>Counts matching documents.</summary>
    function CountDocuments(const AFilterJson: string = '{}'): Integer;
    /// <summary>Underlying untyped collection.</summary>
    property Inner: IMongoCollection read FInner;
  end;

  /// <summary>Client backed by an <see cref="IMongoDocumentStore"/>.</summary>
  TMongoClient = class(TInterfacedObject, IMongoClient)
  private
    FConnectionString: string;
    FStore: IMongoDocumentStore;
  public
    /// <summary>Creates a client over the given store.</summary>
    constructor Create(const AConnectionString: string; const AStore: IMongoDocumentStore);
    /// <summary>Connection string used to create the client.</summary>
    function GetConnectionString: string;
    /// <summary>Opens a database by name.</summary>
    function GetDatabase(const AName: string): IMongoDatabase;
  end;

implementation

type
  TMongoCollection = class(TInterfacedObject, IMongoCollection)
  private
    FName: string;
    FDatabase: string;
    FStore: IMongoDocumentStore;
  public
    constructor Create(const ADatabase, AName: string; const AStore: IMongoDocumentStore);
    function GetName: string;
    function InsertOne(const ADocumentJson: string): string;
    function Find(const AFilterJson: string = '{}'): IList<string>;
    function FindOne(const AFilterJson: string): string;
    function UpdateOne(const AFilterJson, AUpdateJson: string): Integer;
    function DeleteOne(const AFilterJson: string): Integer;
    function DeleteMany(const AFilterJson: string): Integer;
    function CountDocuments(const AFilterJson: string = '{}'): Integer;
    function InsertMany(const ADocumentsJson: IList<string>): IList<string>;
    function Aggregate(const APipelineJson: string): IList<string>;
    function CreateIndex(const AKeysJson: string; const AName: string = '';
      AUnique: Boolean = False): string;
    function ListIndexes: IList<string>;
    function DropIndex(const AName: string): Boolean;
  end;

  TMongoDatabase = class(TInterfacedObject, IMongoDatabase)
  private
    FName: string;
    FStore: IMongoDocumentStore;
  public
    constructor Create(const AName: string; const AStore: IMongoDocumentStore);
    function GetName: string;
    function GetCollection(const AName: string): IMongoCollection;
  end;

{ TMongoConnectionString }

class function TMongoConnectionString.IsMongoUri(const AConnectionString: string): Boolean;
var
  Lower: string;
begin
  Lower := AConnectionString.Trim.ToLower;
  Result := Lower.StartsWith('mongodb://') or Lower.StartsWith('mongodb+srv://');
end;

class function TMongoConnectionString.Parse(const AConnectionString: string): TMongoConnectionString;
var
  Work: string;
  SchemeSep: Integer;
  AtPos: Integer;
  SlashPos: Integer;
  ColonPos: Integer;
  Authority: string;
  UserInfo: string;
  HostPort: string;
begin
  Result := Default(TMongoConnectionString);
  Result.Raw := AConnectionString.Trim;
  if not IsMongoUri(Result.Raw) then
    raise EDextMongoException.Create('Connection string must start with mongodb:// or mongodb+srv://');

  Result.IsSrv := Result.Raw.ToLower.StartsWith('mongodb+srv://');
  SchemeSep := Pos('://', Result.Raw);
  Work := Copy(Result.Raw, SchemeSep + 3, MaxInt);

  // strip query
  SlashPos := Pos('?', Work);
  if SlashPos > 0 then
    Work := Copy(Work, 1, SlashPos - 1);

  AtPos := Pos('@', Work);
  if AtPos > 0 then
  begin
    UserInfo := Copy(Work, 1, AtPos - 1);
    Authority := Copy(Work, AtPos + 1, MaxInt);
    ColonPos := Pos(':', UserInfo);
    if ColonPos > 0 then
      Result.Username := Copy(UserInfo, 1, ColonPos - 1)
    else
      Result.Username := UserInfo;
  end
  else
    Authority := Work;

  SlashPos := Pos('/', Authority);
  if SlashPos > 0 then
  begin
    Result.Database := Copy(Authority, SlashPos + 1, MaxInt);
    HostPort := Copy(Authority, 1, SlashPos - 1);
  end
  else
    HostPort := Authority;

  // first host only
  if Pos(',', HostPort) > 0 then
    HostPort := Copy(HostPort, 1, Pos(',', HostPort) - 1);

  ColonPos := Pos(':', HostPort);
  if ColonPos > 0 then
  begin
    Result.Host := Copy(HostPort, 1, ColonPos - 1);
    Result.Port := StrToIntDef(Copy(HostPort, ColonPos + 1, MaxInt), 0);
  end
  else
  begin
    Result.Host := HostPort;
    if Result.IsSrv then
      Result.Port := 0
    else
      Result.Port := 27017;
  end;

  if Result.Host = '' then
    raise EDextMongoException.Create('Connection string is missing a host');
end;

{ TMongoMapper }

class function TMongoMapper.NewObjectId: string;
var
  Raw: string;
begin
  Raw := StringReplace(TUUID.NewV7.ToString, '-', '', [rfReplaceAll]);
  Result := LowerCase(Copy(Raw, 1, 24));
end;

class function TMongoMapper.ToDocument<T>(const AValue: T): string;
var
  Root: TJSONObject;
  Remap: TJSONObject;
  Ctx: TRttiContext;
  RttiType: TRttiType;
  Prop: TRttiProperty;
  Attr: TCustomAttribute;
  ElementName: string;
  IsId: Boolean;
  Skip: Boolean;
  Source: TJSONValue;
  Value: TJSONValue;
begin
  if AValue = nil then
    raise EArgumentNilException.Create('AValue');

  Root := TJSONObject.ParseJSONValue(TDextJson.Serialize<T>(AValue)) as TJSONObject;
  if Root = nil then
    raise EDextMongoException.Create('Failed to serialize document');
  Remap := TJSONObject.Create;
  try
    Ctx := TRttiContext.Create;
    try
      RttiType := Ctx.GetType(TypeInfo(T));
      for Prop in RttiType.GetProperties do
      begin
        if not Prop.IsReadable then
          Continue;
        ElementName := Prop.Name;
        IsId := False;
        Skip := False;
        for Attr in Prop.GetAttributes do
        begin
          if Attr is BsonIgnoreAttribute then
          begin
            Skip := True;
            Break;
          end;
          if Attr is BsonIdAttribute then
          begin
            IsId := True;
            ElementName := '_id';
          end
          else if Attr is BsonElementAttribute then
            ElementName := BsonElementAttribute(Attr).Name;
        end;
        if Skip then
          Continue;

        Source := Root.Values[Prop.Name];
        if Source = nil then
          Continue;
        if IsId and (Source.Null or (Source.Value = '')) then
          Value := TJSONString.Create(TMongoMapper.NewObjectId)
        else
          Value := Source.Clone as TJSONValue;
        Remap.AddPair(ElementName, Value);
      end;
    finally
      Ctx.Free;
    end;
    Result := Remap.ToJSON;
  finally
    Remap.Free;
    Root.Free;
  end;
end;

class function TMongoMapper.FromDocument<T>(const ADocumentJson: string): T;
var
  Root: TJSONObject;
  Ctx: TRttiContext;
  RttiType: TRttiType;
  Prop: TRttiProperty;
  Attr: TCustomAttribute;
  ElementName: string;
  Skip: Boolean;
  Value: TJSONValue;
  Remap: TJSONObject;
begin
  Root := TJSONObject.ParseJSONValue(ADocumentJson) as TJSONObject;
  if Root = nil then
    raise EDextMongoException.Create('Invalid document JSON');
  try
    Remap := TJSONObject.Create;
    try
      Ctx := TRttiContext.Create;
      try
        RttiType := Ctx.GetType(TypeInfo(T));
        for Prop in RttiType.GetProperties do
        begin
          if not Prop.IsWritable then
            Continue;
          ElementName := Prop.Name;
          Skip := False;
          for Attr in Prop.GetAttributes do
          begin
            if Attr is BsonIgnoreAttribute then
            begin
              Skip := True;
              Break;
            end;
            if Attr is BsonIdAttribute then
              ElementName := '_id'
            else if Attr is BsonElementAttribute then
              ElementName := BsonElementAttribute(Attr).Name;
          end;
          if Skip then
            Continue;
          Value := Root.Values[ElementName];
          if Value = nil then
            Value := Root.Values[Prop.Name];
          if Value = nil then
            Continue;
          Remap.AddPair(Prop.Name, Value.Clone as TJSONValue);
        end;
      finally
        Ctx.Free;
      end;
      Result := TDextJson.Deserialize<T>(Remap.ToJSON);
    finally
      Remap.Free;
    end;
  finally
    Root.Free;
  end;
end;

{ TMongoCollectionOf<T> }

constructor TMongoCollectionOf<T>.Create(const AInner: IMongoCollection);
begin
  inherited Create;
  if AInner = nil then
    raise EArgumentNilException.Create('AInner');
  FInner := AInner;
end;

function TMongoCollectionOf<T>.InsertOne(const ADocument: T): string;
begin
  Result := FInner.InsertOne(TMongoMapper.ToDocument<T>(ADocument));
end;

function TMongoCollectionOf<T>.Find(const AFilterJson: string): IList<T>;
var
  Docs: IList<string>;
  Doc: string;
  Item: T;
begin
  Result := TCollections.CreateList<T>;
  Docs := FInner.Find(AFilterJson);
  for Doc in Docs do
  begin
    Item := TMongoMapper.FromDocument<T>(Doc);
    Result.Add(Item);
  end;
end;

function TMongoCollectionOf<T>.FindOne(const AFilterJson: string): T;
var
  Doc: string;
begin
  Doc := FInner.FindOne(AFilterJson);
  if Doc = '' then
    Exit(nil);
  Result := TMongoMapper.FromDocument<T>(Doc);
end;

function TMongoCollectionOf<T>.UpdateOne(const AFilterJson: string; const ADocument: T): Integer;
begin
  Result := FInner.UpdateOne(AFilterJson, TMongoMapper.ToDocument<T>(ADocument));
end;

function TMongoCollectionOf<T>.DeleteOne(const AFilterJson: string): Integer;
begin
  Result := FInner.DeleteOne(AFilterJson);
end;

function TMongoCollectionOf<T>.DeleteMany(const AFilterJson: string): Integer;
begin
  Result := FInner.DeleteMany(AFilterJson);
end;

function TMongoCollectionOf<T>.CountDocuments(const AFilterJson: string): Integer;
begin
  Result := FInner.CountDocuments(AFilterJson);
end;

{ TMongoCollection }

constructor TMongoCollection.Create(const ADatabase, AName: string;
  const AStore: IMongoDocumentStore);
begin
  inherited Create;
  FDatabase := ADatabase;
  FName := AName;
  FStore := AStore;
end;

function TMongoCollection.GetName: string;
begin
  Result := FName;
end;

function TMongoCollection.InsertOne(const ADocumentJson: string): string;
var
  Span: TSpan;
begin
  Span := TTracer.BeginSpan('Mongo.InsertOne', 'MONGODB');
  try
    Span.SetAttribute('db.system', 'mongodb');
    Span.SetAttribute('db.name', FDatabase);
    Span.SetAttribute('db.collection', FName);
    Result := FStore.InsertOne(FDatabase, FName, ADocumentJson);
  finally
    Span.Finish;
  end;
end;

function TMongoCollection.Find(const AFilterJson: string): IList<string>;
var
  Span: TSpan;
begin
  Span := TTracer.BeginSpan('Mongo.Find', 'MONGODB');
  try
    Span.SetAttribute('db.system', 'mongodb');
    Span.SetAttribute('db.name', FDatabase);
    Span.SetAttribute('db.collection', FName);
    Result := FStore.Find(FDatabase, FName, AFilterJson);
  finally
    Span.Finish;
  end;
end;

function TMongoCollection.FindOne(const AFilterJson: string): string;
var
  Docs: IList<string>;
begin
  Docs := Find(AFilterJson);
  if Docs.Count = 0 then
    Result := ''
  else
    Result := Docs[0];
end;

function TMongoCollection.UpdateOne(const AFilterJson, AUpdateJson: string): Integer;
begin
  Result := FStore.UpdateOne(FDatabase, FName, AFilterJson, AUpdateJson);
end;

function TMongoCollection.DeleteOne(const AFilterJson: string): Integer;
begin
  Result := FStore.DeleteOne(FDatabase, FName, AFilterJson);
end;

function TMongoCollection.DeleteMany(const AFilterJson: string): Integer;
begin
  Result := FStore.DeleteMany(FDatabase, FName, AFilterJson);
end;

function TMongoCollection.CountDocuments(const AFilterJson: string): Integer;
begin
  Result := FStore.CountDocuments(FDatabase, FName, AFilterJson);
end;

function TMongoCollection.InsertMany(const ADocumentsJson: IList<string>): IList<string>;
var
  Span: TSpan;
begin
  Span := TTracer.BeginSpan('Mongo.InsertMany', 'MONGODB');
  try
    Span.SetAttribute('db.system', 'mongodb');
    Span.SetAttribute('db.name', FDatabase);
    Span.SetAttribute('db.collection', FName);
    Result := FStore.InsertMany(FDatabase, FName, ADocumentsJson);
  finally
    Span.Finish;
  end;
end;

function TMongoCollection.Aggregate(const APipelineJson: string): IList<string>;
var
  Span: TSpan;
begin
  Span := TTracer.BeginSpan('Mongo.Aggregate', 'MONGODB');
  try
    Span.SetAttribute('db.system', 'mongodb');
    Span.SetAttribute('db.name', FDatabase);
    Span.SetAttribute('db.collection', FName);
    Result := FStore.Aggregate(FDatabase, FName, APipelineJson);
  finally
    Span.Finish;
  end;
end;

function TMongoCollection.CreateIndex(const AKeysJson: string; const AName: string;
  AUnique: Boolean): string;
begin
  Result := FStore.CreateIndex(FDatabase, FName, AKeysJson, AName, AUnique);
end;

function TMongoCollection.ListIndexes: IList<string>;
begin
  Result := FStore.ListIndexes(FDatabase, FName);
end;

function TMongoCollection.DropIndex(const AName: string): Boolean;
begin
  Result := FStore.DropIndex(FDatabase, FName, AName);
end;

{ TMongoDatabase }

constructor TMongoDatabase.Create(const AName: string; const AStore: IMongoDocumentStore);
begin
  inherited Create;
  FName := AName;
  FStore := AStore;
end;

function TMongoDatabase.GetName: string;
begin
  Result := FName;
end;

function TMongoDatabase.GetCollection(const AName: string): IMongoCollection;
begin
  if AName = '' then
    raise EArgumentException.Create('Collection name is required');
  Result := TMongoCollection.Create(FName, AName, FStore);
end;

{ TMongoClient }

constructor TMongoClient.Create(const AConnectionString: string;
  const AStore: IMongoDocumentStore);
begin
  inherited Create;
  if AStore = nil then
    raise EArgumentNilException.Create('AStore');
  // Validate URI early (Atlas mongodb+srv supported as config)
  if AConnectionString <> '' then
    TMongoConnectionString.Parse(AConnectionString);
  FConnectionString := AConnectionString;
  FStore := AStore;
end;

function TMongoClient.GetConnectionString: string;
begin
  Result := FConnectionString;
end;

function TMongoClient.GetDatabase(const AName: string): IMongoDatabase;
begin
  if AName = '' then
    raise EArgumentException.Create('Database name is required');
  Result := TMongoDatabase.Create(AName, FStore);
end;

end.
