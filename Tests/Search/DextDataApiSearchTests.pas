{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
unit DextDataApiSearchTests;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  Dext.Assertions,
  Dext.Testing,
  Dext.Testing.Attributes,
  Dext.Search.Core,
  Dext.Web.DataApi.Search;

type
  TBook = class
  end;

  [TestFixture('Dext DataAPI ?q= search')]
  TDextDataApiSearchTests = class
  public
    [Test]
    procedure CollectionForEntity_StripsTPrefix;
    [Test]
    procedure SearchDocumentIds_ReturnsHits;
    [Test]
    procedure HitsToJson_SerializesArray;
  end;

implementation

procedure TDextDataApiSearchTests.CollectionForEntity_StripsTPrefix;
begin
  Dext.Assertions.Should(TDataApiQuerySearch.CollectionForEntity(TBook)).Be('Book');
end;

procedure TDextDataApiSearchTests.SearchDocumentIds_ReturnsHits;
var
  Engine: IDextSearch;
  Ids: TArray<string>;
begin
  Engine := TMemorySearchEngine.Create;
  Engine.Index.Index('Book', '1', 'Ada Lovelace biography');
  Engine.Index.Index('Book', '2', 'other title');
  Ids := TDataApiQuerySearch.SearchDocumentIds(Engine, 'Book', 'Ada');
  Dext.Assertions.Should(Length(Ids)).Be(1);
  Dext.Assertions.Should(Ids[0]).Be('1');
  Dext.Assertions.Should(TDataApiQuerySearch.IdInSet('1', Ids)).BeTrue;
end;

procedure TDextDataApiSearchTests.HitsToJson_SerializesArray;
var
  Engine: IDextSearch;
  Json: string;
begin
  Engine := TMemorySearchEngine.Create;
  Engine.Index.Index('Book', '9', 'search me');
  Json := TDataApiQuerySearch.HitsToJson(Engine.Search('Book', 'search'));
  Dext.Assertions.Should(Json.Contains('"id":"9"')).BeTrue;
  Dext.Assertions.Should(Json.StartsWith('[')).BeTrue;
end;

end.
