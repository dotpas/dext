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
{  Created: 2026-12-12                                                      }
{                                                                           }
{  S82 — DataAPI ?q= wiring onto IDextSearch.                               }
{                                                                           }
{***************************************************************************}
unit Dext.Web.DataApi.Search;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  Dext.Search.Core;

type
  /// <summary>Helpers that connect DataAPI list queries to <see cref="IDextSearch"/>.</summary>
  TDataApiQuerySearch = class
  public
    /// <summary>Runs <c>?q=</c> against <paramref name="ACollection"/> and returns hit document ids.</summary>
    class function SearchDocumentIds(const ASearch: IDextSearch;
      const ACollection, AQuery: string): TArray<string>; static;
    /// <summary>True when <paramref name="ADocumentId"/> appears in <paramref name="AIds"/>.</summary>
    class function IdInSet(const ADocumentId: string; const AIds: TArray<string>): Boolean; static;
    /// <summary>Minimal JSON array of hits for search-only responses.</summary>
    class function HitsToJson(const AResult: TSearchResult): string; static;
    /// <summary>Default collection name for an entity class (ClassName without leading T).</summary>
    class function CollectionForEntity(AEntityClass: TClass): string; static;
  end;

implementation

class function TDataApiQuerySearch.CollectionForEntity(AEntityClass: TClass): string;
begin
  if AEntityClass = nil then
    Exit('entities');
  Result := AEntityClass.ClassName;
  if (Length(Result) > 1) and (Result[1] = 'T') then
    Result := Copy(Result, 2, MaxInt);
end;

class function TDataApiQuerySearch.SearchDocumentIds(const ASearch: IDextSearch;
  const ACollection, AQuery: string): TArray<string>;
var
  SearchResult: TSearchResult;
  i: Integer;
begin
  SetLength(Result, 0);
  if (ASearch = nil) or (Trim(AQuery) = '') then
    Exit;
  SearchResult := ASearch.Search(ACollection, AQuery);
  SetLength(Result, Length(SearchResult.Hits));
  for i := 0 to High(SearchResult.Hits) do
    Result[i] := SearchResult.Hits[i].DocumentId;
end;

class function TDataApiQuerySearch.IdInSet(const ADocumentId: string;
  const AIds: TArray<string>): Boolean;
var
  Id: string;
begin
  Result := False;
  for Id in AIds do
    if SameText(Id, ADocumentId) then
      Exit(True);
end;

class function TDataApiQuerySearch.HitsToJson(const AResult: TSearchResult): string;
var
  i: Integer;
  Parts: TArray<string>;
begin
  SetLength(Parts, Length(AResult.Hits));
  for i := 0 to High(AResult.Hits) do
    Parts[i] := Format('{"id":"%s","score":%g}',
      [StringReplace(AResult.Hits[i].DocumentId, '"', '\"', [rfReplaceAll]),
       AResult.Hits[i].Score]);
  Result := '[' + string.Join(',', Parts) + ']';
end;

end.
