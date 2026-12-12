# S82: Dext.Search — Unified Full-Text (and later Hybrid)

**Status:** Draft  
**Depends on:** ORM dialects, S81 (Mongo text), S79 (RAG)  
**Wave:** C  
**See also:** [EVOLUTION_2026.md](../roadmap/EVOLUTION_2026.md)

## Goal

One search API for all Dext apps. Native FTS providers per capable database; **mandatory fallback** (SQLite FTS5 sidecar) when the dialect cannot.

## Public API (sketch)

```pascal
IDextSearch.Search<TEntity>(query, options): TSearchResult<TEntity>;
IDextSearchIndex.Index / Remove / Rebuild;
// Attributes: [Searchable], [SearchField(Boost := 2)]
```

`AddDextSearch` with `spAuto` + `Fallback := sfSqliteFts5` (or Meilisearch/Typesense/ES).

## Native providers

| Backend | Engine |
|---------|--------|
| PostgreSQL | tsvector / GIN |
| SQL Server | Full-Text |
| MySQL | FULLTEXT |
| SQLite | FTS5 |
| Mongo/Atlas | text → Atlas Search |
| Firebird / InterBase | fallback only |

## Later

`SearchMode: FullText | Vector | Hybrid` — same contract for RAG (pgvector / Atlas Vector).

## Non-goals

- `LIKE '%term%'` as “full text”
- Exposing dialect SQL in the public API

## Acceptance

- [ ] Same app code searches on PostgreSQL natively and on Firebird via FTS5 fallback
- [ ] DataAPI/`?q=` optional integration documented
