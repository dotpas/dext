# Armazenamento de Objetos na Nuvem (S53)

O Dext expõe uma API neutra de object storage (`IDextStorageProvider`) com implementação S3-compatível (AWS S3, MinIO, DigitalOcean Spaces, Linode Objects, Cloudflare R2, OCI). As requisições são assinadas com **AWS Signature Version 4** nativo e enviadas via `TRestClient`.

## Import

```pascal
uses
  Dext.Cloud;  // contratos, provider S3, helpers de DI
```

Pacote: **Dext.Net.Core** (units em `Sources/Cloud`).

## Configuração

```pascal
var
  Config: TDextS3Config;
begin
  Config := TDextS3Config.ForAws(AccessKey, SecretKey, 'sa-east-1');
  // MinIO path-style:
  // Config := TDextS3Config.ForMinIO(AccessKey, SecretKey, 'localhost:9000', False);
end;
```

| Campo | Significado |
|-------|-------------|
| `AccessKey` / `SecretKey` | Credenciais |
| `Region` | ex.: `us-east-1` |
| `Endpoint` | Host sem scheme (ou URL; o scheme é removido) |
| `UsePathStyle` | `True` para estilo MinIO/Spaces `/bucket/key` |
| `UseSSL` | HTTPS quando `True` |

## Injeção de dependência

```pascal
Services.UseS3(AccessKey, SecretKey, 'sa-east-1');
// ou
Services.UseMinIO(AccessKey, SecretKey, 'localhost:9000');
// ou
Services.AddS3Storage(
  procedure(var Config: TDextS3Config)
  begin
    Config := TDextS3Config.ForAws(AccessKey, SecretKey, 'sa-east-1');
  end);
```

Resolva `IDextStorageProvider` e use:

```pascal
Storage.UploadAsync('notas', '2026/nfe-1.xml', Stream, 'application/xml').Await;
Storage.DownloadAsync('notas', '2026/nfe-1.xml', OutStream).Await;
Storage.DeleteAsync('notas', '2026/nfe-1.xml').Await;
Objects := Storage.ListObjectsAsync('notas', '2026/').Await;
Url := Storage.GetPresignedUrl('notas', '2026/nfe-1.xml', 15);
```

A superfície async é o `TAsyncBuilder<T>` do Dext (`Await`, `Start`, `ThenBy`).

## Capacidades

- Upload (PUT), Download (GET), Delete, ListObjectsV2, URL pré-assinada GET
- Endereçamento path-style e virtual-hosted
- Cabeçalho Authorization SigV4 + presign por query string
- Multipart transparente quando o tamanho seekable ≥ `MultipartThresholdBytes` (padrão 8 MiB)
- Azure Blob via `UseAzureBlob` / `AddAzureBlobStorage` (Shared Key + SAS)
- Uploads grandes no Azure via Put Block / Put Block List (mesmos limiares)

```pascal
Services.UseAzureBlob('myaccount', 'accountKeyBase64');
```

## Filas (SQS / Service Bus)

```pascal
Services.UseSqs(AccessKey, SecretKey, 'sa-east-1');
// ou
Services.UseServiceBus('mybus.servicebus.windows.net', 'RootManageSharedAccessKey', Key);

Queue.SendAsync(QueueUrlOrEntity, '{"orderId":1}').Await;
Messages := Queue.ReceiveAsync(QueueUrlOrEntity, 10, 20).Await;
Queue.DeleteAsync(QueueUrlOrEntity, Messages[0].ReceiptHandle).Await;
```

## E-mail (SES / SendGrid)

```pascal
Services.UseSes(AccessKey, SecretKey, 'sa-east-1');
// ou
Services.UseSendGrid(ApiKey);

Msg.FromAddress := 'noreply@example.com';
Msg.ToAddresses := ['user@example.com'];
Msg.Subject := 'Olá';
Msg.TextBody := 'E-mail nativo Dext.Cloud';
Email.SendAsync(Msg).Await;
```

## Document DB (Cosmos)

```pascal
Services.UseCosmosDb('myaccount', MasterKey);

Item.Id := 'order-1';
Item.PartitionKey := 'tenant-a';
Item.Json := '{"id":"order-1","total":42}';
Docs.UpsertAsync('appdb', 'orders', Item).Await;
```

Entra ID para APIs continua em `UseEntraIdAuthentication` no pipeline web (S06).

## Ainda aberto

- Mongo Atlas wire (S81)
- Testes de integração com container (MinIO / Azurite / LocalStack)

## Spec

[S53 — Cloud Object Storage](../../Specs/S53-Storage-ObjectStorage.md)
