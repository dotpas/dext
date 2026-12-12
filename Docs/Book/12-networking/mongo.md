# Dext.Mongo — Document API (S81)

Document-oriented MongoDB/Atlas access with a C# driver–style surface. The MVP ships an in-memory store for local work and tests; swap `IMongoDocumentStore` when a wire transport is ready.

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

## Change streams (memory)

```pascal
uses Dext.Mongo.ChangeStreams;

Stream := TMongoChangeStreams.WatchOrRaise(Store, 'demo', 'items');
Col.InsertOne('{"name":"a"}');
if Stream.TryNext(Ev) then
  // Ev.Operation = mcoInsert; Ev.RawJson has operationType/ns/documentKey
Stream.Close;
```

`TMemoryMongoStore` implements `IMongoChangeStreamHub` and publishes insert/update/delete. Live Atlas `$changeStream` stays Cesar-gated (DFE-26). Wire protocol / Vector Search are separate feature branches.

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

## CLI

```bash
dext new mongo-api MyApi
```

See [S81](../../Specs/S81-Dext-Mongo.md).
