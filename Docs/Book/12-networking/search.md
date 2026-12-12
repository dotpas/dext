# Dext.Search

Unified full-text search. Memory fallback is always available; local **SQLite FTS5** is the first persistent sidecar. Cloud/Atlas PG and other dialect providers stay deferred.

```pascal
uses Dext.Search;

Services.AddDextSearch; // spAuto → memory fallback

// Local FTS5 sidecar (file on disk):
Services.AddDextSearchSqlite('data\search.db');
// or: AddDextSearch(Services, spSqliteFts5, 'data\search.db');

var Search: IDextSearch := ...;
Search.Index.Index('articles', '42', 'Delphi DataAPI and OData filters');

var Result := Search.Search('articles', 'dataapi odata');
// Result.Hits[0].DocumentId = '42'
```

```pascal
[Searchable('products')]
TProduct = class
  [SearchField(2.0)]
  property Name: string ...;
end;
```

| Provider | Status |
|----------|--------|
| `spMemory` / `spAuto` | Inverted index AND query |
| `spSqliteFts5` | Local SQLite FTS5 sidecar (FireDAC) |
| PG / SQL Server / MySQL | Deferred |

Same `IDextSearch` / `IDextSearchIndex` API for every provider. Queries are AND-tokenized (no dialect SQL in the public surface).

See [S82](../../Specs/S82-Dext-Search.md).
