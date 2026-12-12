# Testcontainers-like (runtime em memória)

Definições de container e um **runtime em memória** que atribui portas efêmeras sem Docker. Presets para Postgres, Redis, MinIO e Mongo.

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

## API do builder

```pascal
Builder := TDextContainerBuilder.Create('postgres:16')
  .WithEnv('POSTGRES_USER', 'dext')
  .WithExposedPort(5432)
  .WithConnectionStringTemplate('postgres://{user}:{password}@{host}:{port}/{database}')
  .WaitingFor(TImmediateWaitStrategy.Create);
```

## Presets

| Helper | Intenção da image |
|--------|-------------------|
| `TDextContainerImages.Postgres` | Postgres com user/password/database padrão |
| `TDextContainerImages.Redis` | Redis |
| `TDextContainerImages.Minio` | MinIO |
| `TDextContainerImages.Mongo` | MongoDB |

Estados: `csCreated` → `csStarting` → `csRunning` / `csStopped` / `csFailed`. Runtime com Docker fica como troca posterior atrás de `IDextContainerRuntime`.

Orientação de emuladores cloud: [Recursos cloud externos](recursos-cloud-externos.md).
