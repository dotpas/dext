# S81: Dext.Mongo — Document API & Atlas

**Status:** Draft  
**Depends on:** JSON/BSON stack, DI, S32 (resilience), S53 backlog note  
**Wave:** B (MVP), C (aggregation)  
**See also:** [EVOLUTION_2026.md](../roadmap/EVOLUTION_2026.md)

## Goal

Official MongoDB/Atlas support with a **document-oriented** API (C# MongoDB.Driver mental model), not as an 8th SQL ORM dialect.

## Scope

- `AddMongo(connectionString)` — Atlas `mongodb+srv` first-class
- `IMongoCollection<T>`: Find / InsertOne / UpdateOne / Delete / ToList
- POCO/record mapping + `[BsonId]` / `[BsonElement]`
- Telemetry spans (`db.system=mongodb`); resilience pipeline hooks
- CLI template `dext new mongo-api`
- FireDAC Mongo (`DEXT_ENABLE_DB_MONGODB`) documented as secondary compat path

## Non-goals

- SQL FluentQuery / Code-First migrations parity for documents
- Making FireDAC the public DX

## Phases

1. MVP CRUD + Find + Atlas string  
2. Aggregation, indexes, bulk  
3. Change streams; Atlas Vector Search via S82  

## Acceptance

- [ ] Sample talks to Atlas free tier with connection string only
- [ ] API surface readable to a C# Mongo developer in minutes
