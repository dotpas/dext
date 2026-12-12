# Dext Framework — Evolution Roadmap 2026+

**Status:** Living document  
**Created:** 2026-11-15  
**Source of truth for post-1.0 product bets** (complements [`../ROADMAP.md`](../ROADMAP.md))

---

## Verdict

Dext 1.0 already covers most ASP.NET Core + EF Core parity (60+ items in the comparison matrix). The next product leap is not “more generic framework” — it is closing **Evolving/Draft** areas Delphi teams feel day to day: local observability (CodeSite/Datadog-like), unified cloud + serverless, AI that is trivial to wire into apps, search, IDE/DX — while keeping native hot-path pressure.

```mermaid
flowchart LR
  subgraph now [Solid base]
    Core[Core DI JSON Web ORM]
    Native[http.sys IOCP epoll]
    Telemetry[TDiagnosticSource OTLP]
    AICore[Agent Graph MCP]
  end
  subgraph next [Next waves]
    ObsHub[Observability Hub]
    Cloud[Dext.Cloud Lambda Mongo]
    Search[Dext.Search FTS]
    AiDx[AddDextAI RAG]
    Ide[Dext Studio]
    UiDsl[UI multi-renderer]
  end
  Core --> ObsHub
  Telemetry --> ObsHub
  Core --> Cloud
  Core --> Search
  AICore --> AiDx
  Search --> AiDx
  Core --> Ide
  Core --> UiDsl
```

---

## Maturity snapshot

| Area | Maturity | Exists today | Main gap |
|------|----------|--------------|----------|
| .NET parity | Stable + gaps | Minimal APIs, DI, Options, Resilience, Jobs, OIDC, gRPC… | HybridCache, DbContext pool, deep health, service-scope TODO |
| Cloud | Draft (S53) | Real AWS/Azure deploys; Redis | No unified storage/queue/secrets API |
| Serverless | Roadmap only | Mentioned in `cloud-roadmap.md` | No `Dext.Lambda` bootstrap |
| MongoDB | Hook only | `DEXT_ENABLE_DB_MONGODB` off in `Dext.inc` | No document API (C#-driver mental model) |
| Observability | Evolving | DiagnosticSource, OTLP/Seq, Dashboard partial | Local Hub UI (Gantt / CodeSite inspector) incomplete |
| AI | Experimental→1.0.1 | Agent, Graph, MCP, OpenAI/Anthropic/Ollama | `AddDextAI`, templates, embeddings/RAG DX |
| Full-text search | None | — | No `IDextSearch`; dialect FTS not exposed |
| Performance / SIMD | Stable + proposed | Collections SIMD, JSON SSE2, FastPath, pools | S29 itoa; S16 Quad Search; more HTTP/JSON hot paths |
| `dext doc` | Evolving | AST→HTML, Mermaid, search; XMLDoc/MD/OpenAPI MVP (#12b) | DocExpert tie-in, theming, helpers-as-first-class |
| IDE | Evolving / Red | Test Explorer (S36), design-time scaffolding | Dext Studio (S15) not started |
| Desktop UI | Alpha | Navigator, Magic Binding, MVVM | Multi-renderer DSL (VCL/FMX/Skia/Web) |

---

## Execution waves

### Wave A — DX immediate
- Observability Hub (`/_dext/dashboard`) + `UseDextObservability`
- Test Explorer polish (S36 / S75)

### Wave B — Enterprise + serverless + Mongo MVP
- `Dext.Cloud` object storage (S53) + secrets
- **`Dext.Lambda`** (`provided.al2023` bootstrap + CLI template) — [S80](../Specs/S80-Dext-Lambda.md)
- **`Dext.Mongo` MVP** (Atlas connection string + CRUD/Find) — [S81](../Specs/S81-Dext-Mongo.md)
- HybridCache; deep health checks
- **Transactional Outbox MVP** + Idempotency-Key — [S85](../Specs/S85-Transactional-Outbox.md)
- Gateway Lite sketch; Redis-backed rate limit

### Wave C — Differentiation + search
- `AddDextAI` + templates; MCP domain bridge — [S79](../Specs/S79-AddDextAI.md)
- **`Dext.Search` FTS** (unified API + PG + SQLite FTS5 fallback) — [S82](../Specs/S82-Dext-Search.md)
- Embeddings / RAG via Search (pgvector and/or Atlas Vector)
- Azure Functions custom handler; Mongo aggregation/bulk
- Basic i18n — **MVP shipped** local-wave #12c (Accept-Language + catalogs + SSR hook)
- `dext generate client` (OpenAPI) — **MVP shipped** local-wave #12a (typed responses / auth / YAML later)

### Wave D — Metal
- S29 fast itoa + SIMD on HTTP/JSON hot paths
- Migrations FK / composite FK gaps
- `WhenAll` / `WhenAny`; keyed DI

### Wave E — Platform
- Dext Studio (S15); `dext doc` 2.0
- OData-on-DataAPI — [S84](../Specs/S84-OData-DataAPI.md)
- Gateway Lite v1 — [S83](../Specs/S83-Gateway-Lite.md)
- Aspire AppHost; Testcontainers-like
- UI DSL multi-renderer spike — [S86](../Specs/S86-Dext-UI-DSL.md)
- GraphQL thin only with proven demand

---

## Front 1 — Local observability

**Why:** Telemetry core exists; missing “open on the PC and see everything” (CodeSite Pro / Datadog local).

**Base:** `Sources/Dashboard`, `Dext.Logging.Telemetry`, [S03](../Specs/S03-Live-Observability.md), [S24](../Specs/S24-Sidecar-Logging-Tracing.md), [S27](../Specs/S27-Sidecar-DB-HTTP-Profiler.md), [S35](../Specs/S35-APM-Log-Sinks.md), consolidating hub work in [S78](../Specs/S78-Observability-Hub.md).

**Ship:**
- Hub: Live Stream, Trace Gantt, Object Inspector, SQL/HTTP profiler (stack, Copy as cURL/SQL)
- `App.UseDextObservability` (DEBUG default; ~0 overhead when observers closed)
- Optional out-of-process sidecar + OTLP for production
- `[Trace]` / DI interceptor for business methods (DEBUG)

---

## Front 2 — Cloud + serverless (`Dext.Cloud`)

**Why:** S53 is Draft; no storage/queue units. Delphi AOT fits FaaS cold-start narratives. Community is already shipping native Delphi on AWS Lambda — Dext should own the path.

**Phases:**
1. Object storage — `IDextStorageProvider` + SigV4 S3-compatible (AWS, MinIO, Linode, DO Spaces, OCI, R2) + Azure Blob ([S53](../Specs/S53-Storage-ObjectStorage.md))
2. **`Dext.Lambda`** — Linux bootstrap, Runtime API poll, API Gateway / Function URL / SQS / EventBridge → handler or Minimal API; DI + telemetry per invocation; `dext new lambda` / `dext publish lambda` ([S80](../Specs/S80-Dext-Lambda.md))
3. Azure Functions custom handler
4. Queues — `IDextQueueProvider` (SQS, Service Bus, AMQP)
5. Secrets — `IDextSecretStore` on S67 pipeline
6. Email — `IDextEmailProvider`
7. DX — `AddDextCloud` + templates (`dext new cloud`; memory doubles for local/unit)

**Principle:** one interface per capability; DI providers; MinIO/LocalStack + Lambda RIE. Do not clone giant cloud SDKs — HTTP + signing + thin FaaS host.

**Gateway Lite vs Lambda:** AWS edge stays with Function URL / API Gateway; Gateway Lite is for long-running Delphi service composition. Complementary.

---

## Front 2b — MongoDB / Atlas (`Dext.Mongo`)

**Decision:** official path is **document-oriented** (C# `MongoDB.Driver` mental model), not “8th SQL dialect”.

| Approach | Verdict |
|----------|---------|
| Only flip `DEXT_ENABLE_DB_MONGODB` into relational ORM | Not primary |
| `IMongoCollection<T>`-style API | Official |
| FireDAC Mongo | Secondary compat path; document Atlas limits |

**MVP:** Atlas `mongodb+srv`, CRUD/Find, POCOs + BSON attrs, `dext new mongo-api`.  
Later: aggregation, bulk, change streams, Atlas Vector Search for RAG.  
Do not promise SQL-style Code-First migrations for documents.

Spec: [S81](../Specs/S81-Dext-Mongo.md)

---

## Front 3 — AI project DX

Agent / Graph / MCP / providers already live under `Sources/AI`. Gap is product ergonomics.

- `services.AddDextAI` / `App.MapAIChat`
- Templates: `dext new ai-agent`, `dext add mcp-tools`
- Embeddings + RAG via `Dext.Search` stores
- Token streaming (SSE / Hubs)
- MCP bridge from domain services / DataAPI with auth policy

Spec: [S79](../Specs/S79-AddDextAI.md)

---

## Front 3b — Unified search (`Dext.Search`)

One framework API; per-backend providers; **mandatory fallback** when the dialect has weak/no FTS.

```pascal
services.AddDextSearch(procedure(o: TDextSearchOptions)
begin
  o.UseProvider(spAuto);
  o.Fallback := sfSqliteFts5;
end);
```

| Backend | Engine |
|---------|--------|
| PostgreSQL | `tsvector` / GIN |
| SQL Server | Full-Text |
| MySQL | `FULLTEXT` |
| SQLite | FTS5 (also fallback sidecar) |
| Oracle | Oracle Text (phase 2) |
| Mongo / Atlas | text index → Atlas Search |
| Firebird / InterBase | **fallback** |

Later: `SearchMode: FullText | Vector | Hybrid` on the same contract (closes .NET comparison gap).

Spec: [S82](../Specs/S82-Dext-Search.md)

---

## Front 4 — .NET / internal gaps

- HybridCache L1+L2; `AddDbContextPool` (pool infra exists via S58)
- Web service scope TODO; migration FK/composite FK TODOs
- Deep health checks; named query filters; formal `IDbCommandInterceptor`
- Auto-seeding when configured
- Vector/Hybrid via Front 3b

---

## Front 5 — Hot paths & SIMD

Paid already: `Dext.Collections.Simd`, JSON SSE2 scan, FastPath (S57), pooling (S58), NUMA, epoll evolution.

Next: **S29 itoa**, SIMD HTTP header/routing/UTF-8 validation, S16 Quad Search study, chunked TE on IOCP (today 501), continuous Benchmarks/CI.

---

## Front 6 — `dext doc`

XMLDoc stability; Markdown/OpenAPI export; generics/records/helpers; tie-in to `dext index` + DocExpert; richer CLI flags.

**MVP (local-wave #12b):** structured XMLDoc (`summary`/`param`/`returns`/`remarks`); generic type args in signatures; `--markdown` / `--openapi` exports; tests on `Tests/Samples/DocGen`. Still open: DocExpert tie-in, full theming, helpers-as-first-class.

---

## Front 7 — IDE

Test Explorer remains #1 polish. Big DX bet: **Dext Studio (S15)** — visual mapper + `dext-schema.yaml` GitOps. Codecs Expert DX deferred from S54; observability preview docked later.

---

## Front 8 — Cross-stack patterns (steal the pattern)

Spring Actuator → Hub; Go context discipline on all I/O; Nest-style `TDextModule`; Rust zero-hidden-alloc contracts; .NET HybridCache / keyed DI.

---

## Decision — Gateway / OData / GraphQL

| Bet | Verdict |
|-----|---------|
| Full APIM/Kong clone | No — overlaps Nginx/Traefik |
| **Gateway Lite (YARP-like)** | Yes — [S83](../Specs/S83-Gateway-Lite.md) |
| **OData on DataAPI** | Yes, before GraphQL — [S84](../Specs/S84-OData-DataAPI.md) |
| GraphQL full | Future / design-partner only |
| BFF via Minimal APIs | Document as default aggregation pattern |

Canonical query path: **DataAPI → OData → GraphQL thin**.

---

## Modern gaps teams often forget

### Tier 1 (Waves B–E)

| Gap | Why |
|-----|-----|
| Transactional Outbox / Inbox | Same TX as DB writes; relay to queue ([S85](../Specs/S85-Transactional-Outbox.md)) |
| Distributed lock | Redis RedLock-style |
| Idempotency-Key | ERP/finance POSTs |
| OpenAPI → `dext generate client` | Huge DX from existing Swagger |
| i18n first-class | Accept-Language + resources + SSR — **MVP** #12c; cookie culture / ICU / satellite assemblies later |
| Aspire AppHost | Local multi-service topology (`cloud-roadmap.md`) |
| Testcontainers-like | PG/Redis/MinIO/Mongo in integration tests |
| Async WhenAll/WhenAny | Infra roadmap still open |
| Keyed DI | Named providers |
| Distributed rate limit | Redis store for multi-instance |

### Tier 2

Audit pack, business sagas (reuse Graph ideas without LLM), contract tests, gRPC-Web/reflection, TLS hot-reload (S61), HTTP/3 (S44), `INotifier`, SBOM/`dext audit`, dev tunnels.

### Tier 3 (not now)

Istio-complete mesh, Apollo-scale GraphQL, Blazor/WASM runtime, server Passkeys, full Debezium CDC, overnight VCL replacement via DSL.

### Already strong

Minimal APIs, DI, ORM, Resilience, Jobs, Feature flags, Multi-tenancy, JWT/OIDC, Hubs/gRPC, OpenAPI server, Testing+Mocks, MCP/Agent/Graph, native servers, DataAPI.

---

## Front 9 — UI multi-renderer DSL

Evolve **`Dext.UI`** (Navigator, Magic Binding, MVVM, MVU exploration) — not a parallel product.

```
App UI (widget tree / DSL)
        │
   IDextUiRenderer
     ├── VCL
     ├── FMX
     ├── Skia
     └── Web
```

**Setup:** project define `DEXT_UI_VCL|FMX|SKIA|WEB` **plus** `services.AddDextUI.UseVcl` (etc.).  
**Not a goal:** swap VCL↔FMX in one EXE at runtime. Skia is the long-term single-engine path; VCL/FMX are native adapters. Coexist with RAD / EntityDataSet.

Phases: contract + primitives → VCL → FMX → Skia → Web (humble). Spike in Wave E; parallel UI chat can advance the spike and sync into [S86](../Specs/S86-Dext-UI-DSL.md).

---

## Spec index (evolution drafts)

| ID | Title |
|----|-------|
| [S78](../Specs/S78-Observability-Hub.md) | Observability Hub (consolidates S03/S24/S27 UI) |
| [S79](../Specs/S79-AddDextAI.md) | AddDextAI project DX |
| [S80](../Specs/S80-Dext-Lambda.md) | AWS Lambda custom runtime |
| [S81](../Specs/S81-Dext-Mongo.md) | Document API + Atlas |
| [S82](../Specs/S82-Dext-Search.md) | Unified FTS + fallback + hybrid later |
| [S83](../Specs/S83-Gateway-Lite.md) | YARP-like gateway |
| [S84](../Specs/S84-OData-DataAPI.md) | OData on DataAPI |
| [S85](../Specs/S85-Transactional-Outbox.md) | Outbox / Inbox + idempotency |
| [S86](../Specs/S86-Dext-UI-DSL.md) | Multi-renderer UI DSL |
| [S53](../Specs/S53-Storage-ObjectStorage.md) | Cloud object storage (existing) |

---

*Last update: 2026-11-15*
