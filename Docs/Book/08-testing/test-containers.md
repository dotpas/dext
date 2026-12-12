# Testcontainers-like (memory runtime)

Container definitions and a **memory runtime** that assigns ephemeral ports without Docker. Presets for Postgres, Redis, MinIO, and Mongo.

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

## Builder API

```pascal
Builder := TDextContainerBuilder.Create('postgres:16')
  .WithEnv('POSTGRES_USER', 'dext')
  .WithExposedPort(5432)
  .WithConnectionStringTemplate('postgres://{user}:{password}@{host}:{port}/{database}')
  .WaitingFor(TImmediateWaitStrategy.Create);
```

## Presets

| Helper | Image intent |
|--------|--------------|
| `TDextContainerImages.Postgres` | Postgres with user/password/database defaults |
| `TDextContainerImages.Redis` | Redis |
| `TDextContainerImages.Minio` | MinIO |
| `TDextContainerImages.Mongo` | MongoDB |

States: `csCreated` → `csStarting` → `csRunning` / `csStopped` / `csFailed`. Docker-backed runtime remains a later swap behind `IDextContainerRuntime`.

Live cloud emulator guidance: [External cloud resources](external-cloud-resources.md).
