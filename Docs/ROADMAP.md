# 🗺️ Dext Framework: Master Roadmap

This is the centralized roadmap for the Dext Framework. It tracks the progress of core features, architectural specifications, and the path to the V1.0 Stable release.

> [!TIP]
> This document is the Single Source of Truth for project status. Individual language-specific guides in the Book point here.

---

# 🇬🇧 English: Roadmap & Backlog

## 🟢 Wave 1: Quick Wins & Visibility (Immediate)
Status | Task | Spec | Description
:---: | :--- | :---: | :---
✅ | **Dynamic Port Binding** | [S08](Specs/S08-Dynamic-Ports.md) | Support for Port 0 (OS chooses free port) for Demos and CI.
✅ | **DataAPI Conventions** | [S04](Specs/S04-DataApi-Conventions.md) | Auto-discovery, 'T' prefix stripping, and Smart Attributes.
✅ | **DataAPI Observability** | - | CRUD diagnostic logs and mapping tracking.
🟡 | **Examples Roadmap** | [Ref](roadmap/EXAMPLES_ROADMAP.md) | Create high-fidelity examples for existing features.
🟡 | **Agent Guidelines** | [AI](CONTRIBUTING_AI.md) | Finalize `CONTRIBUTING_AI.md` and related Workflows.

## 🔵 Wave 2: Performance & Productivity (Foundation)
Status | Task | Spec | Description
:---: | :--- | :---: | :---
✅ | **High-Perf Reflection** | [S07](Specs/S07-High-Perf-Reflection.md) | Thread-safe RTTI cache with lock-free fast paths, zero-boxing type handlers, and ISO 8601 date binding.
✅ | **Async Logging Pipeline** | [S77](Specs/S77-Async-Logging-Pipeline.md) | Sidecar off by default (no 4 s probe), Vyukov MPSC queue, event-based consumer (no polling), honoured minimum level, drop reporting; test runner reads attributes once.
✅ | **Advanced Scaffolding** | [S01](Specs/S01-Advanced-Scaffolding.md) | New CLI template engine (`dext new`, `dext add`).
✅ | **Template Engine** | [S09](Specs/S09-Template-Engine.md) | Zero-dependency AST-based template engine (Razor-like).
✅ | **Advanced Template Engine** | [S12](Specs/S12-Template-Engine-Advanced.md) | Phases 1-6 complete: layouts, partials, inheritance, AST cache, smart positions, @encoded, and high-performance TDataSet/Streaming iterators.
✅ | **Schema Migrations** | [S11](Specs/S11-Migration-Finalization.md) | Attribute-based renaming detection and CLI automation.
✅ | **Prop & Nullable Convergence** | [S22](Specs/S22-Prop-Nullable-Convergence.md) | Interoperability between Smart Properties and Nullable values via composition.
✅ | **DbContext Auto-Hydration** | [S30](Specs/S30-DbContext-AutoHydration.md) | Eliminate generic IDbSet boilerplate getters.
✅ | **Fluent Validation API** | [S31](Specs/S31-Validation.md) | Strong-typed fluent validation engine integrated with Prop<T> and Web model binding.
✅ | **Resilience Pipeline** | [S32](Specs/S32-Resilience-Pipeline.md) | Polly-style transient-fault handling (Retry, Circuit Breaker, Fallback, Timeout) for generic I/O.
✅ | **Persistent Background Jobs** | [S33](Specs/S33-Background-Jobs.md) | Out-of-process scheduled/recurring background tasks with database/SQLite/InMemory persistence.
✅ | **Dynamic Query Filters** | [S34](Specs/S34-Dynamic-Query-Filters.md) | Bypassing global query filters (soft-delete, multi-tenancy) dynamically via `IgnoreQueryFilters`.
✅ | **Soft Delete Evolution** | [S21](Specs/S21-SoftDelete-Timestamp-Audit.md) | Soft Delete based on nullable timestamps for audit trails.
✅ | **Database Sequences & HiLo** | [S46](Specs/S46-Sequence-Generators.md) | Database sequences and thread-safe HiLo pre-allocation registry for client-side ID assignment, unlocking high-performance bulk inserts.
✅ | **FluentQuery Join Evolution**| [S19](Specs/S19-FluentQuery-Join-Evolution.md) | Unified strongly-typed fluent SQL joins (Inner, Left, Right, Full, Cross).
✅ | **Fluent REST Evolution** | [S20](Specs/S20-Fluent-Rest-Evolution.md) | Enhanced TRestClient factories and native record/array payload support.
✅ | **DbSet Batch UPDATE & DELETE** | [S59](../../Docs/Specs/S59-DbSet-Batch-Update-Delete.md) | Single-statement dialect-aware batching for PostgreSQL (`unnest`/`VALUES`), MySQL (`CASE-WHEN`), and Tuple-IN deletes.
✅ | **Testing: leak findings** | [tasks](roadmap/testing-tasks.md) | The per-test leak check (`-leaks`) found real leaks in `Dext.Json`, the `CancelAfter` timer and the event bus background dispatch (all fixed), tests that kept state alive (fixed), and a test that switched the check off for the rest of the run (fixed). All 464 Core tests pass with the check.
✅ | **Native Delphi IDE Test Runner** | [S36](Specs/S36-IDE-Test-Runner.md) | Native IDE Test Runner expert with decoupled DUnitX, DUnit, DUnit2, and TestInsight integrations and rich reporting.
🟡 | **C++ Test Explorer** | [S75](Specs/S75-CppBuilder-Test-Explorer.md) | Win64x line coverage via llvm-cov is in the Explorer. Other `.cbproj` platforms hide coverage. Manual install; GetIt and a signed DLL are still open.
✅ | **Public Symbol Indexing** | [dext index] | Extract and generate public symbol maps (Markdown, JSON, CSV) with line numbers for AI agents and NotebookLM.
✅ | **Performance Benchmarks** | [S18](Specs/S18-Performance-Benchmarks.md) | Benchmark suite for core Reflection, JSON, FastPath, and ORM components.
✅ | **FastPath ORM Hydration** | [S57](Specs/S57-FastPath-Orm-Hydration-Optimization.md) | Direct cursor dataset streaming, DbSet `ExecuteToUtf8Proc` streaming, and pre-compiled RTTI mappers.
✅ | **Generic Object Pooling** | [S58](Specs/S58-Generic-Object-Pooling.md) | High-performance thread-safe generic object pool, automatic TDbContext recycling, TRestClient pooling, and FastPath integration.
✅ | **TBcd & ftFMTBcd Support** | [S60](Specs/S55-TBcd-FmtBcd-Support.md) | First-class end-to-end TBcd / ftFMTBcd support across FireDAC driver, ORM hydration, type converters, and Smart Properties.
✅ | **Feature Flags & Management** | [S63](../../Docs/Specs/S63-Feature-Flags.md) | Dynamic toggle keys, rollout percentage filters, time windows and [FeatureGate] attributes.
✅ | **Forwarded Headers Middleware** | [S64](../../Docs/Specs/S64-Forwarded-Headers.md) | Zero-Trust reverse proxy header parsing (X-Forwarded-For/Proto/Host).
✅ | **Antiforgery CSRF Protection** | [S65](../../Docs/Specs/S65-Antiforgery-CSRF.md) | HMAC-SHA256 tokens, constant-time validation, and Origin/Host verification.
✅ | **Testing WebApp Factory** | [S66](../../Docs/Specs/S66-WebApplicationFactory.md) | Lightweight integration testing factory for Dext Web Applications.
✅ | **CommandLine & UserSecrets Config** | [S67](../../Docs/Specs/S67-CommandLine-UserSecrets-Configuration.md) | Enterprise 5-layer configuration pipeline with CLI argument parsing and isolated developer secrets.
🔴 | **Dext Studio (Expert)**| [S15](Specs/S15-Dext-Studio-IDE-Expert.md) | Visual IDE Expert for schema mapping and continuous syncing via YAML.
✅ | **Production Middleware** | [S06](Specs/S06-Middlewares-Security-Cache-Cors.md) | Hardened Web Middlewares: HTTP Logging redaction, Problem Details RFC 9457, strict CORS preflight & Vary merge, RFC 9333 Rate Limiting, and secure Response Cache.
🟡 | **Book Review Framework Gaps** | [S68](Specs/S68-Book-Review-Framework-Gaps.md) | P0+P1 executable backlog delivered (Problem Details, Accepted, ValidateModel, ValidateOnStart, Domain 422, health probes, TestClient, MaxPageSize, feature reload, tenant DML filters). P2 remains design-review only.

## 🔴 Wave 3: Enterprise & Modernization (Stability)
Status | Task | Spec | Description
:---: | :--- | :---: | :---
✅ | **gRPC & Protobuf** | [S02](Specs/S02-Modernizer-gRPC.md) | Code-first Protobuf services and TEntityDataSet/TEntitygRpcProvider integration.
✅ | **Native Server Engine** | [S39](Specs/S39-Native-Server-Engine.md) | 100% Pascal High-performance server engine (http.sys, epoll sockets).
✅ | **WebSocket & SignalR** | [S40](Specs/S40-WebSocket-SignalR.md) | RFC 6455 protocol codec and SignalR-compatible Hub transport integration.
✅ | **HTTP/2 Framing** | [S41](Specs/S41-Http2-Framing.md) | HTTP/2 HPACK compression, frame codec, and stream multiplexing for gRPC.
✅ | **OAuth2 & OIDC** | [S06](Specs/S06-Security-Identity.md) | Native support for JWT, Google, and Microsoft Login.
✅ | **HTTP and API hardening** | [S06](Specs/S06-Security-Identity.md) | Body limits and 413 on native engines, strict chunked CRLF, query caps, DataAPI auth default, JWT alg/PEM classification, client redirect and certificate defaults, CSPRNG.
✅ | **Identity provider** | [S06](Specs/S06-Security-Identity.md) | Login, TOTP that password cannot skip, lockout, confirmed-email linking, refresh rotation with a shared store lock, HTML-encoded errors, exact redirect URI, `/authorize`, `/token`, PKCE S256, client credentials, introspection, and discovery.
✅ | **Kestrel request and JWT parity** | [S06](Specs/S06-Security-Identity.md) | IOCP and Epoll header wait and body rate, HttpSys and Schannel TLS info, RS256/ES256/PS256 JWK verify and PEM issuance.
✅ | **Live Tracing (Core)** | [S03](Specs/S03-Live-Observability.md) | Real-time instrumentation infrastructure (TDiagnosticSource).
🟡 | **Observability Hub (S78)** | [S78](Specs/S78-Observability-Hub.md) | Hub polish shipped (shared assets, Gantt, inspector/copy); Sidecar runtime import of shared JS still open.
✅ | **EntityDataSet Providers** | [S51](Specs/S51-EntityDataSet-Remote-Sync.md) | Pluggable providers (REST/gRPC) for EntityDataSet.
✅ | **Redis Client (Dext.Redis)** | [S13](Specs/S13-Redis-Client.md) | High-performance async Redis client with RESP3 and RedisJSON support.
🟡 | **SOA via Interfaces** | [S14](Specs/S14-SOA-Interfaces.md) | Transparent Code-First gRPC mapping for Delphi Interfaces.
✅ | **APM & Telemetry Sinks** | [S35](Specs/S35-APM-Log-Sinks.md) | Asynchronous batch-oriented telemetry sinks targeting Seq and OpenTelemetry (OTLP) collectors.
✅ | **Indy HTTP Fallback** | [S37](Specs/S37-Http-Engine-Indy-Fallback.md) | Abstract HTTP Client layer to support Indy fallback on older Delphi versions.
✅ | **Delphi Hub Client** | [S42](Specs/S42-Delphi-Hub-Client.md) | Native Delphi client connection library for Dext Hubs (WebSocket/SSE).
✅ | **Processor Groups** | [S48](Specs/S48-Processor-Groups.md) | Windows Processor Groups optimization (NUMA-Aware scaling) for >64 logical cores.
✅ | **Expose TCP/UDP & MQTT** | [S47](Specs/S47-Network-Exposing.md) | Decouple core IOCP/Epoll engine for raw sockets and native MQTT client/broker.
✅ | **HTTP QUERY Method** | [S49](Specs/S49-Http-Query-Method.md) | Standardized HTTP QUERY method support (RFC 10008) on client and server.
✅ | **Linux Epoll Evolution** | [S50](Specs/S50-Linux-Epoll-Evolution.md) | CPU Pinning, TCP_DEFER_ACCEPT, TFO, zero-copy sendfile, lock-free buffer pooling, and keep-alive timing wheels.
✅ | **Direct Codecs & Static Code Generation** | [S54](Specs/S54-Codegen-Direct-Codecs.md) | Runtime finalized: shared direct-offset and generated-code codecs for gRPC, REST/JSON, ORM hydration, and EntityDataSet sync. Expert DX deferred.
✅ | **Model Context Protocol (MCP)** | [S23](Specs/S23-Http-Streamable-HTMX.md) | Native MCP v2025-03-26 server integration with builder API and HTTP.sys support.
✅ | **Net-Advanced & Native TLS** | [S43](Specs/S43-Net-Advanced.md) | Unified TLS abstraction, http.sys HTTPS, OpenSSL 3.x, dev-certs CLI, and fluent TRestClient SSL validation.

## 🔮 Future / Post-V1

> **Living plan:** [roadmap/EVOLUTION_2026.md](roadmap/EVOLUTION_2026.md) — waves A–E, decisions (Gateway/OData/GraphQL, Mongo, Lambda, Search, UI DSL).

### Landed this Evolution track
- [x] **Dext.Lambda MVP**: [S80](Specs/S80-Dext-Lambda.md) loop Runtime API `provided.al2023` + adapter Function URL / HTTP API (CLI/RIE ainda abertos).
- [x] **Dext.Lambda MVP**: [S80](Specs/S80-Dext-Lambda.md) `provided.al2023` Runtime API loop + Function URL / HTTP API adapter (CLI/RIE still open).
- [x] **Cloud Object Storage (S53)**: [S53](Specs/S53-Storage-ObjectStorage.md) S3/Azure + SQS/Service Bus + SES/SendGrid + Cosmos (`UseS3`/`UseAzureBlob`/`UseSqs`/`UseServiceBus`/`UseSes`/`UseSendGrid`/`UseCosmosDb`) — container tests / Mongo (S81) still open.
- [x] **Dext.Mongo MVP**: [S81](Specs/S81-Dext-Mongo.md) API de documentos + URI Atlas + CRUD/Find em memória (wire/Atlas live ainda aberto).
- [x] **Dext.Mongo MVP**: [S81](Specs/S81-Dext-Mongo.md) Document API + Atlas URI + in-memory CRUD/Find (wire/Atlas live still open).
- [x] **Dext.Search (memory + SQLite FTS5)**: [S82](Specs/S82-Dext-Search.md) `IDextSearch` + memory fallback + local `spSqliteFts5` (other dialects deferred).
- [x] **Outbox Transacional & Idempotência (MVP)**: [S85](Specs/S85-Transactional-Outbox.md) Outbox na mesma TX + relay + Idempotency-Key HTTP (inbox/métricas de lag ainda abertos).
- [x] **Transactional Outbox & Idempotency (MVP)**: [S85](Specs/S85-Transactional-Outbox.md) Same-TX outbox + relay + HTTP Idempotency-Key (inbox/lag metrics still open).
- [x] **AddDextAI (local MVP)**: [S79](Specs/S79-AddDextAI.md) `AddDextAI` + `ChatStream` + SSE `MapAIChatStream` + `dext new ai-agent` (Hubs/MCP-bridge/RAG deferred).
- [x] **OData no DataAPI (extras locais)**: [S84](Specs/S84-OData-DataAPI.md) `$filter`/`$count`/`contains`/`startswith`/`endswith`; CSDL/batch adiados.
- [x] **OData on DataAPI (local extras)**: [S84](Specs/S84-OData-DataAPI.md) `$filter`/`$count`/`contains`/`startswith`/`endswith`; CSDL/batch deferred.
- [x] **Gateway Lite (local extras)**: [S83](Specs/S83-Gateway-Lite.md) Path/host proxy + edge JWT + FixedWindow + trace (Redis/yaml/Hubs deferred).
- [x] **HybridCache & Health profundo (MVP)**: [S87](Specs/S87-HybridCache-DeepHealth.md) L1+L2 GetOrCreate + probes Degraded/processo/cache.
- [x] **HybridCache & Deep Health (MVP)**: [S87](Specs/S87-HybridCache-DeepHealth.md) L1+L2 GetOrCreate + Degraded/process/cache probes.
- [x] **Async Parallel For**: [S94](Specs/S94-Async-Parallel-For.md) fluent `For(From, To).Process`.
- [x] **Async Progress**: [S93](Specs/S93-Async-Progress.md) `IDextProgress<T>` e `RunWithProgress`.
- [x] **Async Progress**: [S93](Specs/S93-Async-Progress.md) `IDextProgress<T>` and `RunWithProgress`.
- [x] **Async Timeout**: [S92](Specs/S92-Async-Timeout.md) fluent `.Timeout(Ms)` raising `EAsyncTimeoutException`.
- [x] **Async Retry**: [S91](Specs/S91-Async-Retry.md) fluent `.Retry(Count, DelayMs)` on `TAsyncBuilder` (cancellation never retried).
- [x] **Async WhenAll / WhenAny**: [S88](Specs/S88-Async-WhenAll-WhenAny.md) fork/join over `ITask` (typed aggregation deferred).
- [x] **Migrations Composite FK**: [S90](Specs/S90-Migrations-Composite-FK.md) multi-column `ForeignKey` / `AddForeignKey` + codegen.
- [x] **Keyed DI (MVP)**: [S89](Specs/S89-Keyed-DI.md) `AddKeyedSingleton` / `GetRequiredKeyedService` (keyed scoped + attributes deferred).
- [x] **FastItoa (scalar MVP)**: [S29](Specs/S29-Simd-Fast-Itoa.md) Base-100 zero-alloc writers + `TByteSpan` / ValueConverters (AVX2/NEON unrolled batch + UTF-8 fill gate; digit-packing SIMD deferred).

### Wave A–C bets (draft specs)
- [ ] **Observability Hub**: [S78](Specs/S78-Observability-Hub.md) local APM UI (CodeSite/Datadog-like) on S03/S24/S27.
- [ ] **Cloud Object Storage & Services**: [S53](Specs/S53-Storage-ObjectStorage.md) S3-compatible + queues/email/secrets.
- [ ] **AWS Lambda custom runtime**: [S80](Specs/S80-Dext-Lambda.md) `provided.al2023` bootstrap + CLI.
- [ ] **Dext.Mongo / Atlas**: [S81](Specs/S81-Dext-Mongo.md) document API (not SQL dialect).
- [ ] **Transactional Outbox + Idempotency**: [S85](Specs/S85-Transactional-Outbox.md).
- [x] **AddDextAI project DX (local)**: [S79](Specs/S79-AddDextAI.md) template + SSE streaming; Hub/RAG still open.
- [ ] **Unified Full-Text Search**: [S82](Specs/S82-Dext-Search.md) multi-dialect + FTS5 fallback + hybrid later.
- [ ] **Dext Testing MCP Server**: [S96](Specs/S96-Dext-Testing-MCP-Server.md) test runner as MCP tools (list, run, failures, rerun) on `Dext.AI.MCP`; idea, open cases listed.

### Wave E / platform
- [x] **Gateway Lite (local)**: [S83](Specs/S83-Gateway-Lite.md) JWT edge shipped; Redis/yaml/Hubs still open.
- [x] **OData on DataAPI (local)**: [S84](Specs/S84-OData-DataAPI.md) `$count` + string functions; CSDL still open.
- [ ] **GraphQL**: Thin/native layer only with proven demand.
- [ ] **UI multi-renderer DSL**: [S86](Specs/S86-Dext-UI-DSL.md) memory+VCL product slice shipped; FMX/Skia/Web still open.
- [ ] **Dext Studio**: [S15](Specs/S15-Dext-Studio-IDE-Expert.md).
- [ ] **Aspire AppHost / Testcontainers-like**: see [cloud-roadmap.md](roadmap/cloud-roadmap.md).
- [ ] **Microservices Mesh**: Service discovery and native load balancing (beyond Gateway Lite).
- [ ] **SOCKS5 Proxy Support**: [S52](Specs/S52-Net-Proxy-Socks5.md).

---

# 🇧🇷 Português: Roadmap & Backlog

## 🟢 Onda 1: Quick Wins & Visibilidade (Imediato)
Status | Tarefa | Spec | Descrição
:---: | :--- | :---: | :---
✅ | **Portas Dinâmicas** | [S08](Specs/S08-Dynamic-Ports.md) | Suporte a Porta 0 (SO escolhe porta livre) para Demos e CI.
✅ | **Convenções DataAPI** | [S04](Specs/S04-DataApi-Conventions.md) | Auto-discovery, remover prefixo 'T' e Smart Attributes.
✅ | **Observabilidade DataAPI** | - | Logs de diagnóstico CRUD e rastreamento de mapeamento.
🟡 | **Roadmap de Exemplos** | [Ref](roadmap/EXAMPLES_ROADMAP.md) | Criar exemplos de alta fidelidade para features existentes.
🟡 | **Agent Guidelines** | [AI](CONTRIBUTING_AI.md) | Finalizar o `CONTRIBUTING_AI.md` e Workflows.

## 🔵 Onda 2: Performance & Produtividade (Fundação)
Status | Tarefa | Spec | Descrição
:---: | :--- | :---: | :---
✅ | **High-Perf Reflection** | [S07](Specs/S07-High-Perf-Reflection.md) | Cache de RTTI thread-safe com fast paths lock-free, handlers sem boxing e binding ISO 8601.
✅ | **Pipeline de Log Assíncrono** | [S77](Specs/S77-Async-Logging-Pipeline.md) | Sidecar desligado por padrão (sem a espera de 4 s), fila MPSC de Vyukov, consumidor acordado por evento (sem polling), nível mínimo respeitado, aviso de descartes; o runner de testes lê os atributos uma vez.
✅ | **Scaffolding Avançado** | [S01](Specs/S01-Advanced-Scaffolding.md) | Novo motor de templates CLI (`dext new`, `dext add`).
✅ | **Motor de Templates** | [S09](Specs/S09-Template-Engine.md) | Motor de templates baseado em AST, zero dependência (estilo Razor).
✅ | **Motor de Templates Avançado** | [S12](Specs/S12-Template-Engine-Advanced.md) | Fases 1-6 completas: layouts, partials, herança, cache de AST, posições inteligentes, @encoded e iteradores TDataSet/Streaming de alta performance.
✅ | **Migrations de Schema** | [S11](Specs/S11-Migration-Finalization.md) | Detecção de renomeação por atributos e automação CLI.
✅ | **Convergência Prop/Nullable** | [S22](Specs/S22-Prop-Nullable-Convergence.md) | Interoperabilidade entre Smart Properties e valores Nullable via composição.
✅ | **Auto-Hidratação de DbContext** | [S30](Specs/S30-DbContext-AutoHydration.md) | Eliminar boilerplate getters de IDbSet genéricos.
✅ | **API de Validação Fluent** | [S31](Specs/S31-Validation.md) | Motor de validação fluente fortemente tipado com suporte a Prop<T> e model binding Web.
✅ | **Resilience Pipeline** | [S32](Specs/S32-Resilience-Pipeline.md) | Tratamento de falhas estilo Polly (Retry, Circuit Breaker, Fallback, Timeout) genérico para I/O.
✅ | **Persistent Background Jobs** | [S33](Specs/S33-Background-Jobs.md) | Processamento de tarefas em background agendadas/recorrentes fora do processo com persistência em BD/SQLite/InMemory.
✅ | **Filtros Dinâmicos de Query** | [S34](Specs/S34-Dynamic-Query-Filters.md) | Bypass dinâmico de filtros globais de query (soft-delete, multi-tenancy) via `IgnoreQueryFilters`.
✅ | **Evolução do Soft Delete** | [S21](Specs/S21-SoftDelete-Timestamp-Audit.md) | Soft Delete baseado em timestamps anuláveis para trilhas de auditoria.
✅ | **Database Sequences & HiLo** | [S46](Specs/S46-Sequence-Generators.md) | Mapeamento de sequences e pré-alocador HiLo thread-safe para geração de IDs no cliente, desbloqueando inserções em lote (bulk).
✅ | **Evolução de Joins FluentQuery**| [S19](Specs/S19-FluentQuery-Join-Evolution.md) | Joins fluentes e fortemente tipados unificados (Inner, Left, Right, Full, Cross).
✅ | **Evolução REST Fluente** | [S20](Specs/S20-Fluent-Rest-Evolution.md) | Factories aprimoradas para TRestClient e suporte nativo a records/arrays.
✅ | **Testing: vazamentos encontrados** | [tarefas](roadmap/testing-tasks.md) | A verificação de vazamento por teste (`-leaks`) achou vazamentos reais no `Dext.Json`, no timer do `CancelAfter` e no despacho em background do event bus (todos corrigidos), testes que seguravam estado (corrigidos) e um teste que desligava a verificação pelo resto da execução (corrigido). Os 464 testes do Core passam com a verificação.
✅ | **Test Runner Nativo na IDE** | [S36](Specs/S36-IDE-Test-Runner.md) | Plugin Expert nativo de Test Runner na IDE com integração DUnitX, DUnit, DUnit2 e TestInsight desacoplada e relatórios ricos.
🟡 | **Test Explorer C++** | [S75](Specs/S75-CppBuilder-Test-Explorer.md) | Cobertura de linha no Win64x via llvm-cov. Nas outras plataformas do `.cbproj` a UI de coverage fica oculta. Instalação manual; GetIt e DLL assinada ainda abertos.
✅ | **Indexador de Símbolos Públicos** | [dext index] | Extrair e gerar mapas de símbolos públicos (Markdown, JSON, CSV) com números de linha para agentes de IA e NotebookLM.
📝 | **Otimização de Hydration FastPath ORM** | [S57](Specs/S57-FastPath-Orm-Hydration-Optimization.md) | Hidratação zero-alloc em structs/records, streaming `ExecuteToUtf8Proc` no DbSet e mappers RTTI pré-compilados.
🟡 | **Dext IDE Explorer** | [S05](Specs/S05-Advanced-Tooling.md) | Ferramenta visual inicial para Migrations na IDE (Somente scaffolding de TFDConnection implementado).
🔴 | **Dext Studio (Expert)**| [S15](Specs/S15-Dext-Studio-IDE-Expert.md) | Expert visual na IDE para mapeamento de schema e sync contínuo via YAML.
🟡 | **Middleware Pack** | - | SPA Fallback, Forwarded Headers e Resiliência.
✅ | **Provedores CommandLine & UserSecrets** | [S67](../../Docs/Specs/S67-CommandLine-UserSecrets-Configuration.md) | Pipeline enterprise de configuração em 5 camadas com parsing de argumentos CLI e segredos de desenvolvimento isolados.
🟡 | **Gaps da revisão do livro** | [S68](Specs/S68-Book-Review-Framework-Gaps.md) | Backlog executável P0+P1 entregue (Problem Details, Accepted, ValidateModel, ValidateOnStart, Domain 422, health probes, TestClient, MaxPageSize, reload de features, filtros tenant em DML). P2 só com design review.

## 🔴 Onda 3: Enterprise & Modernização (Estabilidade)
Status | Tarefa | Spec | Descrição
:---: | :--- | :---: | :---
✅ | **gRPC & Protobuf** | [S02](Specs/S02-Modernizer-gRPC.md) | Motor nativo IOCP/EPOLL para comunicação binária.
✅ | **Motor de Servidor Nativo** | [S39](Specs/S39-Native-Server-Engine.md) | Motor de servidor de alta performance 100% Pascal (http.sys, epoll sockets).
✅ | **WebSocket & SignalR** | [S40](Specs/S40-WebSocket-SignalR.md) | Codec do protocolo RFC 6455 e integração do transporte de Hub compatível com SignalR.
✅ | **HTTP/2 Framing** | [S41](Specs/S41-Http2-Framing.md) | Compressão HPACK HTTP/2, codec de frames e multiplexação de streams para gRPC.
✅ | **OAuth2 & OIDC** | [S06](Specs/S06-Security-Identity.md) | Suporte nativo a JWT, Google/Microsoft Login.
✅ | **Endurecimento HTTP e API** | [S06](Specs/S06-Security-Identity.md) | Limite de corpo e 413 nos motores nativos, CRLF estrito no chunked, teto de query, autenticação padrão do DataAPI, classificação JWT, redirects e certificados do cliente, CSPRNG.
✅ | **Provedor de identidade** | [S06](Specs/S06-Security-Identity.md) | Login, TOTP que a senha sozinha não pula, lockout, vínculo por e-mail confirmado, rotação de refresh com lock compartilhado, erros HTML-encoded, redirect URI exata, `/authorize`, `/token`, PKCE S256, client credentials, introspection e discovery.
✅ | **Paridade de requisição e JWT com o Kestrel** | [S06](Specs/S06-Security-Identity.md) | Espera de cabeçalho e taxa de corpo no IOCP e no Epoll, informação TLS no HttpSys e no Schannel, verificação JWK e emissão PEM de RS256/ES256/PS256.
✅ | **Live Tracing (Core)** | [S03](Specs/S03-Live-Observability.md) | Infraestrutura de instrumentação em tempo real.
🟡 | **Dashboard Log Live** | - | Interface web para visualização de logs e SQL em tempo real.
✅ | **Provider de EntityDataSet** | [S51](Specs/S51-EntityDataSet-Remote-Sync.md) | Providers plugáveis (REST/gRPC) para o EntityDataSet.
✅ | **Redis Client (Dext.Redis)** | [S13](Specs/S13-Redis-Client.md) | Client Redis async de alta performance com suporte a RESP3 e RedisJSON.
🟡 | **SOA via Interfaces** | [S14](Specs/S14-SOA-Interfaces.md) | SOA e RPC via gRPC Code-First transparente para interfaces Delphi.
✅ | **APM & Telemetry Sinks** | [S35](Specs/S35-APM-Log-Sinks.md) | Envio assíncrono em lotes de telemetria e logs para Seq e coletores OpenTelemetry (OTLP).
✅ | **Indy HTTP Fallback** | [S37](Specs/S37-Http-Engine-Indy-Fallback.md) | Abstração do cliente HTTP para suporte a fallback com Indy em versões antigas.
✅ | **Cliente Hub Delphi** | [S42](Specs/S42-Delphi-Hub-Client.md) | Biblioteca cliente nativa em Delphi para conexão com Dext Hubs (WebSocket/SSE).
✅ | **Processor Groups** | [S48](Specs/S48-Processor-Groups.md) | Otimização de Windows Processor Groups (escala NUMA-Aware) para >64 cores lógicos.
✅ | **Expor TCP/UDP & MQTT** | [S47](Specs/S47-Network-Exposing.md) | Desacoplar motor core IOCP/Epoll para sockets puros e client/broker MQTT nativo.
✅ | **Método HTTP QUERY** | [S49](Specs/S49-Http-Query-Method.md) | Suporte ao método HTTP QUERY padronizado (RFC 10008) no cliente e no servidor.
✅ | **Evolução do Epoll Linux** | [S50](Specs/S50-Linux-Epoll-Evolution.md) | CPU Pinning, TCP_DEFER_ACCEPT, TFO, zero-copy sendfile, buffer pools lock-free e keep-alive timing wheels.
✅ | **Codecs Diretos & Geração Estática** | [S54](Specs/S54-Codegen-Direct-Codecs.md) | Runtime finalizado: codecs compartilhados por offset direto e geração estática para gRPC, REST/JSON, hidratação ORM e sync do EntityDataSet. Expert DX adiado.
✅ | **Suporte a Base Path (#182)** | [S55](Specs/S55-Base-Path-Support.md) | Suporte a hospedagem sob prefixo de caminho (HTTP.sys prefix, TDextPathBaseMiddleware e Request.ToAppUrl).
✅ | **Model Context Protocol (MCP)** | [S23](Specs/S23-Http-Streamable-HTMX.md) | Integração nativa do servidor MCP v2025-03-26 com API builder e suporte a HTTP.sys.

## 🔮 Futuro / Pós-V1

> **Plano vivo:** [roadmap/EVOLUTION_2026.md](roadmap/EVOLUTION_2026.md) — ondas A–E, decisões (Gateway/OData/GraphQL, Mongo, Lambda, Search, UI DSL).

### Entregue nesta trilha Evolution
- [x] **Dext.Search (memory + SQLite FTS5)**: [S82](Specs/S82-Dext-Search.md) `IDextSearch` + fallback em memória + `spSqliteFts5` local (outros dialetos adiados).
- [x] **AddDextAI (MVP local)**: [S79](Specs/S79-AddDextAI.md) `AddDextAI` + `ChatStream` + SSE + `dext new ai-agent` (Hubs/MCP-bridge/RAG adiados).
- [x] **Gateway Lite (extras locais)**: [S83](Specs/S83-Gateway-Lite.md) Proxy path/host + JWT na borda + FixedWindow + trace (Redis/yaml/Hubs adiados).
- [x] **Async Parallel For**: [S94](Specs/S94-Async-Parallel-For.md) `For(From, To).Process` fluente.
- [x] **Async Timeout**: [S92](Specs/S92-Async-Timeout.md) `.Timeout(Ms)` fluente com `EAsyncTimeoutException`.
- [x] **Async Retry**: [S91](Specs/S91-Async-Retry.md) `.Retry(Count, DelayMs)` fluente em `TAsyncBuilder` (cancelamento nunca retentado).
- [x] **Async WhenAll / WhenAny**: [S88](Specs/S88-Async-WhenAll-WhenAny.md) fork/join sobre `ITask` (agregação tipada adiada).
- [x] **Migrations Composite FK**: [S90](Specs/S90-Migrations-Composite-FK.md) `ForeignKey` / `AddForeignKey` multi-coluna + codegen.
- [x] **Keyed DI (MVP)**: [S89](Specs/S89-Keyed-DI.md) `AddKeyedSingleton` / `GetRequiredKeyedService` (scoped keyed + atributos adiados).
- [x] **FastItoa (MVP escalar)**: [S29](Specs/S29-Simd-Fast-Itoa.md) writers Base-100 zero-alloc + `TByteSpan` / ValueConverters (batch desenrolado AVX2/NEON + gate UTF-8; packing SIMD adiado).


### Apostas ondas A–C (specs draft)
- [ ] **Observability Hub**: [S78](Specs/S78-Observability-Hub.md) APM local (estilo CodeSite/Datadog) sobre S03/S24/S27.
- [ ] **Cloud Object Storage & Serviços**: [S53](Specs/S53-Storage-ObjectStorage.md) S3-compatível + filas/e-mail/secrets.
- [ ] **AWS Lambda custom runtime**: [S80](Specs/S80-Dext-Lambda.md) bootstrap `provided.al2023` + CLI.
- [ ] **Dext.Mongo / Atlas**: [S81](Specs/S81-Dext-Mongo.md) API documental (não dialeto SQL).
- [ ] **Transactional Outbox + Idempotency**: [S85](Specs/S85-Transactional-Outbox.md).
- [x] **AddDextAI (DX de projeto, local)**: [S79](Specs/S79-AddDextAI.md) template + SSE; Hub/RAG ainda abertos.
- [ ] **Full-Text Search unificado**: [S82](Specs/S82-Dext-Search.md) multi-dialeto + fallback FTS5 + hybrid depois.
- [ ] **Servidor MCP do Dext Testing**: [S96](Specs/S96-Dext-Testing-MCP-Server.md) o runner de testes como ferramentas MCP (listar, executar, falhas, reexecutar) sobre o `Dext.AI.MCP`; ideia, com os casos em aberto listados.

### Onda E / plataforma
- [x] **Gateway Lite (local)**: [S83](Specs/S83-Gateway-Lite.md) JWT na borda; Redis/yaml/Hubs abertos.
- [x] **OData no DataAPI (local)**: [S84](Specs/S84-OData-DataAPI.md) `$count` + funções; CSDL aberto.
- [ ] **GraphQL**: camada thin só com demanda comprovada.
- [ ] **UI multi-renderer DSL**: [S86](Specs/S86-Dext-UI-DSL.md) fatia memory+VCL enviada; FMX/Skia/Web ainda abertos.
- [ ] **Dext Studio**: [S15](Specs/S15-Dext-Studio-IDE-Expert.md).
- [ ] **Aspire AppHost / Testcontainers-like**: ver [cloud-roadmap.md](roadmap/cloud-roadmap.md).
- [ ] **Microservices Mesh**: discovery e load balancing (além do Gateway Lite).
- [ ] **Proxy SOCKS5**: [S52](Specs/S52-Net-Proxy-Socks5.md).

---
*Last update: November 2026*
