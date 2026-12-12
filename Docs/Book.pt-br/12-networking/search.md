# Dext.Search

Busca full-text unificada. Fallback em memória sempre disponível; **SQLite FTS5** local é o primeiro sidecar persistente. Há hooks SQL de dialeto para PostgreSQL / SQL Server / MySQL; providers live desses dialetos ficam atrás dos hooks.

```pascal
uses Dext.Search;

Services.AddDextSearch; // spAuto → fallback memória

// Sidecar FTS5 local (arquivo em disco):
Services.AddDextSearchSqlite('data\search.db');
// ou: AddDextSearch(Services, spSqliteFts5, 'data\search.db');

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
| `spSqliteFts5` | Sidecar SQLite FTS5 local (FireDAC) |
| PG / SQL Server / MySQL | Hooks DDL via `TDextFtsSql` (`CreateIndexSql`, …) — runtime depois |

A mesma API `IDextSearch` / `IDextSearchIndex` para todo provider. Queries são tokenizadas com AND (sem SQL de dialeto na superfície pública).

## DataAPI `?q=`

Com search registrado no DI, listas do DataAPI aceitam `?q=` e devolvem document ids ranqueados da coleção da entidade (`Dext.Web.DataApi.Search`).

```http
GET /api/products?q=widget sku
```

Ver [OData no DataAPI](../04-recursos-api/odata-dataapi.md) e [S82](../../Specs/S82-Dext-Search.md).
