{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2025 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-12-12                                                      }
{                                                                           }
{  S79/S82 — RAG retriever stub over embeddings + vector/FTS search.        }
{                                                                           }
{***************************************************************************}
unit Dext.AI.Rag;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  Dext.Collections,
  Dext.Collections.Dict,
  Dext.Search.Core,
  Dext.Search.Vector,
  Dext.AI.Embeddings;

type
  /// <summary>
  ///   Indexes text via embeddings and retrieves with
  ///   <see cref="TDextSearchMode"/> (full-text / vector / hybrid).
  /// </summary>
  TDextRagRetriever = class
  private
    FEmbeddings: IDextEmbeddings;
    FVectors: IDextVectorStore;
    FText: IDextSearch;
    FMode: TDextSearchMode;
  public
    constructor Create(const AEmbeddings: IDextEmbeddings;
      const AVectors: IDextVectorStore;
      const ATextSearch: IDextSearch = nil;
      AMode: TDextSearchMode = smHybrid);
    procedure Index(const ACollection, ADocumentId, AText: string);
    function Retrieve(const ACollection, AQuery: string;
      ATop: Integer = 5): TArray<TVectorHit>;
    property Mode: TDextSearchMode read FMode write FMode;
  end;

implementation

uses
  System.Math;

constructor TDextRagRetriever.Create(const AEmbeddings: IDextEmbeddings;
  const AVectors: IDextVectorStore; const ATextSearch: IDextSearch;
  AMode: TDextSearchMode);
begin
  inherited Create;
  if AEmbeddings = nil then
    raise EArgumentNilException.Create('AEmbeddings');
  if AVectors = nil then
    raise EArgumentNilException.Create('AVectors');
  FEmbeddings := AEmbeddings;
  FVectors := AVectors;
  FText := ATextSearch;
  FMode := AMode;
end;

procedure TDextRagRetriever.Index(const ACollection, ADocumentId, AText: string);
begin
  FVectors.Upsert(ACollection, ADocumentId, AText, FEmbeddings.Embed(AText));
  if FText <> nil then
    FText.Index.Index(ACollection, ADocumentId, AText);
end;

function TDextRagRetriever.Retrieve(const ACollection, AQuery: string;
  ATop: Integer): TArray<TVectorHit>;
var
  QueryVec: TArray<Double>;
  VectorHits: TArray<TVectorHit>;
  TextResult: TSearchResult;
  Merged: IDictionary<string, TVectorHit>;
  Hit: TVectorHit;
  TextHit: TSearchHit;
  I: Integer;
  Keys: TArray<string>;
  Cap: Integer;
begin
  if ATop <= 0 then
    ATop := 5;

  case FMode of
    smFullText:
      begin
        if FText = nil then
        begin
          SetLength(Result, 0);
          Exit;
        end;
        TextResult := FText.Search(ACollection, AQuery, TSearchOptions.Default);
        Cap := Min(ATop, Length(TextResult.Hits));
        SetLength(Result, Cap);
        for I := 0 to Cap - 1 do
        begin
          Result[I].DocumentId := TextResult.Hits[I].DocumentId;
          Result[I].Score := TextResult.Hits[I].Score;
          Result[I].Text := TextResult.Hits[I].Snippet;
        end;
      end;
    smVector:
      begin
        QueryVec := FEmbeddings.Embed(AQuery);
        Result := FVectors.Search(ACollection, QueryVec, ATop);
      end;
  else
    QueryVec := FEmbeddings.Embed(AQuery);
    VectorHits := FVectors.Search(ACollection, QueryVec, ATop * 2);
    Merged := TCollections.CreateDictionary<string, TVectorHit>;
    for Hit in VectorHits do
      Merged.AddOrSetValue(Hit.DocumentId, Hit);
    if FText <> nil then
    begin
      TextResult := FText.Search(ACollection, AQuery, TSearchOptions.Default);
      for TextHit in TextResult.Hits do
      begin
        if Merged.TryGetValue(TextHit.DocumentId, Hit) then
        begin
          Hit.Score := Hit.Score + TextHit.Score;
          Merged.AddOrSetValue(TextHit.DocumentId, Hit);
        end
        else
        begin
          Hit.DocumentId := TextHit.DocumentId;
          Hit.Score := TextHit.Score;
          Hit.Text := TextHit.Snippet;
          Merged.AddOrSetValue(TextHit.DocumentId, Hit);
        end;
      end;
    end;
    Keys := Merged.Keys;
    SetLength(Result, Length(Keys));
    for I := 0 to High(Keys) do
      Result[I] := Merged[Keys[I]];
    for I := 0 to High(Result) - 1 do
      for Cap := I + 1 to High(Result) do
        if Result[Cap].Score > Result[I].Score then
        begin
          Hit := Result[I];
          Result[I] := Result[Cap];
          Result[Cap] := Hit;
        end;
    Cap := Min(ATop, Length(Result));
    SetLength(Result, Cap);
  end;
end;

end.
