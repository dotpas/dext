{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
unit DextMongoTests;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.Rtti,
  Dext.Assertions,
  Dext.Testing,
  Dext.Testing.Attributes,
  Dext.Core.SmartTypes,
  Dext.DI.Interfaces,
  Dext.DI.Core,
  Dext.Mongo,
  Dext.Mongo.Client,
  Dext.Mongo.Builders,
  Dext.Mongo.Filter,
  Dext.Mongo.Bson,
  Dext.Mongo.Wire,
  Dext.Mongo.ChangeStreams,
  Dext.Mongo.VectorSearch,
  Dext.Mongo.Extensions,
  Dext.Collections;

type
  {$M+}
  TProduct = class
  private
    FId: string;
    FName: string;
    FSku: string;
  public
    [BsonId]
    property Id: string read FId write FId;
    property Name: string read FName write FName;
    [BsonElement('sku')]
    property Sku: string read FSku write FSku;
  end;

  TSmartProduct = class
  private
    FId: StringType;
    FName: StringType;
    FSku: StringType;
    FQty: IntType;
  public
    [BsonId]
    property Id: StringType read FId write FId;
    property Name: StringType read FName write FName;
    [BsonElement('sku')]
    property Sku: StringType read FSku write FSku;
    property Qty: IntType read FQty write FQty;
  end;
  {$M-}

  [TestFixture('Dext Mongo')]
  TDextMongoTests = class
  public
    [Test]
    procedure ConnectionString_ParsesAtlasSrv;
    [Test]
    procedure Memory_InsertFindUpdateDelete;
    [Test]
    procedure TypedCollection_MapsBsonIdAndElement;
    [Test]
    procedure Memory_InsertMany_ReturnsIds;
    [Test]
    procedure Memory_Aggregate_MatchGroupSortLimit;
    [Test]
    procedure Memory_UniqueIndex_RejectsDuplicate;
    [Test]
    procedure Bson_RoundTrip_ObjectAndArray;
    [Test]
    procedure OpMsg_BuildExtract_PreservesDocument;
    [Test]
    procedure WireMock_InsertFindUpdateDelete;
    [Test]
    procedure WireMock_Aggregate_AndIndexes;
    [Test]
    [Ignore('Requires live MongoDB Atlas cluster (DFE-26)')]
    procedure LiveAtlas_HelloRoundTrip_Pending;
    [Test]
    procedure ChangeStream_Watch_ReceivesInsertUpdateDelete;
    [Test]
    procedure ChangeStream_Pipeline_FiltersInsertOnly;
    [Test]
    [Ignore('Requires live MongoDB Atlas change stream (DFE-26)')]
    procedure LiveAtlas_ChangeStream_Pending;
    [Test]
    procedure VectorSearch_BuildPipeline_HasAtlasShape;
    [Test]
    procedure VectorSearch_MemoryAggregate_RanksByCosine;
    [Test]
    [Ignore('Requires live Atlas Vector Search index (DFE-26)')]
    procedure LiveAtlas_VectorSearch_Pending;
    [Test]
    procedure Builders_FilterWhere_RendersBsonElement;
    [Test]
    procedure Builders_FluentFindSortLimit_Memory;
    [Test]
    procedure Builders_UpdateDelete_WithSetPatch;
    [Test]
    procedure FilterMatcher_SupportsOperators;
    [Test]
    procedure WireMock_BuildersFilter_Eq;
    [Test]
    [Ignore('Requires live MongoDB Atlas cluster for Builders DSL (DFE-26)')]
    procedure LiveAtlas_BuildersFluent_Pending;
    [Test]
    procedure Extensions_AddMongo_RegistersClient;
    [Test]
    procedure Extensions_AddMongoWireMock_RegistersClient;
  end;

implementation

{ TDextMongoTests }

procedure TDextMongoTests.ConnectionString_ParsesAtlasSrv;
var
  Parsed: TMongoConnectionString;
begin
  Parsed := TMongoConnectionString.Parse(
    'mongodb+srv://user:pass@cluster0.example.mongodb.net/shop?retryWrites=true');
  Dext.Assertions.Should(Parsed.IsSrv).BeTrue;
  Dext.Assertions.Should(Parsed.Host).Be('cluster0.example.mongodb.net');
  Dext.Assertions.Should(Parsed.Database).Be('shop');
  Dext.Assertions.Should(Parsed.Username).Be('user');
end;

procedure TDextMongoTests.Memory_InsertFindUpdateDelete;
var
  Client: IMongoClient;
  Db: IMongoDatabase;
  Col: IMongoCollection;
  Id: string;
  Docs: IList<string>;
begin
  Client := TMongoClient.Create('mongodb://localhost:27017', TMemoryMongoStore.Create);
  Db := Client.GetDatabase('demo');
  Col := Db.GetCollection('items');

  Id := Col.InsertOne('{"name":"alpha","qty":1}');
  Dext.Assertions.Should(Id <> '').BeTrue;
  Dext.Assertions.Should(Col.CountDocuments).Be(1);

  Docs := Col.Find('{"name":"alpha"}');
  Dext.Assertions.Should(Docs.Count).Be(1);
  Dext.Assertions.Should(Docs[0]).Contain('_id');

  Dext.Assertions.Should(Col.UpdateOne('{"name":"alpha"}', '{"qty":2}')).Be(1);
  Docs := Col.Find('{"qty":"2"}');
  // qty may be number in JSON — filter compares Value strings
  Dext.Assertions.Should(Col.FindOne('{"name":"alpha"}')).Contain('"qty":2');

  Dext.Assertions.Should(Col.DeleteOne('{"name":"alpha"}')).Be(1);
  Dext.Assertions.Should(Col.CountDocuments).Be(0);
end;

procedure TDextMongoTests.TypedCollection_MapsBsonIdAndElement;
var
  Client: IMongoClient;
  Typed: TMongoCollectionOf<TProduct>;
  Product: TProduct;
  Found: TProduct;
  List: IList<TProduct>;
begin
  Client := TMongoClient.Create('mongodb+srv://u:p@h.example.net/db', TMemoryMongoStore.Create);
  Typed := TMongoCollectionOf<TProduct>.Create(Client.GetDatabase('db').GetCollection('products'));
  try
    Product := TProduct.Create;
    try
      Product.Name := 'Widget';
      Product.Sku := 'W-1';
      Product.Id := Typed.InsertOne(Product);
      Dext.Assertions.Should(Product.Id <> '').BeTrue;

      Found := Typed.FindOne('{"sku":"W-1"}');
      try
        Dext.Assertions.Should(Found <> nil).BeTrue;
        Dext.Assertions.Should(Found.Name).Be('Widget');
        Dext.Assertions.Should(Found.Sku).Be('W-1');
        Dext.Assertions.Should(Found.Id).Be(Product.Id);
      finally
        Found.Free;
      end;

      List := Typed.Find('{"Name":"Widget"}');
      Dext.Assertions.Should(List.Count).Be(1);
      List[0].Free;
    finally
      Product.Free;
    end;
  finally
    Typed.Free;
  end;
end;

procedure TDextMongoTests.Memory_InsertMany_ReturnsIds;
var
  Client: IMongoClient;
  Col: IMongoCollection;
  Docs: IList<string>;
  Ids: IList<string>;
begin
  Client := TMongoClient.Create('mongodb://localhost:27017', TMemoryMongoStore.Create);
  Col := Client.GetDatabase('demo').GetCollection('bulk');
  Docs := TCollections.CreateList<string>;
  Docs.Add('{"name":"a","qty":1}');
  Docs.Add('{"name":"b","qty":2}');
  Docs.Add('{"name":"c","qty":3}');
  Ids := Col.InsertMany(Docs);
  Dext.Assertions.Should(Ids.Count).Be(3);
  Dext.Assertions.Should(Ids[0] <> '').BeTrue;
  Dext.Assertions.Should(Col.CountDocuments).Be(3);
end;

procedure TDextMongoTests.Memory_Aggregate_MatchGroupSortLimit;
var
  Client: IMongoClient;
  Col: IMongoCollection;
  Docs: IList<string>;
  Pipeline: string;
begin
  Client := TMongoClient.Create('mongodb://localhost:27017', TMemoryMongoStore.Create);
  Col := Client.GetDatabase('demo').GetCollection('sales');
  Col.InsertOne('{"cat":"fruit","qty":5}');
  Col.InsertOne('{"cat":"fruit","qty":3}');
  Col.InsertOne('{"cat":"veg","qty":2}');
  Col.InsertOne('{"cat":"veg","qty":8}');
  Col.InsertOne('{"cat":"dairy","qty":1}');

  Pipeline :=
    '[{"$match":{"cat":"fruit"}},' +
    '{"$group":{"_id":"$cat","total":{"$sum":"$qty"}}},' +
    '{"$sort":{"total":-1}},' +
    '{"$limit":1}]';
  Docs := Col.Aggregate(Pipeline);
  Dext.Assertions.Should(Docs.Count).Be(1);
  Dext.Assertions.Should(Docs[0]).Contain('"total":8');
  Dext.Assertions.Should(Docs[0]).Contain('"_id":"fruit"');

  Docs := Col.Aggregate('[{"$count":"n"}]');
  Dext.Assertions.Should(Docs.Count).Be(1);
  Dext.Assertions.Should(Docs[0]).Contain('"n":5');
end;

procedure TDextMongoTests.Memory_UniqueIndex_RejectsDuplicate;
var
  Client: IMongoClient;
  Col: IMongoCollection;
  Raised: Boolean;
begin
  Client := TMongoClient.Create('mongodb://localhost:27017', TMemoryMongoStore.Create);
  Col := Client.GetDatabase('demo').GetCollection('sku');
  Dext.Assertions.Should(Col.CreateIndex('{"sku":1}', 'sku_1', True)).Be('sku_1');
  Dext.Assertions.Should(Col.ListIndexes.Count).Be(1);
  Col.InsertOne('{"sku":"A-1","name":"one"}');
  Raised := False;
  try
    Col.InsertOne('{"sku":"A-1","name":"two"}');
  except
    on E: EDextMongoException do
      Raised := True;
  end;
  Dext.Assertions.Should(Raised).BeTrue;
  Dext.Assertions.Should(Col.DropIndex('sku_1')).BeTrue;
  Dext.Assertions.Should(Col.ListIndexes.Count).Be(0);
end;

procedure TDextMongoTests.Bson_RoundTrip_ObjectAndArray;
var
  Bson: TBytes;
  Json: string;
begin
  Bson := TMongoBson.FromJson('{"a":1,"b":"x","c":true,"d":null,"e":[1,2]}');
  Dext.Assertions.Should(Length(Bson) > 4).BeTrue;
  Json := TMongoBson.ToJson(Bson);
  Dext.Assertions.Should(Json).Contain('"a":1');
  Dext.Assertions.Should(Json).Contain('"b":"x"');
  Dext.Assertions.Should(Json).Contain('"c":true');
end;

procedure TDextMongoTests.OpMsg_BuildExtract_PreservesDocument;
var
  Msg: TBytes;
  Doc: string;
begin
  Msg := TMongoOpMsg.Build('{"hello":1,"$db":"admin"}');
  Dext.Assertions.Should(TMongoOpMsg.OpCodeOf(Msg)).Be(MONGO_OP_MSG);
  Doc := TMongoOpMsg.ExtractDocumentJson(Msg);
  Dext.Assertions.Should(Doc).Contain('"hello":1');
  Dext.Assertions.Should(Doc).Contain('"$db":"admin"');
end;

procedure TDextMongoTests.WireMock_InsertFindUpdateDelete;
var
  Transport: IMongoWireTransport;
  Store: IMongoDocumentStore;
  Client: IMongoClient;
  Col: IMongoCollection;
  Id: string;
begin
  Transport := TMockMongoWireTransport.Create;
  Store := TWireMongoStore.Create(Transport);
  Client := TMongoClient.Create('mongodb://localhost:27017', Store);
  Col := Client.GetDatabase('demo').GetCollection('items');

  Id := Col.InsertOne('{"name":"wire","qty":1}');
  Dext.Assertions.Should(Id <> '').BeTrue;
  Dext.Assertions.Should(Col.CountDocuments).Be(1);
  Dext.Assertions.Should(Col.FindOne('{"name":"wire"}')).Contain('"qty":1');
  Dext.Assertions.Should(Col.UpdateOne('{"name":"wire"}', '{"qty":9}')).Be(1);
  Dext.Assertions.Should(Col.FindOne('{"name":"wire"}')).Contain('"qty":9');
  Dext.Assertions.Should(Col.DeleteOne('{"name":"wire"}')).Be(1);
  Dext.Assertions.Should(Col.CountDocuments).Be(0);
end;

procedure TDextMongoTests.WireMock_Aggregate_AndIndexes;
var
  Transport: IMongoWireTransport;
  Client: IMongoClient;
  Col: IMongoCollection;
  Docs: IList<string>;
begin
  Transport := TMockMongoWireTransport.Create;
  Client := TMongoClient.Create('mongodb+srv://u:p@h.example.net/db',
    TWireMongoStore.Create(Transport));
  Col := Client.GetDatabase('demo').GetCollection('sales');
  Col.InsertOne('{"cat":"fruit","qty":5}');
  Col.InsertOne('{"cat":"fruit","qty":3}');
  Docs := Col.Aggregate(
    '[{"$match":{"cat":"fruit"}},{"$group":{"_id":"$cat","total":{"$sum":"$qty"}}}]');
  Dext.Assertions.Should(Docs.Count).Be(1);
  Dext.Assertions.Should(Docs[0]).Contain('"total":8');

  Dext.Assertions.Should(Col.CreateIndex('{"sku":1}', 'sku_1', True)).Be('sku_1');
  Dext.Assertions.Should(Col.ListIndexes.Count).Be(1);
  Dext.Assertions.Should(Col.DropIndex('sku_1')).BeTrue;
  Dext.Assertions.Should(Col.ListIndexes.Count).Be(0);
end;

procedure TDextMongoTests.LiveAtlas_HelloRoundTrip_Pending;
var
  Store: IMongoDocumentStore;
  Client: IMongoClient;
begin
  // Cesar-gated: needs DEXT_MONGO_ATLAS_URI + TLS SCRAM against live Atlas.
  Store := TWireMongoStore.CreateTcpFromUri(
    GetEnvironmentVariable('DEXT_MONGO_ATLAS_URI'));
  Client := TMongoClient.Create(GetEnvironmentVariable('DEXT_MONGO_ATLAS_URI'), Store);
  Dext.Assertions.Should(
    Client.GetDatabase('admin').GetCollection('x').CountDocuments >= 0).BeTrue;
end;

procedure TDextMongoTests.ChangeStream_Watch_ReceivesInsertUpdateDelete;
var
  Store: IMongoDocumentStore;
  Stream: IMongoChangeStream;
  Ev: TMongoChangeEvent;
  Client: IMongoClient;
  Col: IMongoCollection;
begin
  Store := TMemoryMongoStore.Create;
  Stream := TMongoChangeStreams.WatchOrRaise(Store, 'demo', 'items');
  Client := TMongoClient.Create('mongodb://localhost:27017', Store);
  Col := Client.GetDatabase('demo').GetCollection('items');

  Col.InsertOne('{"name":"a","qty":1}');
  Dext.Assertions.Should(Stream.TryNext(Ev)).BeTrue;
  Dext.Assertions.Should(Ord(Ev.Operation)).Be(Ord(mcoInsert));
  Dext.Assertions.Should(Ev.RawJson).Contain('"operationType":"insert"');

  Col.UpdateOne('{"name":"a"}', '{"qty":2}');
  Dext.Assertions.Should(Stream.TryNext(Ev)).BeTrue;
  Dext.Assertions.Should(Ord(Ev.Operation)).Be(Ord(mcoUpdate));

  Col.DeleteOne('{"name":"a"}');
  Dext.Assertions.Should(Stream.TryNext(Ev)).BeTrue;
  Dext.Assertions.Should(Ord(Ev.Operation)).Be(Ord(mcoDelete));
  Stream.Close;
  Dext.Assertions.Should(Stream.IsOpen).BeFalse;
end;

procedure TDextMongoTests.ChangeStream_Pipeline_FiltersInsertOnly;
var
  Store: IMongoDocumentStore;
  Stream: IMongoChangeStream;
  Ev: TMongoChangeEvent;
  Client: IMongoClient;
  Col: IMongoCollection;
begin
  Store := TMemoryMongoStore.Create;
  Stream := TMongoChangeStreams.WatchOrRaise(Store, 'demo', 'items',
    '[{"$match":{"operationType":"insert"}}]');
  Client := TMongoClient.Create('mongodb://localhost:27017', Store);
  Col := Client.GetDatabase('demo').GetCollection('items');
  Col.InsertOne('{"name":"a"}');
  Col.UpdateOne('{"name":"a"}', '{"name":"b"}');
  Col.DeleteOne('{"name":"b"}');
  Dext.Assertions.Should(Stream.TryNext(Ev)).BeTrue;
  Dext.Assertions.Should(Ord(Ev.Operation)).Be(Ord(mcoInsert));
  Dext.Assertions.Should(Stream.TryNext(Ev)).BeFalse;
end;

procedure TDextMongoTests.LiveAtlas_ChangeStream_Pending;
begin
  raise EDextMongoException.Create('Live Atlas change stream pending DFE-26');
end;

procedure TDextMongoTests.VectorSearch_BuildPipeline_HasAtlasShape;
var
  Opts: TMongoVectorSearchOptions;
  Pipeline: string;
  Q: TArray<Double>;
begin
  SetLength(Q, 3);
  Q[0] := 0.1; Q[1] := 0.2; Q[2] := 0.3;
  Opts := TMongoVectorSearchOptions.Create('default', 'embedding', 5, 50);
  Pipeline := TMongoVectorSearch.BuildPipeline(Q, Opts);
  Dext.Assertions.Should(Pipeline).Contain('"$vectorSearch"');
  Dext.Assertions.Should(Pipeline).Contain('"index":"default"');
  Dext.Assertions.Should(Pipeline).Contain('"path":"embedding"');
  Dext.Assertions.Should(Pipeline).Contain('"queryVector"');
end;

procedure TDextMongoTests.VectorSearch_MemoryAggregate_RanksByCosine;
var
  Client: IMongoClient;
  Col: IMongoCollection;
  Docs: IList<string>;
  Pipeline: string;
  Q: TArray<Double>;
  Opts: TMongoVectorSearchOptions;
begin
  Client := TMongoClient.Create('mongodb://localhost:27017', TMemoryMongoStore.Create);
  Col := Client.GetDatabase('demo').GetCollection('kb');
  Col.InsertOne('{"_id":"far","text":"x","embedding":[1,0,0]}');
  Col.InsertOne('{"_id":"near","text":"y","embedding":[0.9,0.1,0]}');
  Col.InsertOne('{"_id":"mid","text":"z","embedding":[0.5,0.5,0]}');
  SetLength(Q, 3);
  Q[0] := 1; Q[1] := 0; Q[2] := 0;
  Opts := TMongoVectorSearchOptions.Create('default', 'embedding', 2);
  Pipeline := TMongoVectorSearch.BuildPipeline(Q, Opts);
  Docs := Col.Aggregate(Pipeline);
  Dext.Assertions.Should(Docs.Count).Be(2);
  // query [1,0,0] matches "far" exactly
  Dext.Assertions.Should(Docs[0]).Contain('"far"');
end;

procedure TDextMongoTests.LiveAtlas_VectorSearch_Pending;
begin
  raise EDextMongoException.Create('Live Atlas Vector Search pending DFE-26');
end;

procedure TDextMongoTests.Builders_FilterWhere_RendersBsonElement;
var
  Filter: TMongoFilterDefinition;
  Json: string;
  d: TSmartProduct;
begin
  d := TMongoPrototype.Entity<TSmartProduct>;
  Filter := TMongoFilter.Where(d.Sku = 'W-1');
  Json := Filter.Render;
  Dext.Assertions.Should(Json).Contain('"sku"');
  Dext.Assertions.Should(Json).Contain('W-1');

  Filter := TMongoFilter.Where((d.Sku = 'W-1') and (d.Qty > 1));
  Json := Filter.Render;
  Dext.Assertions.Should(Json).Contain('$and');
  Dext.Assertions.Should(Json).Contain('"sku"');
  Dext.Assertions.Should(Json).Contain('$gt');
end;

procedure TDextMongoTests.Builders_FluentFindSortLimit_Memory;
var
  Client: IMongoClient;
  Typed: TMongoCollectionFluent<TSmartProduct>;
  A, B, C: TSmartProduct;
  List: IList<TSmartProduct>;
  d: TSmartProduct;
  Item: TSmartProduct;
begin
  Client := TMongoClient.Create('mongodb://localhost:27017', TMemoryMongoStore.Create);
  Typed := TMongoCollectionFluent<TSmartProduct>.Create(
    Client.GetDatabase('demo').GetCollection('smart'));
  d := TMongoPrototype.Entity<TSmartProduct>;
  try
    A := TSmartProduct.Create;
    B := TSmartProduct.Create;
    C := TSmartProduct.Create;
    try
      A.Name := 'alpha';
      A.Sku := 'S-1';
      A.Qty := 1;
      B.Name := 'beta';
      B.Sku := 'S-2';
      B.Qty := 5;
      C.Name := 'gamma';
      C.Sku := 'S-3';
      C.Qty := 3;
      Typed.InsertOne(A);
      Typed.InsertOne(B);
      Typed.InsertOne(C);

      List := Typed.Find(d.Qty >= 3)
        .Sort(d.Name.Asc)
        .Limit(2)
        .ToList;
      try
        Dext.Assertions.Should(List.Count).Be(2);
        Dext.Assertions.Should(string(List[0].Name)).Be('beta');
        Dext.Assertions.Should(string(List[1].Name)).Be('gamma');
      finally
        for Item in List do
          Item.Free;
      end;
    finally
      A.Free;
      B.Free;
      C.Free;
    end;
  finally
    Typed.Free;
  end;
end;

procedure TDextMongoTests.Builders_UpdateDelete_WithSetPatch;
var
  Client: IMongoClient;
  Typed: TMongoCollectionFluent<TSmartProduct>;
  Product, Found: TSmartProduct;
  d: TSmartProduct;
  Update: TMongoUpdateDefinition;
begin
  Client := TMongoClient.Create('mongodb://localhost:27017', TMemoryMongoStore.Create);
  Typed := TMongoCollectionFluent<TSmartProduct>.Create(
    Client.GetDatabase('demo').GetCollection('smart'));
  d := TMongoPrototype.Entity<TSmartProduct>;
  try
    Product := TSmartProduct.Create;
    try
      Product.Name := 'Widget';
      Product.Sku := 'W-9';
      Product.Qty := 1;
      Typed.InsertOne(Product);

      Update := TMongoUpdateBuilder<TSmartProduct>.&Set(d.Qty, TValue.From(9));
      Dext.Assertions.Should(Typed.UpdateOne(d.Sku = 'W-9', Update)).Be(1);

      Found := Typed.Find(d.Sku = 'W-9').FirstOrDefault;
      try
        Dext.Assertions.Should(Found <> nil).BeTrue;
        Dext.Assertions.Should(Integer(Found.Qty)).Be(9);
      finally
        Found.Free;
      end;

      Dext.Assertions.Should(Typed.DeleteOne(d.Sku = 'W-9')).Be(1);
      Dext.Assertions.Should(Typed.CountDocuments(d.Sku = 'W-9')).Be(0);
    finally
      Product.Free;
    end;
  finally
    Typed.Free;
  end;
end;

procedure TDextMongoTests.FilterMatcher_SupportsOperators;
begin
  Dext.Assertions.Should(
    TMongoFilterMatcher.Matches('{"qty":5,"sku":"A"}', '{"qty":{"$gt":3}}')).BeTrue;
  Dext.Assertions.Should(
    TMongoFilterMatcher.Matches('{"qty":5,"sku":"A"}', '{"qty":{"$lt":3}}')).BeFalse;
  Dext.Assertions.Should(
    TMongoFilterMatcher.Matches('{"sku":"A"}',
      '{"$or":[{"sku":"B"},{"sku":"A"}]}')).BeTrue;
  Dext.Assertions.Should(
    TMongoFilterMatcher.Matches('{"sku":"A"}',
      '{"$and":[{"sku":"A"},{"sku":{"$ne":"B"}}]}')).BeTrue;
end;

procedure TDextMongoTests.WireMock_BuildersFilter_Eq;
var
  Client: IMongoClient;
  Typed: TMongoCollectionFluent<TSmartProduct>;
  Product: TSmartProduct;
  d: TSmartProduct;
  List: IList<TSmartProduct>;
  Item: TSmartProduct;
begin
  Client := TMongoClient.Create('mongodb://localhost:27017',
    TWireMongoStore.Create(TMockMongoWireTransport.Create));
  Typed := TMongoCollectionFluent<TSmartProduct>.Create(
    Client.GetDatabase('demo').GetCollection('smart'));
  d := TMongoPrototype.Entity<TSmartProduct>;
  try
    Product := TSmartProduct.Create;
    try
      Product.Name := 'wire';
      Product.Sku := 'WR-1';
      Product.Qty := 2;
      Typed.InsertOne(Product);
      List := Typed.Find(d.Sku = 'WR-1').ToList;
      try
        Dext.Assertions.Should(List.Count).Be(1);
        Dext.Assertions.Should(string(List[0].Sku)).Be('WR-1');
      finally
        for Item in List do
          Item.Free;
      end;
    finally
      Product.Free;
    end;
  finally
    Typed.Free;
  end;
end;

procedure TDextMongoTests.LiveAtlas_BuildersFluent_Pending;
begin
  raise EDextMongoException.Create('Live Atlas Builders fluent pending DFE-26');
end;

procedure TDextMongoTests.Extensions_AddMongo_RegistersClient;
var
  Services: IServiceCollection;
  Provider: IServiceProvider;
  Client: IMongoClient;
  Col: IMongoCollection;
begin
  Services := TDextDIFactory.CreateServiceCollection;
  TMongoServiceExtensions.AddMongo(Services, 'mongodb://localhost:27017/demo');
  Provider := Services.BuildServiceProvider;
  Client := TDextServices.GetRequiredService<IMongoClient>(Provider);
  Dext.Assertions.Should(Client <> nil).BeTrue;
  Col := Client.GetDatabase('demo').GetCollection('items');
  Dext.Assertions.Should(Col.InsertOne('{"name":"from-di"}') <> '').BeTrue;
  Dext.Assertions.Should(Col.CountDocuments).Be(1);
end;

procedure TDextMongoTests.Extensions_AddMongoWireMock_RegistersClient;
var
  Services: IServiceCollection;
  Provider: IServiceProvider;
  Client: IMongoClient;
begin
  Services := TDextDIFactory.CreateServiceCollection;
  TMongoServiceExtensions.AddMongoWireMock(Services, 'mongodb://localhost:27017/demo');
  Provider := Services.BuildServiceProvider;
  Client := TDextServices.GetRequiredService<IMongoClient>(Provider);
  Dext.Assertions.Should(Client <> nil).BeTrue;
  Dext.Assertions.Should(
    Client.GetDatabase('demo').GetCollection('items').InsertOne('{"n":1}') <> '').BeTrue;
end;

end.
