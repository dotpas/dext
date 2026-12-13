---
name: dext-aspire
description: Model local distributed topology with Dext.Aspire AppHost (Redis/Postgres/Mongo resources, WithReference, process/Docker spawn). Use for apphost scaffolds and local multi-service graphs.
---

# Aspire AppHost

Local distributed topology without requiring Docker on the unit path.

## Graph

```pascal
uses Dext.Aspire;

Builder := TDistributedApplicationBuilder.Create;
Redis := Builder.AddRedis('cache');
Pg := Builder.AddPostgres('db');
Api := Builder.AddProject('api', 'MyApi.exe')
  .WithReference(Redis)
  .WithReference(Pg);

App := Builder.Build;
App.Run; // materializes the graph
```

`WithReference` injects `ConnectionStrings__*` and `services__*` style env entries onto the project resource.

## Process / Docker spawn

```pascal
Rt.TryStartProject(...);           // local exe when present
Spec := TAspireDockerSpec.Create('redis:7', 'cache').WithPort('6379:6379');
Rt.TryStartDocker(Spec, False);    // dry-run unit path
// AExecute=True only when a daemon is available (live tests Ignore)
```

`DashboardHtml` lists resources and spawned process/docker rows.

## CLI

```bash
dext new apphost MyTopo
```

## Rules

- Unit path = in-memory graph + dry-run docker specs. Do not require a daemon in generated tests.
- Pair with `AddDextCloud('memory')` / Testcontainers memory runtime for providers.

## Refs

- Book `12-networking/aspire.md`
