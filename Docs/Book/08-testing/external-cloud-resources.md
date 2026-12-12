# External cloud test resources

Unit tests for S53 / S80 / S81 run **without** cloud accounts. Live or container integration stays **gated** until you install a local emulator or subscribe to a provider.

This page lists what to install or subscribe to, which env vars unlock the gated path, and what is still missing as automated suites.

## What always runs (no account)

| Area | Project / tests | Needs |
|------|-----------------|-------|
| SigV4 + S3 config (`ForAws` / `ForMinIO`, path-style vs virtual-hosted) | `Tests/Cloud/Dext.Cloud.SigV4.Tests` | nothing |
| Azure Shared Key / SAS helpers, queue / email / Cosmos JSON + auth builders | `Tests/Cloud` Email & Queue fixtures | nothing |
| Lambda Runtime API loop + adapters (in-memory) | `feature/dext-lambda` unit tests | nothing |
| Mongo document API (in-memory store) | `feature/dext-mongo` unit tests | nothing |

## Local emulators (install yourself)

### MinIO (S3-compatible)

- **Install:** [MinIO](https://min.io/download) binary or Docker (`minio/minio server /data`).
- **Default:** `http://localhost:9000` (console often `:9001`). Create an access key / secret and a bucket.
- **Dext:** `Services.UseMinIO(AccessKey, SecretKey, 'localhost:9000')` — path-style endpoints.
- **Gated today:** no CI container suite yet. Planned as MinIO round-trip for Upload / Download / Delete / List / Presign (see [S53](../../Specs/S53-Storage-ObjectStorage.md)).
- **Suggested env (when tests land):** `DEXT_TEST_MINIO_ENDPOINT`, `DEXT_TEST_MINIO_ACCESS_KEY`, `DEXT_TEST_MINIO_SECRET_KEY`, `DEXT_TEST_MINIO_BUCKET`.

### Azurite (Azure Blob)

- **Install:** `npm install -g azurite` or Docker `mcr.microsoft.com/azure-storage/azurite`.
- **Default:** Blob endpoint `http://127.0.0.1:10000/devstoreaccount1` with well-known account `devstoreaccount1`.
- **Dext:** `TDextAzureBlobConfig.ForAzurite` / `AddAzureBlobStorage` / `UseAzureBlob`.
- **Gated today:** no Azurite container suite yet (Put Blob + Put Block List).
- **Suggested env:** `DEXT_TEST_AZURITE_BLOB` (endpoint), optional account/key overrides.

### LocalStack (AWS S3 / SQS / SES locally)

- **Install:** [LocalStack](https://docs.localstack.cloud/getting-started/installation/) (Docker Compose is typical).
- **Default:** `http://localhost:4566`. Enable services `s3`, `sqs`, `ses` as needed.
- **Dext:** point `TDextS3Config` / `UseSqs` / `UseSes` at the LocalStack endpoint with path-style + test credentials LocalStack accepts.
- **Gated today:** no LocalStack suite in CI. Useful for collaborators who already run LocalStack instead of MinIO + real SES.
- **Suggested env:** `DEXT_TEST_LOCALSTACK_ENDPOINT`, plus AWS-shaped key/secret/region vars.

## Paid / subscribed cloud (operator accounts)

### AWS Lambda execution role ARN (S80)

- **Subscribe / create:** AWS account; IAM role trusted by `lambda.amazonaws.com` with at least `AWSLambdaBasicExecutionRole`.
- **Env:** `DEXT_LAMBDA_ROLE_ARN=arn:aws:iam::ACCOUNT:role/ROLE_NAME` (or pass `-RoleArn` to `Scripts/lambda/deploy-function.ps1`).
- **Also needs:** AWS CLI on `PATH`, Linux64 `bootstrap` zip from `Samples/Cloud/Lambda.Hello`, region (default `us-east-1`).
- **Gated:** live Function URL smoke after `deploy-function.ps1`. Unit/RIE paths do **not** need a role.
- **Local without AWS:** Runtime Interface Emulator via `Scripts/lambda/run-rie.ps1`.

### SendGrid (transactional email)

- **Subscribe:** [SendGrid](https://sendgrid.com/) API key with Mail Send.
- **Dext:** `Services.UseSendGrid(ApiKey)`.
- **Gated:** live `SendAsync` against SendGrid. Builder/unit tests in `Tests/Cloud` do **not** call the network.
- **Suggested env:** `DEXT_TEST_SENDGRID_API_KEY`, `DEXT_TEST_SENDGRID_FROM`, `DEXT_TEST_SENDGRID_TO`.

### Azure Cosmos DB (NoSQL)

- **Subscribe:** Azure Cosmos DB account (NoSQL API) + master key; or Cosmos emulator.
- **Dext:** `Services.UseCosmosDb(AccountName, MasterKey)` → `IDextDocumentDbProvider`.
- **Gated:** live Upsert / Get / Delete. Auth/header unit tests run offline.
- **Suggested env:** `DEXT_TEST_COSMOS_ACCOUNT`, `DEXT_TEST_COSMOS_KEY`, `DEXT_TEST_COSMOS_DB`, `DEXT_TEST_COSMOS_CONTAINER`.

### MongoDB Atlas (S81)

- **Subscribe:** Atlas free tier cluster; connection string `mongodb+srv://...`.
- **Dext:** `AddMongo(connectionString)` — MVP uses in-memory store; **native wire / live Atlas round-trip still deferred**.
- **Gated:** sample talking to Atlas (needs transport). Parsing + CRUD against memory store are not gated.
- **Suggested env (when wire lands):** `DEXT_TEST_MONGO_URI` or `DEXT_TEST_ATLAS_URI`.

## Quick matrix

| Resource | Install / subscribe | Unlocks | Status |
|----------|---------------------|---------|--------|
| MinIO | Binary / Docker | S3 path-style live storage | Emulator ready; suite TBD |
| Azurite | npm / Docker | Azure Blob live storage | Emulator ready; suite TBD |
| LocalStack | Docker | S3 / SQS / SES locally | Emulator ready; suite TBD |
| AWS Lambda role | IAM + `DEXT_LAMBDA_ROLE_ARN` | `deploy-function.ps1` smoke | Operator-gated |
| SendGrid | API key | Live email send | Operator-gated |
| Cosmos | Account + master key | Live document DB | Operator-gated |
| Atlas | `mongodb+srv` | Live Mongo (after wire) | Deferred transport |

## Policy for CI and merge waves

- **Merge to `develop`:** unit batteries only (no MinIO/Azurite/LocalStack/AWS/SendGrid/Cosmos/Atlas required).
- **Do not block** internal Evolution merges on missing accounts.
- **Collaborators:** install emulators first; use cloud subscriptions only for the pending live smoke list above.
- Spec pointers: [S53](../../Specs/S53-Storage-ObjectStorage.md), [S80](../../Specs/S80-Dext-Lambda.md), [S81](../../Specs/S81-Dext-Mongo.md), skill [`dext-cloud`](../../skills/dext-cloud.md).
