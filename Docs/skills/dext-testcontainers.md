---
name: dext-testcontainers
description: Start Testcontainers-like memory runtimes (Postgres, Redis, MinIO, Mongo) without Docker for unit tests. Use when scaffolding integration-shaped tests.
---

# Testcontainers-like (memory runtime)

Container definitions + memory runtime that assigns ephemeral ports **without Docker**.

## Start a preset

```pascal
uses Dext.Testing.Containers;

Runtime := TMemoryContainerRuntime.Create;
Container := Runtime.Start(
  TDextContainerImages.Postgres
    .WithEnv('POSTGRES_PASSWORD', 'secret')
    .WaitingFor(TImmediateWaitStrategy.Create));

Conn := Container.ConnectionString;
Host := Container.Host;
Port := Container.GetMappedPort(5432);
Container.Stop;
```

## Builder

```pascal
Builder := TDextContainerBuilder.Create('postgres:16')
  .WithEnv('POSTGRES_USER', 'dext')
  .WithExposedPort(5432)
  .WithConnectionStringTemplate('postgres://{user}:{password}@{host}:{port}/{database}')
  .WaitingFor(TImmediateWaitStrategy.Create);
```

## Presets

| Helper | Intent |
|--------|--------|
| `TDextContainerImages.Postgres` | Postgres defaults |
| `TDextContainerImages.Redis` | Redis |
| `TDextContainerImages.Minio` | MinIO |
| `TDextContainerImages.Mongo` | MongoDB |

States: `csCreated` → `csStarting` → `csRunning` / `csStopped` / `csFailed`.

## Rules

- Default for agents: **memory runtime**. Docker-backed `IDextContainerRuntime` is a later swap.
- Live cloud emulators: Book `08-testing/external-cloud-resources.md` + skill `dext-cloud`.

## Refs

- Book `08-testing/test-containers.md`
