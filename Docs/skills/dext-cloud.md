---
name: dext-cloud
description: Use Dext.Cloud storage, queues, and email (IDextStorageProvider, IDextQueueProvider, IDextEmailProvider, UseS3, UseMinIO, UseAzureBlob, UseSqs, UseServiceBus, UseSes, SigV4).
---

# Dext.Cloud — Object Storage (S53)

## Import

```pascal
uses Dext.Cloud;
```

## Register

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
- Credentials never in source — Options / UserSecrets / env.
- Multipart: seekable uploads ≥ `MultipartThresholdBytes` (default 8 MiB) use Create/UploadPart/Complete.
- Azure Blob: `Services.UseAzureBlob(Account, Key)` or `AddAzureBlobStorage` / `ForAzurite`.
- SQS: `Services.UseSqs(AccessKey, SecretKey, Region)` → `IDextQueueProvider`.
- Service Bus: `Services.UseServiceBus(NamespaceHost, KeyName, Key)`.
- SES: `Services.UseSes(AccessKey, SecretKey, Region)` → `IDextEmailProvider.SendAsync`.

## Refs

- Spec S53, Book `12-networking/cloud-object-storage.md` (EN/PT)
