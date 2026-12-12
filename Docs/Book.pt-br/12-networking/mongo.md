# Dext.Mongo — API documental (S81)

Acesso document-oriented a MongoDB/Atlas com superfície no estilo do driver C#. O MVP traz store em memória para trabalho local e testes; troque `IMongoDocumentStore` quando o transporte wire estiver pronto.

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

## Change streams (memória)

```pascal
uses Dext.Mongo.ChangeStreams;

Stream := TMongoChangeStreams.WatchOrRaise(Store, 'demo', 'items');
Col.InsertOne('{"name":"a"}');
if Stream.TryNext(Ev) then
  // Ev.Operation = mcoInsert; Ev.RawJson com operationType/ns/documentKey
Stream.Close;
```

`TMemoryMongoStore` implementa `IMongoChangeStreamHub` e publica insert/update/delete. `$changeStream` live no Atlas fica Cesar-gated (DFE-26). Wire / Vector Search são branches separadas.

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

## CLI

```bash
dext new mongo-api MyApi
```

Ver [S81](../../Specs/S81-Dext-Mongo.md).
