# S82: Dext.Search — Unified Full-Text (and later Hybrid)

**Status:** Implementing (MVP sketch)  
**Depends on:** Core DI / Collections; later ORM dialects, S81, S79 (RAG)  
**Wave:** C  
**See also:** [EVOLUTION_2026.md](../roadmap/EVOLUTION_2026.md)

## Goal

One search API for all Dext apps. Native FTS providers per capable database; **mandatory fallback** when the dialect cannot.

## Scope (sketch / done)

- `IDextSearch` / `IDextSearchIndex` — done
- In-memory inverted index (`TMemorySearchEngine`, `spMemory` / `spAuto`) — done
- `[Searchable]` / `[SearchField]` attributes — done
- `AddDextSearch` DI — done
- AND tokenization query + Top/Skip — done

## Deferred

- SQLite FTS5 sidecar (`spSqliteFts5`)
- PostgreSQL tsvector / SQL Server / MySQL FULLTEXT providers
- `SearchMode: FullText | Vector | Hybrid`
- DataAPI `?q=` integration
- Attribute-driven entity indexing

## Non-goals

- `LIKE '%term%'` as “full text”
- Exposing dialect SQL in the public API

## Acceptance

- [x] Same `IDextSearch` API indexes and searches via memory fallback
- [ ] Same app code searches on PostgreSQL natively and on Firebird via FTS5 fallback
- [ ] DataAPI/`?q=` optional integration documented
