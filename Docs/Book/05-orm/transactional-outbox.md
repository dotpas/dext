# Transactional Outbox (S85)

Persist domain events in the **same database transaction** as your business write, then relay them asynchronously. That way an order row and an `OrderCreated` event either both commit or neither does.

## Setup

1. Map `TOutboxMessage` (table `dext_outbox`) — create the table via migration or DDL.
2. Register `TOutboxInterceptor` on the `DbContext` so a successful `SaveChanges` pulses waiting relays.
3. Enqueue before `SaveChanges`.

```pascal
uses
  Dext.Entity; // TOutbox, TOutboxMessage, TOutboxInterceptor, TOutboxRelayService

// Once at context construction:
Db.AddInterceptor(TOutboxInterceptor.Create);

// Same transaction as the domain write:
Db.Orders.Add(Order);
TOutbox.Enqueue(Db, 'OrderCreated', '{"id":1}');
Db.SaveChanges;
```

## Relay

Call `TOutbox.ProcessPending` from a hosted service or job. The default publisher writes a DiagnosticSource event (`Outbox.Published`); plug in Redis/SQS/MQTT by implementing `IOutboxPublisher`.

```pascal
Services.AddHostedService(
  function: IHostedService
  begin
    Result := TOutboxRelayService.Create(
      function: TDbContext
      begin
        Result := TAppDbContext.Create(...);
      end,
      MyRedisPublisher);
  end);
```

Or process on demand:

```pascal
Published := TOutbox.ProcessPending(Db, Publisher);
```

Statuses: `OutboxPending` → `OutboxPublished` (or `OutboxFailed` after 5 attempts).

## Lag metrics

`TOutbox.ProcessPending` records gauges `outbox.pending.count` and `outbox.lag.max_ms`, histogram `outbox.lag.ms` per published row, and DiagnosticSource `Outbox.Lag`. For health checks without publishing:

```pascal
Lag := TOutbox.MeasureLag(Db);
// Lag.PendingCount, Lag.MaxLagMs, Lag.OldestCreatedAt
```

## Inbox (consumer dedup)

On the consumer, claim each outbox `MessageId` once per named handler. Map `TInboxMessage` (`dext_inbox`) and call `TryAccept` before side effects:

```pascal
if not TInbox.TryAccept(Db, Msg.MessageId, 'OrderProjector', Msg.EventType) then
  Exit; // already processed
// apply projection...
Db.SaveChanges;
```

Different consumers may both accept the same `MessageId`; the same consumer cannot.

## HTTP Idempotency-Key

Pair the outbox with request-level idempotency for finance/ERP POSTs:

```pascal
App.UseIdempotency;
// or
App.UseIdempotency(
  procedure(var B: TIdempotencyBuilder)
  begin
    B.Store(RedisStore).DurationSeconds(86400);
  end);
```

When the client repeats `Idempotency-Key` on POST/PUT/PATCH, the middleware replays the first successful response and skips double side effects.
