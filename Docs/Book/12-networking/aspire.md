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

## Dashboard / process spawn

`TAspireProcessRuntime.TryStartProject` starts a local project executable when present. `DashboardHtml` returns a minimal HTML overview of the graph for local DX. Full Docker spawn remains a follow-up behind this MVP.

See Wave E / cloud-native roadmap notes.
