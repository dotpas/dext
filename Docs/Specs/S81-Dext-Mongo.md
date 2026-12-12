# S81: Dext.Mongo — Document API & Atlas

**Status:** Implementing (MVP)  
**Depends on:** JSON stack, DI, S32 (resilience)  
**Wave:** B (MVP), C (aggregation)  
**See also:** [cloud-roadmap.md](../roadmap/cloud-roadmap.md)

## Goal

Official MongoDB/Atlas support with a **document-oriented** API (C# MongoDB.Driver mental model), not as an 8th SQL ORM dialect.

## Scope

- `AddMongo(connectionString)` — Atlas `mongodb+srv` validated — done (in-memory store by default)
- `IMongoCollection`: Find / InsertOne / UpdateOne / Delete / Count — done
- POCO mapping + `[BsonId]` / `[BsonElement]` / `[BsonIgnore]` — done (`TMongoMapper`, `TMongoCollectionOf<T>`)
- Telemetry spans (`db.system=mongodb`) — done
- CLI template `dext new mongo-api` — local MVP (AddMongo memory path)
- Aggregation / bulk / indexes (memory): `$match`/`$project`/`$group`/`$sort`/`$skip`/`$limit`/`$count`, `InsertMany`, `CreateIndex` — done
- FireDAC Mongo (`DEXT_ENABLE_DB_MONGODB`) — secondary compat path (unchanged)
- Native wire protocol (BSON + OP_MSG, mock + TCP transports via `IMongoDocumentStore`) — done (unit/mocked); live Atlas TLS/SCRAM round-trip — pending (Ignore / Cesar-gated)
- C# driver–style Builders + fluent Find/Update/Delete on Smart Properties / expressions — done on `feature/mongo-csharp-dsl` (memory + wire mock); live Atlas Ignore

## Non-goals

- SQL FluentQuery / Code-First migrations parity for documents
- Making FireDAC the public DX

## Acceptance

- [x] API surface readable to a C# Mongo developer in minutes
- [x] `mongodb+srv` connection strings parse; CRUD/Find covered by in-memory store tests
- [x] Typed `TMongoBuilders<T>` Filter/Projection/Update/Sort + fluent Find over memory/wire mock
- [ ] Sample talks to Atlas free tier with connection string only (needs wire/transport)

## Units

| Unit | Role |
|------|------|
| `Dext.Mongo.Attributes` | `[BsonId]`, `[BsonElement]`, `[BsonIgnore]` |
| `Dext.Mongo.Client` | Client/database/collection + mapper |
| `Dext.Mongo.Filter` | Shared filter matcher + `$set` patch normalizer |
| `Dext.Mongo.Builders` | C# Builders DSL, expression→JSON, fluent Find |
| `Dext.Mongo.Aggregate` | Pipeline runner for memory store |
| `Dext.Mongo.Memory` | In-memory `IMongoDocumentStore` (+ indexes/bulk/agg) |
| `Dext.Mongo.Bson` | Minimal BSON codec for OP_MSG bodies |
| `Dext.Mongo.Wire` | OP_MSG framing, mock/TCP transport, `TWireMongoStore` |
| `Dext.Mongo.Extensions` | `AddMongo` / `AddMongoWire` / `AddMongoWireMock` DI |
| `Dext.Mongo` | Facade |
