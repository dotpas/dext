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
  TMemorySearchEngine = Dext.Search.Core.TMemorySearchEngine;

  TSearchServiceExtensions = Dext.Search.Extensions.TSearchServiceExtensions;

implementation

end.
