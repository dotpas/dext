{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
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
