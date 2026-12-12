---
name: dext-search
description: Unified Dext.Search (S82) — IDextSearch, memory FTS fallback, and local SQLite FTS5 sidecar.
---

# Dext.Search (S82)

Use when the user wants full-text index/search with one API across providers.

## Register

```pascal
uses Dext.Search;

Services.AddDextSearch;                              // memory (spAuto)
Services.AddDextSearchSqlite('AppData\search.db');   // local FTS5 sidecar
```

## Index and search

```pascal
Search.Index.Index('docs', '1', 'Delphi DataAPI');
var R := Search.Search('docs', 'dataapi');
// R.Hits[].DocumentId / Score / Snippet; R.Total; Top/Skip via TSearchOptions
```

## Providers

| Id | Class | Notes |
|----|-------|-------|
| `spMemory` / `spAuto` | `TMemorySearchEngine` | Always available; tests / no disk |
| `spSqliteFts5` | `TSqliteFts5SearchEngine` | Local SQLite file via FireDAC; needs path |
| PG / SQL Server / MySQL | — | Deferred (not Atlas/cloud in this pass) |

Do **not** expose dialect SQL in app code. AND tokenization is shared (`TDextSearchText`).

Book: `Docs/Book/12-networking/search.md`.
