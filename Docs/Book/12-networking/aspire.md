# Aspire AppHost scaffold

Local distributed topology without requiring Docker for the unit path. Model Redis / Postgres / Mongo resources and projects, inject connection strings, then run.

```pascal
uses Dext.Aspire;

Builder := TDistributedApplicationBuilder.Create;
Redis := Builder.AddRedis('cache');
Pg := Builder.AddPostgres('db');
Api := Builder.AddProject('api', 'MyApi.exe')
  .WithReference(Redis)
  .WithReference(Pg);

App := Builder.Build;
App.Run; // materializes the graph; process/dashboard MVP via TAspireProcessRuntime
```

`WithReference` injects `ConnectionStrings__*` and `services__*` style environment entries onto the project resource.

## CLI

```bash
dext new apphost MyTopo
```

## Dashboard / process + Docker spawn

`TAspireProcessRuntime.TryStartProject` starts a local project executable when present (`StartAllProjects` walks the graph). `TryStartDocker` builds `docker run ...` via `TAspireDockerSpec` and records it; pass `AExecute=True` only when a daemon is available (live tests Ignore). `DashboardHtml` lists resources and spawned process/docker rows.

```pascal
Spec := TAspireDockerSpec.Create('redis:7', 'cache').WithPort('6379:6379');
Rt.TryStartDocker(Spec, False); // dry-run unit path
```

See Wave E / cloud-native roadmap notes.
