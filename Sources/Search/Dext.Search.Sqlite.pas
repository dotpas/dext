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
{  Created: 2026-12-12                                                      }
{                                                                           }
{  S82 — Local SQLite FTS5 sidecar (FireDAC). No Atlas / cloud PG.          }
{                                                                           }
{***************************************************************************}
unit Dext.Search.Sqlite;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.Classes,
  FireDAC.Comp.Client,
  Dext.Search.Core;

type
  /// <summary>
  ///   Persists a full-text index in a local SQLite file via FTS5.
  ///   Same <see cref="IDextSearch"/> surface as the memory provider.
  /// </summary>
  TSqliteFts5SearchEngine = class(TInterfacedObject, IDextSearch, IDextSearchIndex)
  private
    FDbPath: string;
    FConnection: TFDConnection;
    FLock: TObject;
    function GetConnection: TFDConnection;
    procedure EnsureSchema;
  public
    class constructor Create;
    /// <summary>Opens or creates <paramref name="ADbPath"/> (directory is created).</summary>
    constructor Create(const ADbPath: string);
    destructor Destroy; override;

    procedure Index(const ACollection, ADocumentId, AText: string);
    procedure Remove(const ACollection, ADocumentId: string);
    procedure Clear(const ACollection: string);
    procedure Rebuild(const ACollection: string);
    function Search(const ACollection, AQuery: string): TSearchResult; overload;
    function Search(const ACollection, AQuery: string;
      const AOptions: TSearchOptions): TSearchResult; overload;
    function GetIndex: IDextSearchIndex;
    property DbPath: string read FDbPath;
  end;

implementation

uses
  System.IOUtils,
  System.Math,
  System.Generics.Collections,
  Data.DB,
  FireDAC.Stan.Def,
  FireDAC.Stan.Param,
  FireDAC.Stan.Async,
  FireDAC.DApt,
  FireDAC.Phys.SQLite,
  FireDAC.Phys.SQLiteDef,
  FireDAC.Stan.ExprFuncs,
  FireDAC.Phys.SQLiteWrapper.Stat,
  Dext.Collections,
  Dext.Collections.Dict;

{ TSqliteFts5SearchEngine }

class constructor TSqliteFts5SearchEngine.Create;
begin
  // Force-link the static SQLite driver (same pattern as TSqliteJobStorage).
end;

constructor TSqliteFts5SearchEngine.Create(const ADbPath: string);
begin
  inherited Create;
  if Trim(ADbPath) = '' then
    raise EArgumentException.Create('TSqliteFts5SearchEngine requires a database path');
  FDbPath := ADbPath;
  FLock := TObject.Create;
  ForceDirectories(ExtractFilePath(ExpandFileName(FDbPath)));
  EnsureSchema;
end;

destructor TSqliteFts5SearchEngine.Destroy;
begin
  if Assigned(FConnection) then
  begin
    FConnection.Close;
    FConnection.Free;
  end;
  FLock.Free;
  inherited;
end;

function TSqliteFts5SearchEngine.GetIndex: IDextSearchIndex;
begin
  Result := Self;
end;

function TSqliteFts5SearchEngine.GetConnection: TFDConnection;
begin
  if not Assigned(FConnection) then
  begin
    FConnection := TFDConnection.Create(nil);
    FConnection.Params.DriverID := 'SQLite';
    FConnection.Params.Database := FDbPath;
    FConnection.Params.Add('LockingMode=Normal');
    FConnection.Params.Add('JournalMode=Delete');
    FConnection.Params.Add('Synchronous=Normal');
    FConnection.Params.Add('OpenMode=CreateUTF8');
    FConnection.LoginPrompt := False;
    FConnection.Open;
  end;
  Result := FConnection;
end;

procedure TSqliteFts5SearchEngine.EnsureSchema;
var
  Conn: TFDConnection;
begin
  TMonitor.Enter(FLock);
  try
    Conn := GetConnection;
    Conn.ExecSQL(
      'CREATE VIRTUAL TABLE IF NOT EXISTS dext_search USING fts5(' +
      '  collection UNINDEXED,' +
      '  doc_id UNINDEXED,' +
      '  body,' +
      '  tokenize = ''unicode61''' +
      ')');
  finally
    TMonitor.Exit(FLock);
  end;
end;

procedure TSqliteFts5SearchEngine.Index(const ACollection, ADocumentId, AText: string);
var
  Conn: TFDConnection;
  Q: TFDQuery;
begin
  TMonitor.Enter(FLock);
  try
    Conn := GetConnection;
    Conn.StartTransaction;
    try
      Q := TFDQuery.Create(nil);
      try
        Q.Connection := Conn;
        Q.SQL.Text :=
          'DELETE FROM dext_search WHERE collection = :c AND doc_id = :d';
        Q.ParamByName('c').AsString := ACollection;
        Q.ParamByName('d').AsString := ADocumentId;
        Q.ExecSQL;

        Q.SQL.Text :=
          'INSERT INTO dext_search(collection, doc_id, body) VALUES (:c, :d, :b)';
        Q.ParamByName('c').AsString := ACollection;
        Q.ParamByName('d').AsString := ADocumentId;
        Q.ParamByName('b').AsString := AText;
        Q.ExecSQL;
      finally
        Q.Free;
      end;
      Conn.Commit;
    except
      Conn.Rollback;
      raise;
    end;
  finally
    TMonitor.Exit(FLock);
  end;
end;

procedure TSqliteFts5SearchEngine.Remove(const ACollection, ADocumentId: string);
var
  Conn: TFDConnection;
  Q: TFDQuery;
begin
  TMonitor.Enter(FLock);
  try
    Conn := GetConnection;
    Q := TFDQuery.Create(nil);
    try
      Q.Connection := Conn;
      Q.SQL.Text :=
        'DELETE FROM dext_search WHERE collection = :c AND doc_id = :d';
      Q.ParamByName('c').AsString := ACollection;
      Q.ParamByName('d').AsString := ADocumentId;
      Q.ExecSQL;
    finally
      Q.Free;
    end;
  finally
    TMonitor.Exit(FLock);
  end;
end;

procedure TSqliteFts5SearchEngine.Clear(const ACollection: string);
var
  Conn: TFDConnection;
  Q: TFDQuery;
begin
  TMonitor.Enter(FLock);
  try
    Conn := GetConnection;
    Q := TFDQuery.Create(nil);
    try
      Q.Connection := Conn;
      Q.SQL.Text := 'DELETE FROM dext_search WHERE collection = :c';
      Q.ParamByName('c').AsString := ACollection;
      Q.ExecSQL;
    finally
      Q.Free;
    end;
  finally
    TMonitor.Exit(FLock);
  end;
end;

procedure TSqliteFts5SearchEngine.Rebuild(const ACollection: string);
var
  Conn: TFDConnection;
  Q: TFDQuery;
  Docs: IDictionary<string, string>;
  Pair: TPair<string, string>;
begin
  // Snapshot bodies then re-index (FTS5 has no cheap "rebuild postings only"
  // without content= tables; re-insert is enough for the sidecar).
  Docs := TCollections.CreateDictionary<string, string>;
  TMonitor.Enter(FLock);
  try
    Conn := GetConnection;
    Q := TFDQuery.Create(nil);
    try
      Q.Connection := Conn;
      Q.SQL.Text :=
        'SELECT doc_id, body FROM dext_search WHERE collection = :c';
      Q.ParamByName('c').AsString := ACollection;
      Q.Open;
      while not Q.Eof do
      begin
        Docs.AddOrSetValue(Q.FieldByName('doc_id').AsString, Q.FieldByName('body').AsString);
        Q.Next;
      end;
    finally
      Q.Free;
    end;
  finally
    TMonitor.Exit(FLock);
  end;

  Clear(ACollection);
  for Pair in Docs.ToArray do
    Index(ACollection, Pair.Key, Pair.Value);
end;

function TSqliteFts5SearchEngine.Search(const ACollection, AQuery: string): TSearchResult;
begin
  Result := Search(ACollection, AQuery, TSearchOptions.Default);
end;

function TSqliteFts5SearchEngine.Search(const ACollection, AQuery: string;
  const AOptions: TSearchOptions): TSearchResult;
var
  MatchExpr: string;
  Conn: TFDConnection;
  Q: TFDQuery;
  CountQ: TFDQuery;
  Hits: IList<TSearchHit>;
  Hit: TSearchHit;
  Sorted: TArray<TSearchHit>;
  Top: Integer;
  Skip: Integer;
  Body: string;
  Bm25: Double;
begin
  Result.Total := 0;
  SetLength(Result.Hits, 0);
  MatchExpr := TDextSearchText.BuildFts5Match(AQuery);
  if MatchExpr = '' then
    Exit;

  Top := AOptions.Top;
  if Top <= 0 then
    Top := 20;
  Skip := Max(0, AOptions.Skip);

  TMonitor.Enter(FLock);
  try
    Conn := GetConnection;

    CountQ := TFDQuery.Create(nil);
    try
      CountQ.Connection := Conn;
      CountQ.SQL.Text :=
        'SELECT COUNT(*) AS cnt FROM dext_search' +
        ' WHERE dext_search MATCH :m AND collection = :c';
      CountQ.ParamByName('m').AsString := MatchExpr;
      CountQ.ParamByName('c').AsString := ACollection;
      CountQ.Open;
      Result.Total := CountQ.FieldByName('cnt').AsInteger;
    finally
      CountQ.Free;
    end;

    if Result.Total = 0 then
      Exit;

    Hits := TCollections.CreateList<TSearchHit>;
    Q := TFDQuery.Create(nil);
    try
      Q.Connection := Conn;
      // bm25(): lower is better — invert so Score matches memory (higher better)
      Q.SQL.Text :=
        'SELECT doc_id, body, bm25(dext_search) AS rank_score' +
        ' FROM dext_search' +
        ' WHERE dext_search MATCH :m AND collection = :c' +
        ' ORDER BY rank_score' +
        ' LIMIT :lim OFFSET :off';
      Q.ParamByName('m').AsString := MatchExpr;
      Q.ParamByName('c').AsString := ACollection;
      Q.ParamByName('lim').AsInteger := Top;
      Q.ParamByName('off').AsInteger := Skip;
      Q.Open;
      while not Q.Eof do
      begin
        Hit.DocumentId := Q.FieldByName('doc_id').AsString;
        Body := Q.FieldByName('body').AsString;
        Hit.Snippet := TDextSearchText.MakeSnippet(Body);
        Bm25 := Q.FieldByName('rank_score').AsFloat;
        Hit.Score := -Bm25;
        Hits.Add(Hit);
        Q.Next;
      end;
    finally
      Q.Free;
    end;

    Sorted := Hits.ToArray;
    if Length(Sorted) > 1 then
      TDextSearchText.SortHitsByScore(Sorted);
    Result.Hits := Sorted;
  finally
    TMonitor.Exit(FLock);
  end;
end;

end.
