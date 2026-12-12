# Dext.Search

Busca full-text unificada. O fallback em memória está sempre disponível; o primeiro sidecar persistente é **SQLite FTS5** local. Cloud/Atlas PG e outros dialetos ficam adiados.

```pascal
uses Dext.Search;

Services.AddDextSearch; // spAuto → fallback em memória

// Sidecar FTS5 local (arquivo em disco):
Services.AddDextSearchSqlite('data\search.db');
// ou: AddDextSearch(Services, spSqliteFts5, 'data\search.db');

var Search: IDextSearch := ...;
Search.Index.Index('articles', '42', 'Delphi DataAPI and OData filters');

var Result := Search.Search('articles', 'dataapi odata');
// Result.Hits[0].DocumentId = '42'
```

| Provider | Status |
|----------|--------|
| `spMemory` / `spAuto` | Índice invertido, query AND |
| `spSqliteFts5` | Sidecar SQLite FTS5 local (FireDAC) |
| PG / SQL Server / MySQL | Adiado |

A mesma API `IDextSearch` / `IDextSearchIndex` vale para todos os providers.

Ver [S82](../../Specs/S82-Dext-Search.md).
