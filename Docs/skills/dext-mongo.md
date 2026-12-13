---
name: dext-mongo
description: Use Dext.Mongo document API (S81) — memory/wire stores, change streams, vector search, and ORM-style Smart Properties DSL (TMongoPrototype + Find/Sort). Use when writing Mongo/Atlas code or dext new mongo-api.
---

# Dext.Mongo (S81)

## Import / register

```pascal
uses Dext.Mongo, Dext.Mongo.Extensions;

TMongoServiceExtensions.AddMongo(Services,
  'mongodb+srv://user:pass@cluster0.example.mongodb.net/shop');
```

Local/unit path: `TMemoryMongoStore`. Live Atlas (TLS/SCRAM) stays Cesar-gated.

## JSON collection

```pascal
Client := TMongoClient.Create(Uri, TMemoryMongoStore.Create);
Col := Client.GetDatabase('shop').GetCollection('products');
Col.InsertOne('{"Name":"Widget","sku":"W-1"}');
Col.Find('{"sku":"W-1"}');
Ids := Col.InsertMany(Docs); // IList<string> of JSON docs
Results := Col.Aggregate('[{"$match":{"sku":"W-1"}}]');
Col.CreateIndex('{"sku":1}', 'ix_sku', True); // unique
```

## Wire / Atlas

```pascal
uses Dext.Mongo.Wire;

Client := TMongoClient.Create(Uri, TWireMongoStore.Create(TMockMongoWireTransport.Create));
Client := TMongoClient.Create(Uri, TWireMongoStore.CreateTcpFromUri(Uri));
TMongoServiceExtensions.AddMongoWireMock(Services, Uri);
TMongoServiceExtensions.AddMongoWire(Services, Uri);
```

## Change streams (memory)

```pascal
uses Dext.Mongo.ChangeStreams;

Stream := TMongoChangeStreams.WatchOrRaise(Store, 'demo', 'items');
Col.InsertOne('{"name":"a"}');
if Stream.TryNext(Ev) then
  // Ev.Operation = mcoInsert; Ev.RawJson …
Stream.Close;
```

## Atlas Vector Search (memory cosine)

```pascal
uses Dext.Mongo.VectorSearch;

Opts := TMongoVectorSearchOptions.Create('default', 'embedding', 10);
Pipeline := TMongoVectorSearch.BuildPipeline(QueryVector, Opts);
Docs := Col.Aggregate(Pipeline);
```

## ORM-style DSL (required shape for agents)

Same surface as DbSet: `BooleanExpression` and `d.Name.Asc`. **Do not** invent anonymous Builders wrappers on the common path.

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

Also valid:

```pascal
Filter := TMongoFilter.Where((d.Sku = 'W-1') and (d.Qty > 1));
```

`Find` / `Where` / `UpdateOne` / `Delete*` / `CountDocuments` take `BooleanExpression`. `Sort` takes `IOrderBy` from `Prop.Asc` / `Prop.Desc`.

Matcher ops (memory + wire mock): `$eq` `$ne` `$gt` `$gte` `$lt` `$lte` `$in` `$and` `$or`.

> Tip `d8282991` on `feature/mongo-csharp-dsl` owns this DSL rewrite — merge to develop only when Cesar asks. Agents must still emit this shape.

## CLI

```bash
dext new mongo-api MyApi
```

## Rules

- Prefer Smart Properties aliases (`StringType`, `IntType`, …) on typed POCOs used with the DSL.
- Unit tests: memory store / wire mock. Live Atlas hello/CRUD/streams/vector = Ignore / Cesar-gated.
- Credentials never in source — Options / `IDextSecretStore` / env.

## Refs

- Book `12-networking/mongo.md` (EN/PT)
- Spec S81
