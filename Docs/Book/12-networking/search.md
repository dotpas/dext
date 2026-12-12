# Dext.Search

Unified full-text search. MVP ships the mandatory in-memory fallback; dialect providers and SQLite FTS5 come next.

```pascal
uses Dext.Search;

Services.AddDextSearch; // spAuto → memory fallback today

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
| `spSqliteFts5` | Reserved |
| PG / SQL Server / MySQL | Deferred |

See [S82](../../Specs/S82-Dext-Search.md).
