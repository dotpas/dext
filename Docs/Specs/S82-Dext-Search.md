# S82: Dext.Search — Unified Full-Text (and later Hybrid)

**Status:** Implementing (memory + SQLite FTS5 sidecar)  
**Depends on:** Core DI / Collections; FireDAC SQLite for FTS5; later ORM dialects, S81, S79 (RAG)  
**Wave:** C  
**See also:** [EVOLUTION_2026.md](../roadmap/EVOLUTION_2026.md)

## Goal

One search API for all Dext apps. Native FTS providers per capable database; **mandatory fallback** when the dialect cannot.

## Scope (shipped)

- `IDextSearch` / `IDextSearchIndex`
- In-memory inverted index (`TMemorySearchEngine`, `spMemory` / `spAuto`)
- Local SQLite FTS5 sidecar (`TSqliteFts5SearchEngine`, `spSqliteFts5` / `AddDextSearchSqlite`)
- `[Searchable]` / `[SearchField]` attributes
- `AddDextSearch` DI + shared `TDextSearchText` (tokenize / FTS5 MATCH / snippets)
- AND tokenization query + Top/Skip

## Deferred

- PostgreSQL tsvector / SQL Server / MySQL FULLTEXT providers
- Atlas / cloud PG wiring
- `SearchMode: FullText | Vector | Hybrid`
- DataAPI `?q=` integration
- Attribute-driven entity indexing

## Non-goals

- `LIKE '%term%'` as “full text”
- Exposing dialect SQL in the public API

## Acceptance

- [x] Same `IDextSearch` API indexes and searches via memory fallback
- [x] Same API indexes and searches via local SQLite FTS5 sidecar
- [ ] Same app code searches on PostgreSQL natively and on Firebird via FTS5 fallback
- [ ] DataAPI/`?q=` optional integration documented
