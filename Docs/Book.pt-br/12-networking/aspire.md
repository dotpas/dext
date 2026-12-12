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

## Dashboard / spawn de processo

`TAspireProcessRuntime.TryStartProject` sobe o executável local do project quando existir. `DashboardHtml` devolve um HTML mínimo do grafo para DX local. Spawn Docker completo fica como follow-up atrás deste MVP.
