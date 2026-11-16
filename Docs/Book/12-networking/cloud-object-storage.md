# Cloud Object Storage (S53)

Dext exposes a vendor-neutral object storage API (`IDextStorageProvider`) with an S3-compatible implementation (AWS S3, MinIO, DigitalOcean Spaces, Linode Objects, Cloudflare R2, OCI). Requests are signed with native **AWS Signature Version 4** and sent through `TRestClient`.

## Install / uses

```pascal
uses
  Dext.Cloud;  // contracts, S3 provider, DI helpers
```

Package: **Dext.Net.Core** (units under `Sources/Cloud`).

## Configuration

```pascal
var
  Config: TDextS3Config;
begin
  Config := TDextS3Config.ForAws(AccessKey, SecretKey, 'sa-east-1');
  // Path-style local MinIO:
  // Config := TDextS3Config.ForMinIO(AccessKey, SecretKey, 'localhost:9000', False);
end;
```

| Field | Meaning |
|-------|---------|
| `AccessKey` / `SecretKey` | Credentials |
| `Region` | e.g. `us-east-1` |
| `Endpoint` | Host without scheme (or full URL; scheme stripped) |
| `UsePathStyle` | `True` for MinIO/Spaces-style `/bucket/key` |
| `UseSSL` | HTTPS when `True` |

## Dependency injection

```pascal
Services.UseS3(AccessKey, SecretKey, 'sa-east-1');
// or
Services.UseMinIO(AccessKey, SecretKey, 'localhost:9000');
// or
Services.AddS3Storage(
  procedure(var Config: TDextS3Config)
  begin
    Config := TDextS3Config.ForAws(AccessKey, SecretKey, 'sa-east-1');
  end);
```

Resolve `IDextStorageProvider` from DI and call:

```pascal
Storage.UploadAsync('invoices', '2026/nfe-1.xml', Stream, 'application/xml').Await;
Storage.DownloadAsync('invoices', '2026/nfe-1.xml', OutStream).Await;
Storage.DeleteAsync('invoices', '2026/nfe-1.xml').Await;
Objects := Storage.ListObjectsAsync('invoices', '2026/').Await;
Url := Storage.GetPresignedUrl('invoices', '2026/nfe-1.xml', 15);
```

Async surface is Dext `TAsyncBuilder<T>` (`Await`, `Start`, `ThenBy`).

## Capabilities

- Upload (PUT), Download (GET), Delete, ListObjectsV2, Presigned GET URL
- Path-style and virtual-hosted addressing
- SigV4 Authorization header + query-string presign
- Transparent multipart upload when seekable size ≥ `MultipartThresholdBytes` (default 8 MiB)
- Azure Blob via `UseAzureBlob` / `AddAzureBlobStorage` (Shared Key + SAS presign)
- Azure large uploads via Put Block / Put Block List (same threshold defaults)

```pascal
Services.UseAzureBlob('myaccount', 'accountKeyBase64');
```

## Queues (SQS / Service Bus)

```pascal
Services.UseSqs(AccessKey, SecretKey, 'sa-east-1');
// or
Services.UseServiceBus('mybus.servicebus.windows.net', 'RootManageSharedAccessKey', Key);

Queue.SendAsync(QueueUrlOrEntity, '{"orderId":1}').Await;
Messages := Queue.ReceiveAsync(QueueUrlOrEntity, 10, 20).Await;
Queue.DeleteAsync(QueueUrlOrEntity, Messages[0].ReceiptHandle).Await;
```

## Email (SES / SendGrid)

```pascal
Services.UseSes(AccessKey, SecretKey, 'sa-east-1');
// or
Services.UseSendGrid(ApiKey);

Msg.FromAddress := 'noreply@example.com';
Msg.ToAddresses := ['user@example.com'];
Msg.Subject := 'Hello';
Msg.TextBody := 'Native Dext cloud mail';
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

Entra ID for APIs remains `UseEntraIdAuthentication` on the web pipeline (S06).

## Still open

- Mongo Atlas wire (S81)
- Container integration tests (MinIO / Azurite / LocalStack)

## Spec

[S53 — Cloud Object Storage](../../Specs/S53-Storage-ObjectStorage.md)
