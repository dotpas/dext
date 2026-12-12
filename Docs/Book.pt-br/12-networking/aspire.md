# Scaffold Aspire AppHost

Topologia distribuída local sem exigir Docker no unit path. Modele recursos Redis / Postgres / Mongo e projects, injete connection strings e rode.

```pascal
uses Dext.Aspire;

Builder := TDistributedApplicationBuilder.Create;
Redis := Builder.AddRedis('cache');
Pg := Builder.AddPostgres('db');
Api := Builder.AddProject('api', 'MyApi.exe')
  .WithReference(Redis)
  .WithReference(Pg);

App := Builder.Build;
App.Run; // materializa o grafo; MVP de processo/dashboard via TAspireProcessRuntime
```

`WithReference` injeta entradas de ambiente no estilo `ConnectionStrings__*` e `services__*` no project resource.

## CLI

```bash
dext new apphost MyTopo
```

## Dashboard / spawn de processo + Docker

`TAspireProcessRuntime.TryStartProject` sobe o executável local (`StartAllProjects` percorre o grafo). `TryStartDocker` monta `docker run ...` via `TAspireDockerSpec` e registra; use `AExecute=True` só com daemon (testes live Ignore). `DashboardHtml` lista resources e linhas process/docker.

```pascal
Spec := TAspireDockerSpec.Create('redis:7', 'cache').WithPort('6379:6379');
Rt.TryStartDocker(Spec, False); // dry-run no unit path
```
