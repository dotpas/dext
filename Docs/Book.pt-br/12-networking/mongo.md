# Dext.Mongo — API de Documentos (S81)

Acesso document-oriented ao MongoDB/Atlas no estilo do driver C#. O MVP traz store em memória para desenvolvimento e testes; troque `IMongoDocumentStore` quando o transporte wire estiver pronto.

## Registro

```pascal
uses Dext.Mongo, Dext.Mongo.Extensions;

TMongoServiceExtensions.AddMongo(Services,
  'mongodb+srv://user:pass@cluster0.example.mongodb.net/shop');
```

## Coleção JSON

```pascal
Client := TMongoClient.Create(Uri, TMemoryMongoStore.Create);
Col := Client.GetDatabase('shop').GetCollection('products');
Col.InsertOne('{"Name":"Widget","sku":"W-1"}');
Col.Find('{"sku":"W-1"}');
```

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

Typed := TMongoCollectionOf<TProduct>.Create(Col);
Typed.InsertOne(Product);
Typed.FindOne('{"sku":"W-1"}');
```

Filtros usam igualdade no topo do JSON (nomes de campo case-sensitive).
