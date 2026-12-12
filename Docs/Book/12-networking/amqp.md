# AMQP queue provider

RabbitMQ-shaped queue provider that implements `IDextQueueProvider`. The unit path is memory-backed; live broker wiring stays operator-gated.

```pascal
uses Dext.Cloud.Queue.Amqp;

Cfg := TDextAmqpConfig.Local;           // localhost:5672, guest/guest, vhost /
// or TDextAmqpConfig.Default

Queue := TAmqpQueueProvider.Create(Cfg);
Queue.SendAsync('orders', '{"id":1}').Await;
Msgs := Queue.ReceiveAsync('orders', 1, 0).Await;
Queue.DeleteAsync('orders', Msgs[0].ReceiptHandle).Await;
```

`TDextAmqpConfig` fields: `Host`, `Port`, `VirtualHost`, `Username`, `Password`. Register the provider as `IDextQueueProvider` in DI when you want AMQP instead of SQS / Service Bus / memory under `AddDextCloud`.
