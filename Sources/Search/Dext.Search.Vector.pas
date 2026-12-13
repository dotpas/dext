{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2025 Cesar Romero & Dext Contributors             }
{                                                                           }
{                                                                           }
{           Licensed under the Apache License, Version 2.0 (the "License"); }
{           you may not use this file except in compliance with the License.}
{           You may obtain a copy of the License at                         }
{                                                                           }
{               http://www.apache.org/licenses/LICENSE-2.0                  }
{                                                                           }
{           Unless required by applicable law or agreed to in writing,      }
{           software distributed under the License is distributed on an     }
{           "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND,    }
{           either express or implied. See the License for the specific     }
{           language governing permissions and limitations under the        }
{           License.                                                        }
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-12-12                                                      }
{                                                                           }
{  S82 — In-memory vector store + SearchMode enum (RAG wires in Dext.AI).   }
{                                                                           }
{***************************************************************************}
unit Dext.Search.Vector;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.SyncObjs,
  Dext.Collections,
  Dext.Collections.Dict;

type
  /// <summary>Search mode for hybrid RAG retrieval.</summary>
  TDextSearchMode = (
    smFullText,
    smVector,
    smHybrid
  );

  /// <summary>One vector hit.</summary>
  TVectorHit = record
    DocumentId: string;
    Score: Double;
    Text: string;
  end;

  /// <summary>Process-local vector store keyed by collection + document id.</summary>
  IDextVectorStore = interface
    ['{A8A28203-8200-4B11-9C01-ABCDEF000083}']
    procedure Upsert(const ACollection, ADocumentId, AText: string;
      const AEmbedding: TArray<Double>);
    procedure Remove(const ACollection, ADocumentId: string);
    function Search(const ACollection: string; const AQueryEmbedding: TArray<Double>;
      ATop: Integer = 5): TArray<TVectorHit>;
  end;

  /// <summary>In-memory cosine vector store.</summary>
  TMemoryVectorStore = class(TInterfacedObject, IDextVectorStore)
  private type
    TEntry = record
      Text: string;
      Embedding: TArray<Double>;
    end;
  private
    FLock: TCriticalSection;
    FData: IDictionary<string, IDictionary<string, TEntry>>;
    function Cosine(const A, B: TArray<Double>): Double;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Upsert(const ACollection, ADocumentId, AText: string;
      const AEmbedding: TArray<Double>);
    procedure Remove(const ACollection, ADocumentId: string);
    function Search(const ACollection: string; const AQueryEmbedding: TArray<Double>;
      ATop: Integer = 5): TArray<TVectorHit>;
  end;

implementation

uses
  System.Math;

{ TMemoryVectorStore }

constructor TMemoryVectorStore.Create;
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FData := TCollections.CreateDictionary<string, IDictionary<string, TEntry>>;
end;

destructor TMemoryVectorStore.Destroy;
begin
  FreeAndNil(FLock);
  inherited Destroy;
end;

function TMemoryVectorStore.Cosine(const A, B: TArray<Double>): Double;
var
  i: Integer;
  Dot, Na, Nb: Double;
  N: Integer;
begin
  N := Min(Length(A), Length(B));
  if N = 0 then
    Exit(0);
  Dot := 0;
  Na := 0;
  Nb := 0;
  for i := 0 to N - 1 do
  begin
    Dot := Dot + A[i] * B[i];
    Na := Na + A[i] * A[i];
    Nb := Nb + B[i] * B[i];
  end;
  Na := Sqrt(Na);
  Nb := Sqrt(Nb);
  if (Na = 0) or (Nb = 0) then
    Exit(0);
  Result := Dot / (Na * Nb);
end;

procedure TMemoryVectorStore.Upsert(const ACollection, ADocumentId, AText: string;
  const AEmbedding: TArray<Double>);
var
  Bucket: IDictionary<string, TEntry>;
  Entry: TEntry;
begin
  FLock.Enter;
  try
    if not FData.TryGetValue(ACollection, Bucket) then
    begin
      Bucket := TCollections.CreateDictionary<string, TEntry>;
      FData.AddOrSetValue(ACollection, Bucket);
    end;
    Entry.Text := AText;
    Entry.Embedding := Copy(AEmbedding);
    Bucket.AddOrSetValue(ADocumentId, Entry);
  finally
    FLock.Leave;
  end;
end;

procedure TMemoryVectorStore.Remove(const ACollection, ADocumentId: string);
var
  Bucket: IDictionary<string, TEntry>;
begin
  FLock.Enter;
  try
    if FData.TryGetValue(ACollection, Bucket) then
      Bucket.Remove(ADocumentId);
  finally
    FLock.Leave;
  end;
end;

function TMemoryVectorStore.Search(const ACollection: string;
  const AQueryEmbedding: TArray<Double>; ATop: Integer): TArray<TVectorHit>;
var
  Bucket: IDictionary<string, TEntry>;
  Pair: TPair<string, TEntry>;
  Hits: TArray<TVectorHit>;
  Count: Integer;
  i, j: Integer;
  Temp: TVectorHit;
  Cap: Integer;
begin
  if ATop <= 0 then
    ATop := 5;
  SetLength(Hits, 0);
  Count := 0;
  FLock.Enter;
  try
    if not FData.TryGetValue(ACollection, Bucket) then
      Exit(Hits);
    for Pair in Bucket do
    begin
      SetLength(Hits, Count + 1);
      Hits[Count].DocumentId := Pair.Key;
      Hits[Count].Text := Pair.Value.Text;
      Hits[Count].Score := Cosine(AQueryEmbedding, Pair.Value.Embedding);
      Inc(Count);
    end;
  finally
    FLock.Leave;
  end;

  for i := 0 to High(Hits) - 1 do
    for j := i + 1 to High(Hits) do
      if Hits[j].Score > Hits[i].Score then
      begin
        Temp := Hits[i];
        Hits[i] := Hits[j];
        Hits[j] := Temp;
      end;

  Cap := Min(ATop, Length(Hits));
  SetLength(Result, Cap);
  for i := 0 to Cap - 1 do
    Result[i] := Hits[i];
end;

end.
