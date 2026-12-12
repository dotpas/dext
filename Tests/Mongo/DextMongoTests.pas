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
  Dext.Assertions,
  Dext.Testing,
  Dext.Testing.Attributes,
  Dext.Mongo,
  Dext.Mongo.Client,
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

end.
