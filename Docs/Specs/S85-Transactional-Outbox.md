# S85: Transactional Outbox / Inbox & Idempotency

**Status:** Draft  
**Depends on:** ORM transactions, S33 (Jobs), Redis/queues (S13 / S53)  
**Wave:** B  
**See also:** [EVOLUTION_2026.md](../roadmap/EVOLUTION_2026.md)

## Goal

Reliable integration messaging for Delphi microservices: persist domain events in the same DB transaction as business writes, then relay asynchronously. Pair with HTTP Idempotency-Key for finance/ERP POSTs.

## Scope

- Outbox table/store + `SaveChanges` hook / interceptor
- Relay worker (in-process hosted service or S33 job) → Redis/SQS/MQTT/Rabbit
- Inbox for consumer deduplication
- Middleware: `Idempotency-Key` header → store (Redis or SQL) → replay safe response
- Telemetry: outbox lag, relay failures

## Non-goals

- Full CDC/Debezium replacement
- Temporal-complete workflow engine (see later saga notes in EVOLUTION doc)

## Acceptance

- [ ] Order create + `OrderCreated` event commit atomically; relay delivers once
- [ ] Duplicate POST with same Idempotency-Key returns first response without double side effects
