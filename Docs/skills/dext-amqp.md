---
name: dext-amqp
description: Use the RabbitMQ-shaped AMQP queue provider (IDextQueueProvider) with memory-backed unit path. Use when wiring queues instead of SQS/Service Bus under AddDextCloud.
---

# AMQP queue provider

RabbitMQ-shaped `IDextQueueProvider`. Unit path is memory-backed; live broker stays operator-gated.

```pascal
uses Dext.Cloud.Queue.Amqp;

Cfg := TDextAmqpConfig.Local; // localhost:5672, guest/guest, vhost /
// or TDextAmqpConfig.Default

Queue := TAmqpQueueProvider.Create(Cfg);
Queue.SendAsync('orders', '{"id":1}').Await;
Msgs := Queue.ReceiveAsync('orders', 1, 0).Await;
Queue.DeleteAsync('orders', Msgs[0].ReceiptHandle).Await;
```

`TDextAmqpConfig`: `Host`, `Port`, `VirtualHost`, `Username`, `Password`.

Register as `IDextQueueProvider` in DI when you want AMQP instead of SQS / Service Bus / memory under `AddDextCloud` (skill `dext-cloud`).

## Rules

- Async API is `TAsyncBuilder<T>` — `.Await` / `.Start`, not raw `ITask`.
- Do not invent a separate send API; stay on `IDextQueueProvider`.

## Refs

- Book `12-networking/amqp.md`
- Skill `dext-cloud`
