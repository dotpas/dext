{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-11-15                                                      }
{                                                                           }
{  S82 — Facade for unified Dext.Search.                                    }
{                                                                           }
{***************************************************************************}
unit Dext.Search;

{$I Dext.inc}

interface

uses
  Dext.Search.Attributes,
  Dext.Search.Core,
  Dext.Search.Vector,
  Dext.Search.Sqlite,
  Dext.Search.Extensions;

type
  SearchableAttribute = Dext.Search.Attributes.SearchableAttribute;
  SearchFieldAttribute = Dext.Search.Attributes.SearchFieldAttribute;
  Searchable = Dext.Search.Attributes.Searchable;
  SearchField = Dext.Search.Attributes.SearchField;

  TDextSearchProvider = Dext.Search.Core.TDextSearchProvider;
  TSearchHit = Dext.Search.Core.TSearchHit;
  TSearchResult = Dext.Search.Core.TSearchResult;
  TSearchOptions = Dext.Search.Core.TSearchOptions;
  IDextSearchIndex = Dext.Search.Core.IDextSearchIndex;
  IDextSearch = Dext.Search.Core.IDextSearch;
  TDextSearchText = Dext.Search.Core.TDextSearchText;
  TMemorySearchEngine = Dext.Search.Core.TMemorySearchEngine;
  TSqliteFts5SearchEngine = Dext.Search.Sqlite.TSqliteFts5SearchEngine;

  TDextSearchMode = Dext.Search.Vector.TDextSearchMode;
  TVectorHit = Dext.Search.Vector.TVectorHit;
  IDextVectorStore = Dext.Search.Vector.IDextVectorStore;
  TMemoryVectorStore = Dext.Search.Vector.TMemoryVectorStore;

  TSearchServiceExtensions = Dext.Search.Extensions.TSearchServiceExtensions;

implementation

end.
