# Provider de fila AMQP

Provider no formato RabbitMQ que implementa `IDextQueueProvider`. O caminho de unit é memory-backed; wiring de broker live continua operator-gated.

```pascal
uses Dext.Cloud.Queue.Amqp;

Cfg := TDextAmqpConfig.Local;           // localhost:5672, guest/guest, vhost /
// ou TDextAmqpConfig.Default

Queue := TAmqpQueueProvider.Create(Cfg);
Queue.SendAsync('orders', '{"id":1}').Await;
Msgs := Queue.ReceiveAsync('orders', 1, 0).Await;
Queue.DeleteAsync('orders', Msgs[0].ReceiptHandle).Await;
```

Campos de `TDextAmqpConfig`: `Host`, `Port`, `VirtualHost`, `Username`, `Password`. Registre o provider como `IDextQueueProvider` no DI quando quiser AMQP no lugar de SQS / Service Bus / memória sob `AddDextCloud`.
