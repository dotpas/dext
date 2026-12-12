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

end.
