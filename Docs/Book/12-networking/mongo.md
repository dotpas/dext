# Dext.Mongo — Document API (S81)

Document-oriented MongoDB/Atlas access with a C# driver–style surface. Local work uses `TMemoryMongoStore`. Wire path: BSON + OP_MSG (`Dext.Mongo.Bson` / `Dext.Mongo.Wire`) with a mock transport for unit tests and `TTcpMongoWireTransport` for live Atlas (TLS/SCRAM still Cesar-gated).

## Register

```pascal
uses Dext.Mongo, Dext.Mongo.Extensions;

TMongoServiceExtensions.AddMongo(Services,
  'mongodb+srv://user:pass@cluster0.example.mongodb.net/shop');
```

## JSON collection

```pascal
var Client: IMongoClient;
var Col: IMongoCollection;

Client := TMongoClient.Create(Uri, TMemoryMongoStore.Create);
Col := Client.GetDatabase('shop').GetCollection('products');
Col.InsertOne('{"Name":"Widget","sku":"W-1"}');
Col.Find('{"sku":"W-1"}');
```

## Bulk insert, aggregation, indexes

```pascal
Docs := TCollections.CreateList<string>;
Docs.Add('{"sku":"W-1"}');
Docs.Add('{"sku":"W-2"}');
Ids := Col.InsertMany(Docs);

Results := Col.Aggregate(
  '[{"$match":{"sku":"W-1"}},{"$project":{"sku":1}}]');

Col.CreateIndex('{"sku":1}', 'ix_sku', True); // unique
```

`TMemoryMongoStore` implements `InsertMany`, `Aggregate` (pipeline JSON via `TMongoAggregateRunner`), and `CreateIndex` (including unique).

## Wire / Atlas transport

```pascal
uses Dext.Mongo.Wire;

// Unit path — OP_MSG + mock replies (no network)
Client := TMongoClient.Create(Uri, TWireMongoStore.Create(TMockMongoWireTransport.Create));

// Live TCP (Atlas mongodb+srv sets UseTls intent). Round-trip tests stay Ignore/pending.
Client := TMongoClient.Create(Uri, TWireMongoStore.CreateTcpFromUri(Uri));
// or DI:
TMongoServiceExtensions.AddMongoWireMock(Services, Uri);
TMongoServiceExtensions.AddMongoWire(Services, Uri);
```

## Change streams (memory)

```pascal
uses Dext.Mongo.ChangeStreams;

Stream := TMongoChangeStreams.WatchOrRaise(Store, 'demo', 'items');
Col.InsertOne('{"name":"a"}');
if Stream.TryNext(Ev) then
  // Ev.Operation = mcoInsert; Ev.RawJson has operationType/ns/documentKey
Stream.Close;
```

`TMemoryMongoStore` implements `IMongoChangeStreamHub` and publishes insert/update/delete. Live Atlas hello/CRUD, `$changeStream`, and Vector Search stay Cesar-gated (DFE-26).

## Atlas Vector Search (memory cosine)

```pascal
uses Dext.Mongo.VectorSearch;

Opts := TMongoVectorSearchOptions.Create('default', 'embedding', 10);
Pipeline := TMongoVectorSearch.BuildPipeline(QueryVector, Opts);
Docs := Col.Aggregate(Pipeline);
```

Memory Aggregate ranks by cosine similarity when the pipeline includes `$vectorSearch`. Live Atlas Vector Search indexes stay Cesar-gated (DFE-26).

## Typed POCOs

```pascal
type
  {$M+}
  TProduct = class
  public
    [BsonId]
    property Id: string read FId write FId;
    property Name: string read FName write FName;
    [BsonElement('sku')]
    property Sku: string read FSku write FSku;
  end;

var Typed := TMongoCollectionOf<TProduct>.Create(Col);
Typed.InsertOne(Product);
Typed.FindOne('{"sku":"W-1"}');
```

Filters use top-level equality on JSON values (case-sensitive field names).

## ORM-style DSL (Smart Properties)

Same shape as DbSet: `BooleanExpression` operators and `d.Name.Asc`. Use `TMongoPrototype.Entity<T>` so `[BsonElement]` / `[BsonId]` map into Prop column names.

> Implementation tip: `d8282991` on `feature/mongo-csharp-dsl` (merge to develop only when Cesar asks). Agents and docs must emit this shape.

```pascal
uses System.Rtti, Dext.Mongo.Builders, Dext.Core.SmartTypes;

type
  {$M+}
  TSmartProduct = class
  public
    [BsonId]
    property Id: StringType read FId write FId;
    property Name: StringType read FName write FName;
    [BsonElement('sku')]
    property Sku: StringType read FSku write FSku;
    property Qty: IntType read FQty write FQty;
  end;

var
  Typed: TMongoCollectionFluent<TSmartProduct>;
  d: TSmartProduct;
  List: IList<TSmartProduct>;

Typed := TMongoCollectionFluent<TSmartProduct>.Create(Col);
d := TMongoPrototype.Entity<TSmartProduct>;

List := Typed
  .Find((d.Sku = 'W-1') and (d.Qty > 1))
  .Sort(d.Name.Asc)
  .Limit(10)
  .ToList;

Typed.UpdateOne(d.Sku = 'W-1',
  TMongoUpdateBuilder<TSmartProduct>.&Set(d.Qty, TValue.From(9)));
```

`Find` / `Where` / `UpdateOne` / `Delete*` / `CountDocuments` accept `BooleanExpression`. `Sort` takes `IOrderBy` from `Prop.Asc` / `Prop.Desc`. Do **not** invent anonymous Builders wrappers on the common path.

`TMongoFilterMatcher` understands `$eq` / `$ne` / `$gt` / `$gte` / `$lt` / `$lte` / `$in` / `$and` / `$or` (memory + wire mock). Live Atlas DSL round-trips stay Cesar-gated (Ignore).

## CLI

```bash
dext new mongo-api MyApi
```

See [S81](../../Specs/S81-Dext-Mongo.md).
