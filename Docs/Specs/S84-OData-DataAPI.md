# S84: OData on DataAPI

**Status:** Draft  
**Depends on:** DataAPI, expression AST, S04  
**Wave:** E  
**See also:** [EVOLUTION_2026.md](../roadmap/EVOLUTION_2026.md)

## Goal

Expose OData query conventions on top of the existing DataAPI / expression engine — before any GraphQL investment.

## Scope

- `$filter`, `$select`, `$expand`, `$orderby`, `$top`, `$skip`, `$count`
- Map onto current AST / Smart Properties / URL filter pipeline
- OpenAPI annotations for OData query options
- Compatibility mode with existing `age_gt=` style filters

## Non-goals

- Full OData protocol protocol-everything (batch, CSDL completeness in MVP)
- GraphQL (separate, demand-driven)

## Acceptance

- [ ] `[DataApi]` entity queryable with `$filter` and `$expand` against PostgreSQL sample
- [ ] Documented migration path from legacy querystring filters
