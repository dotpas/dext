{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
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
{                                                                           }
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-11-15                                                      }
{                                                                           }
{  S82 — Unified search contracts + in-memory FTS fallback.                 }
{                                                                           }
{***************************************************************************}
unit Dext.Search.Core;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.Classes,
  Dext.Collections,
  Dext.Collections.Dict;

type
  /// <summary>Provider selection for <c>AddDextSearch</c>.</summary>
  TDextSearchProvider = (
    /// <summary>Prefer native dialect later; today resolves to memory fallback.</summary>
    spAuto,
    /// <summary>In-process inverted index (mandatory fallback / tests).</summary>
    spMemory,
    /// <summary>Local SQLite FTS5 sidecar file (no cloud / Atlas).</summary>
    spSqliteFts5
  );

  /// <summary>One ranked hit from a search.</summary>
  TSearchHit = record
    DocumentId: string;
    Score: Double;
    Snippet: string;
  end;

  /// <summary>Shared tokenization / ranking helpers for memory and FTS5 providers.</summary>
  TDextSearchText = class
  public
    class function Tokenize(const AText: string): TArray<string>; static;
    /// <summary>Builds an FTS5 MATCH expression (terms joined with AND).</summary>
    class function BuildFts5Match(const AQuery: string): string; static;
    class procedure SortHitsByScore(var AHits: TArray<TSearchHit>); static;
    class function MakeSnippet(const AText: string; AMaxLen: Integer = 120): string; static;
  end;

  /// <summary>Paged search outcome.</summary>
  TSearchResult = record
    Hits: TArray<TSearchHit>;
    Total: Integer;
  end;

  /// <summary>Search options (<c>Top</c>/<c>Skip</c>).</summary>
  TSearchOptions = record
    Top: Integer;
    Skip: Integer;
    class function Default: TSearchOptions; static;
  end;

  /// <summary>Index maintenance for a logical collection.</summary>
  IDextSearchIndex = interface
    ['{A8A28201-8200-4B11-9C01-ABCDEF000082}']
    procedure Index(const ACollection, ADocumentId, AText: string);
    procedure Remove(const ACollection, ADocumentId: string);
    procedure Clear(const ACollection: string);
    procedure Rebuild(const ACollection: string);
  end;

  /// <summary>Unified full-text search entry point.</summary>
  IDextSearch = interface
    ['{A8A28202-8200-4B11-9C01-ABCDEF000082}']
    function Search(const ACollection, AQuery: string): TSearchResult; overload;
    function Search(const ACollection, AQuery: string;
      const AOptions: TSearchOptions): TSearchResult; overload;
    function GetIndex: IDextSearchIndex;
    property Index: IDextSearchIndex read GetIndex;
  end;

  /// <summary>
  ///   In-memory inverted index — mandatory FTS fallback when no dialect sidecar
  ///   is configured. Tokenizes on non-letters/digits; AND query.
  /// </summary>
  TMemorySearchEngine = class(TInterfacedObject, IDextSearch, IDextSearchIndex)
  private
    FLock: TObject;
    /// <summary>collection → docId → raw text</summary>
    FDocs: IDictionary<string, IDictionary<string, string>>;
    /// <summary>collection → token → docId set</summary>
    FInv: IDictionary<string, IDictionary<string, IDictionary<string, Boolean>>>;
    function EnsureDocs(const ACollection: string): IDictionary<string, string>;
    function EnsureInv(const ACollection: string): IDictionary<string, IDictionary<string, Boolean>>;
    procedure IndexUnlocked(const ACollection, ADocumentId, AText: string);
    procedure RemoveUnlocked(const ACollection, ADocumentId: string);
  public
    constructor Create;
    destructor Destroy; override;
    procedure Index(const ACollection, ADocumentId, AText: string);
    procedure Remove(const ACollection, ADocumentId: string);
    procedure Clear(const ACollection: string);
    procedure Rebuild(const ACollection: string);
    function Search(const ACollection, AQuery: string): TSearchResult; overload;
    function Search(const ACollection, AQuery: string;
      const AOptions: TSearchOptions): TSearchResult; overload;
    function GetIndex: IDextSearchIndex;
  end;

implementation

uses
  System.Character,
  System.Math;

{ TSearchOptions }

class function TSearchOptions.Default: TSearchOptions;
begin
  Result.Top := 20;
  Result.Skip := 0;
end;

{ TDextSearchText }

class function TDextSearchText.Tokenize(const AText: string): TArray<string>;
var
  Tokens: IList<string>;
  Current: string;
  Ch: Char;
  Seen: IDictionary<string, Boolean>;
begin
  Tokens := TCollections.CreateList<string>;
  Seen := TCollections.CreateDictionary<string, Boolean>;
  Current := '';
  for Ch in AText do
  begin
    if Ch.IsLetterOrDigit then
      Current := Current + Ch.ToLower
    else if Current <> '' then
    begin
      if not Seen.ContainsKey(Current) then
      begin
        Seen.AddOrSetValue(Current, True);
        Tokens.Add(Current);
      end;
      Current := '';
    end;
  end;
  if (Current <> '') and not Seen.ContainsKey(Current) then
    Tokens.Add(Current);
  Result := Tokens.ToArray;
end;

class function TDextSearchText.BuildFts5Match(const AQuery: string): string;
var
  Terms: TArray<string>;
  Index: Integer;
begin
  Terms := Tokenize(AQuery);
  if Length(Terms) = 0 then
    Exit('');
  Result := Terms[0];
  for Index := 1 to High(Terms) do
    Result := Result + ' AND ' + Terms[Index];
end;

class procedure TDextSearchText.SortHitsByScore(var AHits: TArray<TSearchHit>);
var
  i, j: Integer;
  Temp: TSearchHit;
begin
  for i := 0 to High(AHits) - 1 do
    for j := i + 1 to High(AHits) do
      if (AHits[j].Score > AHits[i].Score) or
         ((AHits[j].Score = AHits[i].Score) and
          (CompareText(AHits[j].DocumentId, AHits[i].DocumentId) < 0)) then
      begin
        Temp := AHits[i];
        AHits[i] := AHits[j];
        AHits[j] := Temp;
      end;
end;

class function TDextSearchText.MakeSnippet(const AText: string; AMaxLen: Integer): string;
begin
  if AMaxLen <= 0 then
    AMaxLen := 120;
  if Length(AText) > AMaxLen then
    Result := Copy(AText, 1, AMaxLen - 3) + '...'
  else
    Result := AText;
end;

{ TMemorySearchEngine }

constructor TMemorySearchEngine.Create;
begin
  inherited Create;
  FLock := TObject.Create;
  FDocs := TCollections.CreateDictionary<string, IDictionary<string, string>>;
  FInv := TCollections.CreateDictionary<string, IDictionary<string, IDictionary<string, Boolean>>>;
end;

destructor TMemorySearchEngine.Destroy;
begin
  FLock.Free;
  inherited;
end;

function TMemorySearchEngine.GetIndex: IDextSearchIndex;
begin
  Result := Self;
end;

function TMemorySearchEngine.EnsureDocs(const ACollection: string): IDictionary<string, string>;
begin
  if not FDocs.TryGetValue(ACollection, Result) then
  begin
    Result := TCollections.CreateDictionary<string, string>;
    FDocs.AddOrSetValue(ACollection, Result);
  end;
end;

function TMemorySearchEngine.EnsureInv(const ACollection: string): IDictionary<string, IDictionary<string, Boolean>>;
begin
  if not FInv.TryGetValue(ACollection, Result) then
  begin
    Result := TCollections.CreateDictionary<string, IDictionary<string, Boolean>>;
    FInv.AddOrSetValue(ACollection, Result);
  end;
end;

procedure TMemorySearchEngine.RemoveUnlocked(const ACollection, ADocumentId: string);
var
  Docs: IDictionary<string, string>;
  Inv: IDictionary<string, IDictionary<string, Boolean>>;
  OldText: string;
  Token: string;
  Posting: IDictionary<string, Boolean>;
begin
  Docs := EnsureDocs(ACollection);
  Inv := EnsureInv(ACollection);
  if not Docs.TryGetValue(ADocumentId, OldText) then
    Exit;
  for Token in TDextSearchText.Tokenize(OldText) do
  begin
    if Inv.TryGetValue(Token, Posting) then
      Posting.Remove(ADocumentId);
  end;
  Docs.Remove(ADocumentId);
end;

procedure TMemorySearchEngine.IndexUnlocked(const ACollection, ADocumentId, AText: string);
var
  Docs: IDictionary<string, string>;
  Inv: IDictionary<string, IDictionary<string, Boolean>>;
  Token: string;
  Posting: IDictionary<string, Boolean>;
begin
  RemoveUnlocked(ACollection, ADocumentId);
  Docs := EnsureDocs(ACollection);
  Inv := EnsureInv(ACollection);
  Docs.AddOrSetValue(ADocumentId, AText);
  for Token in TDextSearchText.Tokenize(AText) do
  begin
    if not Inv.TryGetValue(Token, Posting) then
    begin
      Posting := TCollections.CreateDictionary<string, Boolean>;
      Inv.AddOrSetValue(Token, Posting);
    end;
    Posting.AddOrSetValue(ADocumentId, True);
  end;
end;

procedure TMemorySearchEngine.Index(const ACollection, ADocumentId, AText: string);
begin
  TMonitor.Enter(FLock);
  try
    IndexUnlocked(ACollection, ADocumentId, AText);
  finally
    TMonitor.Exit(FLock);
  end;
end;

procedure TMemorySearchEngine.Remove(const ACollection, ADocumentId: string);
begin
  TMonitor.Enter(FLock);
  try
    RemoveUnlocked(ACollection, ADocumentId);
  finally
    TMonitor.Exit(FLock);
  end;
end;

procedure TMemorySearchEngine.Clear(const ACollection: string);
begin
  TMonitor.Enter(FLock);
  try
    FDocs.Remove(ACollection);
    FInv.Remove(ACollection);
  finally
    TMonitor.Exit(FLock);
  end;
end;

procedure TMemorySearchEngine.Rebuild(const ACollection: string);
var
  Docs: IDictionary<string, string>;
  Snapshot: IDictionary<string, string>;
  Pair: TPair<string, string>;
begin
  TMonitor.Enter(FLock);
  try
    if not FDocs.TryGetValue(ACollection, Docs) then
      Exit;
    Snapshot := TCollections.CreateDictionary<string, string>;
    for Pair in Docs.ToArray do
      Snapshot.AddOrSetValue(Pair.Key, Pair.Value);
    FInv.Remove(ACollection);
    EnsureInv(ACollection);
    for Pair in Snapshot.ToArray do
      IndexUnlocked(ACollection, Pair.Key, Pair.Value);
  finally
    TMonitor.Exit(FLock);
  end;
end;

function TMemorySearchEngine.Search(const ACollection, AQuery: string): TSearchResult;
begin
  Result := Search(ACollection, AQuery, TSearchOptions.Default);
end;

function TMemorySearchEngine.Search(const ACollection, AQuery: string;
  const AOptions: TSearchOptions): TSearchResult;
var
  Terms: TArray<string>;
  Inv: IDictionary<string, IDictionary<string, Boolean>>;
  Docs: IDictionary<string, string>;
  Candidates: IDictionary<string, Double>;
  Term: string;
  Posting: IDictionary<string, Boolean>;
  DocId: string;
  First: Boolean;
  Hits: IList<TSearchHit>;
  Hit: TSearchHit;
  Sorted: TArray<TSearchHit>;
  CandidateIds: TArray<string>;
  Index: Integer;
  Top: Integer;
  Skip: Integer;
  Text: string;
begin
  Result.Total := 0;
  SetLength(Result.Hits, 0);
  Terms := TDextSearchText.Tokenize(AQuery);
  if Length(Terms) = 0 then
    Exit;

  TMonitor.Enter(FLock);
  try
    if not FInv.TryGetValue(ACollection, Inv) then
      Exit;
    Docs := EnsureDocs(ACollection);
    Candidates := TCollections.CreateDictionary<string, Double>;
    First := True;
    for Term in Terms do
    begin
      if not Inv.TryGetValue(Term, Posting) then
      begin
        Candidates.Clear;
        Break;
      end;
      if First then
      begin
        for DocId in Posting.Keys do
          Candidates.AddOrSetValue(DocId, 1.0);
        First := False;
      end
      else
      begin
        CandidateIds := Candidates.Keys;
        for DocId in CandidateIds do
        begin
          if not Posting.ContainsKey(DocId) then
            Candidates.Remove(DocId)
          else
            Candidates.AddOrSetValue(DocId, Candidates[DocId] + 1.0);
        end;
      end;
    end;

    Hits := TCollections.CreateList<TSearchHit>;
    for DocId in Candidates.Keys do
    begin
      Hit.DocumentId := DocId;
      Hit.Score := Candidates[DocId];
      if Docs.TryGetValue(DocId, Text) then
        Hit.Snippet := TDextSearchText.MakeSnippet(Text)
      else
        Hit.Snippet := '';
      Hits.Add(Hit);
    end;

    Sorted := Hits.ToArray;
    if Length(Sorted) > 1 then
      TDextSearchText.SortHitsByScore(Sorted);

    Result.Total := Length(Sorted);
    Skip := Max(0, AOptions.Skip);
    Top := AOptions.Top;
    if Top <= 0 then
      Top := 20;
    if Skip >= Length(Sorted) then
      SetLength(Result.Hits, 0)
    else
    begin
      SetLength(Result.Hits, Min(Top, Length(Sorted) - Skip));
      for Index := 0 to High(Result.Hits) do
        Result.Hits[Index] := Sorted[Skip + Index];
    end;
  finally
    TMonitor.Exit(FLock);
  end;
end;

end.
