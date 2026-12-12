{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
unit DextRagTests;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  Dext.Assertions,
  Dext.Testing,
  Dext.Testing.Attributes,
  Dext.Search.Core,
  Dext.Search.Vector,
  Dext.AI.Embeddings,
  Dext.AI.Rag;

type
  [TestFixture('Dext RAG / Embeddings')]
  TDextRagTests = class
  public
    [Test]
    procedure HashEmbeddings_AreNormalizedAndDeterministic;
    [Test]
    procedure VectorStore_RanksSimilarDocuments;
    [Test]
    procedure RagRetriever_HybridFindsIndexedDoc;
  end;

implementation

{ TDextRagTests }

procedure TDextRagTests.HashEmbeddings_AreNormalizedAndDeterministic;
var
  Emb: IDextEmbeddings;
  A, B: TArray<Double>;
  Sum: Double;
  I: Integer;
begin
  Emb := THashEmbeddings.Create(16);
  A := Emb.Embed('Delphi DataAPI gateway');
  B := Emb.Embed('Delphi DataAPI gateway');
  Dext.Assertions.Should(Length(A)).Be(16);
  Dext.Assertions.Should(Length(B)).Be(16);
  Sum := 0;
  for I := 0 to High(A) do
  begin
    Dext.Assertions.Should(A[I] = B[I]).BeTrue;
    Sum := Sum + A[I] * A[I];
  end;
  Dext.Assertions.Should(Abs(Sum - 1.0) < 0.01).BeTrue;
end;

procedure TDextRagTests.VectorStore_RanksSimilarDocuments;
var
  Emb: IDextEmbeddings;
  Store: IDextVectorStore;
  Hits: TArray<TVectorHit>;
begin
  Emb := THashEmbeddings.Create(32);
  Store := TMemoryVectorStore.Create;
  Store.Upsert('kb', '1', 'Mongo aggregation pipeline', Emb.Embed('Mongo aggregation pipeline'));
  Store.Upsert('kb', '2', 'VCL navigator layout', Emb.Embed('VCL navigator layout'));
  Hits := Store.Search('kb', Emb.Embed('Mongo aggregate'), 2);
  Dext.Assertions.Should(Length(Hits) >= 1).BeTrue;
  Dext.Assertions.Should(Hits[0].DocumentId).Be('1');
end;

procedure TDextRagTests.RagRetriever_HybridFindsIndexedDoc;
var
  Emb: IDextEmbeddings;
  Store: IDextVectorStore;
  Text: IDextSearch;
  Rag: TDextRagRetriever;
  Hits: TArray<TVectorHit>;
begin
  Emb := THashEmbeddings.Create(32);
  Store := TMemoryVectorStore.Create;
  Text := TMemorySearchEngine.Create;
  Rag := TDextRagRetriever.Create(Emb, Store, Text, smHybrid);
  try
    Rag.Index('kb', 'a', 'HybridCache tag invalidation stampede');
    Rag.Index('kb', 'b', 'OData metadata batch gateway');
    Hits := Rag.Retrieve('kb', 'HybridCache stampede', 3);
    Dext.Assertions.Should(Length(Hits) >= 1).BeTrue;
    Dext.Assertions.Should(Hits[0].DocumentId).Be('a');
  finally
    Rag.Free;
  end;
end;

end.
