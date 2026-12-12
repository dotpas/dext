# S85: Transactional Outbox / Inbox & Idempotency

**Status:** Local MVP complete (outbox + inbox + lag; bus adapters still external)  
**Depends on:** ORM transactions, S33 (Jobs), Redis/queues (S13 / S53)  
**Wave:** B  
**See also:** [EVOLUTION_2026.md](../roadmap/EVOLUTION_2026.md)

## Goal

Reliable integration messaging for Delphi microservices: persist domain events in the same DB transaction as business writes, then relay asynchronously. Pair with HTTP Idempotency-Key for finance/ERP POSTs.

## Scope

- Outbox table/store + `SaveChanges` hook / interceptor — done (`TOutboxMessage`, `TOutbox.Enqueue`, `TOutboxInterceptor`)
- Relay worker (in-process hosted service) — done (`TOutboxRelayService`, `TOutbox.ProcessPending`, `IOutboxPublisher`)
- Inbox for consumer deduplication — done (`TInboxMessage`, `TInbox.TryAccept` / `HasProcessed`, local `dext_inbox`)
- Middleware: `Idempotency-Key` header → store (memory/Redis via `ICacheStore`) → replay — done (`UseIdempotency`)
- Telemetry: DiagnosticSource `Outbox.Published` + span — done; lag metrics — done (`TOutbox.MeasureLag`, gauges `outbox.pending.count` / `outbox.lag.max_ms`, histogram `outbox.lag.ms`, DiagnosticSource `Outbox.Lag`)

## Non-goals

- Full CDC/Debezium replacement
- Temporal-complete workflow engine (see later saga notes in EVOLUTION doc)
- Built-in Redis/SQS/MQTT publishers (implement `IOutboxPublisher`)

## Acceptance

- [x] Order create + `OrderCreated` event commit atomically; relay delivers once (unit tests)
- [x] Duplicate POST with same Idempotency-Key returns first response without double side effects (middleware + store round-trip tests)
- [x] Inbox rejects duplicate `(MessageId, Consumer)` and allows distinct consumers (unit tests, local SQLite)
- [x] Outbox lag snapshot + metrics emitted on `ProcessPending` (unit tests)

## Units

| Area | Unit |
|------|------|
| Entity | `Dext.Entity.Outbox`, `Dext.Entity.Outbox.Relay` |
| Web | `Dext.Web.Middleware.Idempotency` |
| Facade | `Dext.Entity` / `Dext.Web` aliases + `UseIdempotency` |
