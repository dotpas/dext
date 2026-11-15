# Outbox Transacional (S85)

Persista eventos de domínio na **mesma transação** da escrita de negócio e retransmita de forma assíncrona. Assim a linha do pedido e o evento `OrderCreated` ou entram juntos, ou nenhum dos dois entra.

## Setup

1. Mapeie `TOutboxMessage` (tabela `dext_outbox`) — crie a tabela via migration ou DDL.
2. Registre `TOutboxInterceptor` no `DbContext` para que um `SaveChanges` bem-sucedido acorde os relays.
3. Faça o enqueue **antes** do `SaveChanges`.

```pascal
uses
  Dext.Entity; // TOutbox, TOutboxMessage, TOutboxInterceptor, TOutboxRelayService

Db.AddInterceptor(TOutboxInterceptor.Create);

Db.Orders.Add(Order);
TOutbox.Enqueue(Db, 'OrderCreated', '{"id":1}');
Db.SaveChanges;
```

## Relay

Chame `TOutbox.ProcessPending` a partir de um hosted service ou job. O publisher padrão emite um evento DiagnosticSource (`Outbox.Published`); para Redis/SQS/MQTT implemente `IOutboxPublisher`.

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

Ou sob demanda:

```pascal
Published := TOutbox.ProcessPending(Db, Publisher);
```

Status: `OutboxPending` → `OutboxPublished` (ou `OutboxFailed` após 5 tentativas).

## Idempotency-Key HTTP

Combine o outbox com idempotência no request para POSTs de financeiro/ERP:

```pascal
App.UseIdempotency;
// ou
App.UseIdempotency(
  procedure(var B: TIdempotencyBuilder)
  begin
    B.Store(RedisStore).DurationSeconds(86400);
  end);
```

Quando o cliente repetir o mesmo `Idempotency-Key` em POST/PUT/PATCH, o middleware devolve a primeira resposta bem-sucedida e evita efeitos colaterais duplicados.
