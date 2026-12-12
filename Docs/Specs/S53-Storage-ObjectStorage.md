# 📑 S53: Cloud Object Storage & Essential Services Specification

**Status:** 🟢 Delivered MVP (S3 + Azure + queues + email + Cosmos); container live tests still open  
**Owner:** Cesar Romero & Engineering Team  
**Reviewers:** Architecture Team, Community  
**Created:** 2026-07-08  
**Last Updated:** 2026-12-12  
**Dependencies:** S20 (Fluent REST & HTTP Engine)  
**Branch:** `feature/cloud-object-storage`  
**GitHub:** Fixes [#148](https://github.com/dotpas/dext/issues/148) — `IDextStorageProvider` + SigV4 S3-compatible client (AWS/MinIO), path-style and virtual-hosted, `UseS3` / `UseMinIO`

---

## 1. Goal

Establish a unified, high-performance, and asynchronous cloud storage interface 
(`IDextStorageProvider`) supporting **S3-Compatible Object Storage** (AWS S3, 
Oracle Cloud Infrastructure - OCI, MinIO, Cloudflare R2) and laying out the 
architecture for native Azure Blob Storage. 

Additionally, this spec maps the future cloud integrations backlog (Queues, 
Email, Document DBs) to serve as a guideline for enterprise contributions.

---

## 2. Technical Architecture: Storage Provider

To prevent vendor lock-in, Dext exposes a generic storage interface. 
Applications write code against the interface, and the concrete provider is 
configured at startup via dependency injection.

```
                  ┌──────────────────────┐
                  │ IDextStorageProvider │
                  └──────────────────────┘
                             ▲
              ┌──────────────┴──────────────┐
              │                             │
 ┌────────────────────────┐    ┌────────────────────────┐
 │ TDextS3StorageProvider │    │ TDextAzureBlobProvider │
 └────────────────────────┘    └────────────────────────┘
  (AWS, OCI, MinIO, R2)            (Azure Storage Accounts)
```

### 2.1 Unified Storage Interface

```pascal
type
  TDextStorageObject = record
    Key: string;
    Size: Int64;
    LastModified: TDateTime;
    ContentType: string;
  end;

  IDextStorageProvider = interface
    ['{F6253457-3B2D-4E90-95B7-1BE526EAF3D1}']
    function UploadAsync(
      const ABucket, AKey: string; 
      Stream: TStream;
      const AContentType: string = ''
    ): ITask<Boolean>;
    
    function DownloadAsync(
      const ABucket, AKey: string; 
      Stream: TStream
    ): ITask<Boolean>;
    
    function DeleteAsync(
      const ABucket, AKey: string
    ): ITask<Boolean>;
    
    function ListObjectsAsync(
      const ABucket: string; 
      const APrefix: string = ''
    ): ITask<TArray<TDextStorageObject>>;
    
    function GetPresignedUrl(
      const ABucket, AKey: string; 
      ExpiryMinutes: Integer
    ): string;
  end;
```

---

## 3. Phase 1: S3-Compatible Client (AWS, OCI, MinIO)

The S3 implementation must support:
1. **Path-Style vs Virtual-Hosted-Style addressing**:
   - *Path-Style*: `https://endpoint.com/bucket-name/key` (default for MinIO/OCI).
   - *Virtual-Hosted*: `https://bucket-name.endpoint.com/key` (default for AWS S3).
2. **Signature Version 4 (SigV4)**: Implementing AWS request signing protocol.

### Config Interface

```pascal
type
  TDextS3Config = record
    AccessKey: string;
    SecretKey: string;
    Region: string;
    Endpoint: string; // Custom endpoint (e.g. Oracle OCI, MinIO)
    UsePathStyle: Boolean;
  end;
```

---

## 4. Phase 2 & Enterprise Cloud Backlog

The following abstractions are planned for future waves:

### 4.1 Cloud Messaging (Queues)
* **Goal**: High-throughput message queuing.
* **Interface**: `IDextQueueProvider`
* **Implementations**:
  - `TDextServiceBusProvider` (Azure Service Bus)
  - `TDextSqsProvider` (AWS SQS)

### 4.2 Transactional Email
* **Goal**: SMTP-free transactional email delivery.
* **Interface**: `IDextEmailProvider`
* **Implementations**:
  - `TDextSendGridProvider` (SendGrid API)
  - `TDextSesProvider` (AWS SES API)

### 4.3 Managed Document DBs (NoSQL)
* **Goal**: Schema-less JSON/BSON document management.
* **Interface**: `IDextDocumentDbProvider`
* **Implementations**:
  - `TDextMongoAtlasProvider` (MongoDB Atlas wire protocol integration)
  - `TDextCosmosDbProvider` (Azure Cosmos DB NoSQL API)

---

## 5. Implementation status (2026-11-15)

### Delivered (MVP)
| Unit | Role |
|------|------|
| `Sources/Cloud/Dext.Cloud.Storage.pas` | `IDextStorageProvider`, `TDextS3Config`, exceptions |
| `Sources/Cloud/Dext.Cloud.Aws.SigV4.pas` | SigV4 sign + presign |
| `Sources/Cloud/Dext.Cloud.Storage.S3.pas` | S3-compatible provider |
| `Sources/Cloud/Dext.Cloud.Storage.Extensions.pas` | `AddS3Storage` / `UseS3` / `UseMinIO` on `TDextServices` |
| `Tests/Cloud/Dext.Cloud.SigV4.Tests.*` | SigV4 + config unit tests |

API note: async surface uses Dext `TAsyncBuilder<T>` (Await/Start/ThenBy), not `ITask<T>` from the original sketch.

```pascal
Services.UseS3(AccessKey, SecretKey, 'sa-east-1');
// or
Services.UseMinIO(AccessKey, SecretKey, 'localhost:9000');
// or
Services.AddS3Storage(
  procedure(var C: TDextS3Config)
  begin
    C := TDextS3Config.ForAws('AKIA…', 'secret', 'sa-east-1');
  end);

Storage.UploadAsync('bucket', 'path/file.pdf', Stream, 'application/pdf').Await;
```

### Done in this wave
- [x] Transparent S3 multipart (`MultipartThresholdBytes` / `MultipartPartSizeBytes`)
- [x] Azure Blob provider (`TDextAzureBlobProvider`, Shared Key, SAS, `UseAzureBlob`)
- [x] Azure Put Block / Put Block List for large uploads (same thresholds as S3)
- [x] Queue contract + AWS SQS (`IDextQueueProvider`, `TDextSqsQueueProvider`, `UseSqs`)
- [x] Transactional email + AWS SES (`IDextEmailProvider`, `TDextSesEmailProvider`, `UseSes`)
- [x] SendGrid email (`TDextSendGridEmailProvider`, `UseSendGrid`)
- [x] Azure Service Bus queue (`TDextServiceBusQueueProvider`, SAS, `UseServiceBus`)
- [x] Document DB contract + Cosmos NoSQL REST (`IDextDocumentDbProvider`, `UseCosmosDb`)
- [x] Entra ID JWT auth already shipped via `UseEntraIdAuthentication` (S06 / Web Auth)

### Still open
- [ ] MinIO / Azurite / LocalStack container integration tests
- [ ] Mongo Atlas wire (tracked under [S81](S81-Dext-Mongo.md))

Operator install / subscribe matrix (env vars and what is gated): [Book — External cloud resources](../Book/08-testing/external-cloud-resources.md).

## 6. Verification Plan

### Automated Tests
- [x] Unit tests validating AWS Signature V4 generator (`Tests/Cloud`).
- [ ] Local integration tests using MinIO container (see external-cloud-resources).
- [ ] Oracle Cloud OCI Object Storage compatibility tests.

### Manual Verification
- Benchmarking upload speeds of bulk files (fiscal PDFs/XMLs) comparing Dext 
  S3 client with default AWS Python/C# SDKs.
