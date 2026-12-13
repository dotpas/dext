---
name: dext-cloud
description: Use AddDextCloud and Dext.Cloud providers — storage, queues, email, document DB (IDextStorageProvider, IDextQueueProvider, IDextEmailProvider, IDextDocumentDbProvider, UseS3, UseMinIO, UseAzureBlob, UseSqs, UseServiceBus, UseSes, UseSendGrid, UseCosmosDb, SigV4).
---

# Dext.Cloud — AddDextCloud + providers (S53)

## Import

```pascal
uses Dext.Cloud;
```

## AddDextCloud (preferred DI entry)

```pascal
// Local / unit path — in-memory doubles, no cloud account
TDextCloudServiceExtensions.AddDextCloud(Services);
TDextCloudServiceExtensions.AddDextCloud(Services, 'memory');

// Live profiles (credentials from env or options)
TDextCloudServiceExtensions.AddDextCloud(Services, 'minio');
TDextCloudServiceExtensions.AddDextCloud(Services, 'aws');
TDextCloudServiceExtensions.AddDextCloud(Services, 'azure');

TDextCloudServiceExtensions.AddDextCloud(Services,
  TDextCloudOptions.MinIO('key', 'secret', 'localhost:9000'));

Cloud := TDextServices.GetRequiredService<IDextCloud>(Provider);
Cloud.Storage.UploadAsync(...);
```

```bash
dext new cloud MyCloud
dext new cloud MyCloud --profile memory
```

Scaffolds `AddDextCloud` plus `GET /cloud/ping`. AMQP alternative queue: skill `dext-amqp`. FaaS: skill `dext-faas`.

## Register individual providers

```pascal
Services.UseS3(AccessKey, SecretKey, 'sa-east-1');
Services.UseMinIO(AccessKey, SecretKey, 'localhost:9000');
Services.AddS3Storage(
  procedure(var Config: TDextS3Config)
  begin
    Config := TDextS3Config.ForAws(AccessKey, SecretKey, 'eu-west-1');
    // Config.UsePathStyle := True; // Spaces / custom
  end);
```

## Use

```pascal
Storage.UploadAsync(Bucket, Key, Stream, ContentType).Await;
Storage.DownloadAsync(Bucket, Key, OutStream).Await;
Storage.DeleteAsync(Bucket, Key).Await;
Items := Storage.ListObjectsAsync(Bucket, Prefix).Await;
Url := Storage.GetPresignedUrl(Bucket, Key, ExpiryMinutes);
```

## Rules

- Async API is `TAsyncBuilder<T>` — call `.Await` or `.Start`, not raw `ITask`.
- Path-style for MinIO/Spaces; virtual-hosted for AWS (`ForAws`).
- Credentials never in source — Options / `IDextSecretStore` (CredMan) / UserSecrets / env. See skill `dext-secrets`.
- Multipart: seekable uploads ≥ `MultipartThresholdBytes` (default 8 MiB) use Create/UploadPart/Complete (S3) or Put Block / Put Block List (Azure).
- Azure Blob: `Services.UseAzureBlob(Account, Key)` or `AddAzureBlobStorage` / `ForAzurite`.
- SQS: `Services.UseSqs(AccessKey, SecretKey, Region)` → `IDextQueueProvider`.
- Service Bus: `Services.UseServiceBus(NamespaceHost, KeyName, Key)`.
- SES: `Services.UseSes(AccessKey, SecretKey, Region)` → `IDextEmailProvider.SendAsync`.
- SendGrid: `Services.UseSendGrid(ApiKey)`.
- Cosmos: `Services.UseCosmosDb(Account, MasterKey)` → `IDextDocumentDbProvider` Upsert/Get/Delete.
- Entra ID for HTTP APIs: `UseEntraIdAuthentication` (Web Auth / S06), not a Cloud unit.

## External / gated tests

Unit SigV4 / builder tests need no account. Live paths need emulators or subscriptions — see Book [`08-testing/external-cloud-resources.md`](../Book/08-testing/external-cloud-resources.md):

| Resource | Gate |
|----------|------|
| MinIO / LocalStack | S3 (and SQS/SES on LocalStack) container round-trip — suite TBD |
| Azurite | Azure Blob live — suite TBD |
| `DEXT_LAMBDA_ROLE_ARN` | S80 `deploy-function.ps1` smoke (not unit/RIE) |
| SendGrid API key | Live `SendAsync` |
| Cosmos account + key | Live document CRUD |
| Atlas `mongodb+srv` | Live Mongo after S81 wire (memory store tests are free) |

## Refs

- Spec S53, Book `12-networking/cloud-object-storage.md` (EN/PT)
- Book `08-testing/external-cloud-resources.md`
