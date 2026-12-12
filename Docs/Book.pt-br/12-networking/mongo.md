# Dext.Mongo — API documental (S81)

Acesso document-oriented a MongoDB/Atlas com superfície no estilo do driver C#. Trabalho local usa `TMemoryMongoStore`. Caminho wire: BSON + OP_MSG (`Dext.Mongo.Bson` / `Dext.Mongo.Wire`) com transporte mock nos unit tests e `TTcpMongoWireTransport` para Atlas live (TLS/SCRAM ainda Cesar-gated).

## Registro

```pascal
uses Dext.Mongo, Dext.Mongo.Extensions;

TMongoServiceExtensions.AddMongo(Services,
  'mongodb+srv://user:pass@cluster0.example.mongodb.net/shop');
```

## Coleção JSON

```pascal
var Client: IMongoClient;
var Col: IMongoCollection;

Client := TMongoClient.Create(Uri, TMemoryMongoStore.Create);
Col := Client.GetDatabase('shop').GetCollection('products');
Col.InsertOne('{"Name":"Widget","sku":"W-1"}');
Col.Find('{"sku":"W-1"}');
```

## Bulk, aggregation e índices

```pascal
Docs := TCollections.CreateList<string>;
Docs.Add('{"sku":"W-1"}');
Docs.Add('{"sku":"W-2"}');
Ids := Col.InsertMany(Docs);

Results := Col.Aggregate(
  '[{"$match":{"sku":"W-1"}},{"$project":{"sku":1}}]');

Col.CreateIndex('{"sku":1}', 'ix_sku', True); // unique
```

`TMemoryMongoStore` implementa `InsertMany`, `Aggregate` (pipeline JSON via `TMongoAggregateRunner`) e `CreateIndex` (incluindo unique).

## Transporte wire / Atlas

```pascal
uses Dext.Mongo.Wire;

// Unit path — OP_MSG + respostas mock (sem rede)
Client := TMongoClient.Create(Uri, TWireMongoStore.Create(TMockMongoWireTransport.Create));

// TCP live (mongodb+srv marca UseTls). Testes de round-trip ficam Ignore/pending.
Client := TMongoClient.Create(Uri, TWireMongoStore.CreateTcpFromUri(Uri));
// ou DI:
TMongoServiceExtensions.AddMongoWireMock(Services, Uri);
TMongoServiceExtensions.AddMongoWire(Services, Uri);
```

## Change streams (memória)

```pascal
uses Dext.Mongo.ChangeStreams;

Stream := TMongoChangeStreams.WatchOrRaise(Store, 'demo', 'items');
Col.InsertOne('{"name":"a"}');
if Stream.TryNext(Ev) then
  // Ev.Operation = mcoInsert; Ev.RawJson com operationType/ns/documentKey
Stream.Close;
```

`TMemoryMongoStore` implementa `IMongoChangeStreamHub` e publica insert/update/delete. Hello/CRUD live, `$changeStream` e Vector Search no Atlas ficam Cesar-gated (DFE-26).

## Atlas Vector Search (cosseno em memória)

```pascal
uses Dext.Mongo.VectorSearch;

Opts := TMongoVectorSearchOptions.Create('default', 'embedding', 10);
Pipeline := TMongoVectorSearch.BuildPipeline(QueryVector, Opts);
Docs := Col.Aggregate(Pipeline);
```

O Aggregate em memória ranqueia por similaridade de cosseno quando o pipeline inclui `$vectorSearch`. Índices live de Atlas Vector Search ficam Cesar-gated (DFE-26).

## POCOs tipados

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

Filtros usam igualdade top-level em valores JSON (nomes de campo case-sensitive).

## DSL Builders (estilo driver C#)

Smart Properties (`StringType` / `IntType` / `Prop<T>`) e expressões viram JSON de filtro Mongo. Use `TMongoCollectionFluent<T>` para Find/Update/Delete.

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
  Filter: TMongoFilterDefinition;
  List: IList<TSmartProduct>;

Typed := TMongoCollectionFluent<TSmartProduct>.Create(Col);

Filter := TMongoFilterBuilder<TSmartProduct>.Where(
  function(Doc: TSmartProduct): BooleanExpression
  begin
    Result := (Doc.Sku = 'W-1') and (Doc.Qty > 1);
  end);

List := Typed.Find(Filter)
  .Sort(TMongoSortBuilder<TSmartProduct>.Ascending(
    TMongoPrototype.Entity<TSmartProduct>.Name))
  .Limit(10)
  .ToList;

Typed.UpdateOne(
  TMongoFilterBuilder<TSmartProduct>.Eq(
    TMongoPrototype.Entity<TSmartProduct>.Sku, TValue.From('W-1')),
  TMongoUpdateBuilder<TSmartProduct>.&Set(
    TMongoPrototype.Entity<TSmartProduct>.Qty, TValue.From(9)));
```

`TMongoFilterMatcher` entende `$eq` / `$ne` / `$gt` / `$gte` / `$lt` / `$lte` / `$in` / `$and` / `$or` (memória + wire mock). Round-trips live Atlas com Builders ficam Cesar-gated (Ignore).

## CLI

```bash
dext new mongo-api MyApi
```

Ver [S81](../../Specs/S81-Dext-Mongo.md).
