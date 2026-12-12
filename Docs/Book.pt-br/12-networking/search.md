# Dext.Search

Busca full-text unificada. O MVP entrega o fallback obrigatório em memória; providers por dialeto e SQLite FTS5 vêm depois.

```pascal
uses Dext.Search;

Services.AddDextSearch; // spAuto → fallback em memória hoje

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
| `spMemory` / `spAuto` | Índice invertido, query AND |
| `spSqliteFts5` | Reservado |
| PG / SQL Server / MySQL | Adiado |

Ver [S82](../../Specs/S82-Dext-Search.md).
