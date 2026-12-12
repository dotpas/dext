{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
unit DextSearchTests;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.IOUtils,
  Dext.Assertions,
  Dext.Testing,
  Dext.Testing.Attributes,
  Dext.Search;

type
  [TestFixture('Dext Search')]
  TDextSearchTests = class
  public
    [Test]
    procedure Memory_IndexesAndFindsByAndQuery;
    [Test]
    procedure Memory_RemoveClearsDocument;
    [Test]
    procedure Memory_RespectsTopAndSkip;
    [Test]
    procedure Memory_RebuildRestoresPostings;
    [Test]
    procedure SqliteFts5_IndexesAndFindsByAndQuery;
    [Test]
    procedure SqliteFts5_RemoveAndRebuild;
    [Test]
    procedure BuildFts5Match_JoinsTokensWithAnd;
  end;

implementation

{ TDextSearchTests }

procedure TDextSearchTests.Memory_IndexesAndFindsByAndQuery;
var
  Search: IDextSearch;
  Result: TSearchResult;
begin
  Search := TMemorySearchEngine.Create;
  Search.Index.Index('docs', '1', 'Delphi web framework with DataAPI');
  Search.Index.Index('docs', '2', 'Flutter-like navigator for VCL');
  Search.Index.Index('docs', '3', 'DataAPI and OData filters');

  Result := Search.Search('docs', 'dataapi');
  Dext.Assertions.Should(Result.Total).Be(2);
  Dext.Assertions.Should(Result.Hits[0].DocumentId <> '').BeTrue;

  Result := Search.Search('docs', 'dataapi odata');
  Dext.Assertions.Should(Result.Total).Be(1);
  Dext.Assertions.Should(Result.Hits[0].DocumentId).Be('3');
end;

procedure TDextSearchTests.Memory_RemoveClearsDocument;
var
  Search: IDextSearch;
  Result: TSearchResult;
begin
  Search := TMemorySearchEngine.Create;
  Search.Index.Index('docs', '1', 'alpha beta');
  Search.Index.Remove('docs', '1');
  Result := Search.Search('docs', 'alpha');
  Dext.Assertions.Should(Result.Total).Be(0);
end;

procedure TDextSearchTests.Memory_RespectsTopAndSkip;
var
  Search: IDextSearch;
  Options: TSearchOptions;
  Result: TSearchResult;
  Index: Integer;
begin
  Search := TMemorySearchEngine.Create;
  for Index := 1 to 5 do
    Search.Index.Index('docs', IntToStr(Index), 'shared term item ' + IntToStr(Index));

  Options := TSearchOptions.Default;
  Options.Top := 2;
  Options.Skip := 1;
  Result := Search.Search('docs', 'shared', Options);
  Dext.Assertions.Should(Result.Total).Be(5);
  Dext.Assertions.Should(Length(Result.Hits)).Be(2);
end;

procedure TDextSearchTests.Memory_RebuildRestoresPostings;
var
  Search: IDextSearch;
  Result: TSearchResult;
begin
  Search := TMemorySearchEngine.Create;
  Search.Index.Index('docs', '1', 'rebuild me please');
  Search.Index.Rebuild('docs');
  Result := Search.Search('docs', 'rebuild');
  Dext.Assertions.Should(Result.Total).Be(1);
  Dext.Assertions.Should(Result.Hits[0].DocumentId).Be('1');
end;

procedure DeleteSqliteSidecar(const ADbPath: string);
begin
  try
    if TFile.Exists(ADbPath) then
      TFile.Delete(ADbPath);
    if TFile.Exists(ADbPath + '-wal') then
      TFile.Delete(ADbPath + '-wal');
    if TFile.Exists(ADbPath + '-shm') then
      TFile.Delete(ADbPath + '-shm');
  except
    // Best-effort cleanup; locked files must not fail the assertion.
  end;
end;

function NewTempSqlitePath(const APrefix: string): string;
var
  Guid: TGUID;
begin
  CreateGUID(Guid);
  Result := TPath.Combine(TPath.GetTempPath,
    APrefix + GUIDToString(Guid).Replace('{', '').Replace('}', '') + '.db');
end;

procedure TDextSearchTests.SqliteFts5_IndexesAndFindsByAndQuery;
var
  DbPath: string;
  Search: IDextSearch;
  Result: TSearchResult;
begin
  DbPath := NewTempSqlitePath('dext-fts5-');
  Search := TSqliteFts5SearchEngine.Create(DbPath);
  try
    Search.Index.Index('docs', '1', 'Delphi web framework with DataAPI');
    Search.Index.Index('docs', '2', 'Flutter-like navigator for VCL');
    Search.Index.Index('docs', '3', 'DataAPI and OData filters');

    Result := Search.Search('docs', 'dataapi');
    Dext.Assertions.Should(Result.Total).Be(2);

    Result := Search.Search('docs', 'dataapi odata');
    Dext.Assertions.Should(Result.Total).Be(1);
    Dext.Assertions.Should(Result.Hits[0].DocumentId).Be('3');
  finally
    Search := nil;
    DeleteSqliteSidecar(DbPath);
  end;
end;

procedure TDextSearchTests.SqliteFts5_RemoveAndRebuild;
var
  DbPath: string;
  Search: IDextSearch;
  Result: TSearchResult;
begin
  DbPath := NewTempSqlitePath('dext-fts5-rb-');
  Search := TSqliteFts5SearchEngine.Create(DbPath);
  try
    Search.Index.Index('docs', '1', 'alpha beta gamma');
    Search.Index.Index('docs', '2', 'alpha only');
    Search.Index.Remove('docs', '2');
    Result := Search.Search('docs', 'alpha');
    Dext.Assertions.Should(Result.Total).Be(1);
    Dext.Assertions.Should(Result.Hits[0].DocumentId).Be('1');

    Search.Index.Rebuild('docs');
    Result := Search.Search('docs', 'gamma');
    Dext.Assertions.Should(Result.Total).Be(1);
  finally
    Search := nil;
    DeleteSqliteSidecar(DbPath);
  end;
end;

procedure TDextSearchTests.BuildFts5Match_JoinsTokensWithAnd;
begin
  Dext.Assertions.Should(TDextSearchText.BuildFts5Match('DataAPI OData')).Be('dataapi AND odata');
  Dext.Assertions.Should(TDextSearchText.BuildFts5Match('')).Be('');
end;

end.
