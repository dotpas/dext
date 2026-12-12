# AddDextCloud

Registro DI unificado para capacidades cloud do Dext (Front 2 §7).

```pascal
uses Dext.Cloud;

// Caminho local / unitário — doubles em memória, sem conta cloud
TDextCloudServiceExtensions.AddDextCloud(Services);           // memory
TDextCloudServiceExtensions.AddDextCloud(Services, 'memory');

// Perfis live (credenciais via env ou options)
TDextCloudServiceExtensions.AddDextCloud(Services, 'minio');
TDextCloudServiceExtensions.AddDextCloud(Services, 'aws');
TDextCloudServiceExtensions.AddDextCloud(Services, 'azure');

TDextCloudServiceExtensions.AddDextCloud(Services,
  TDextCloudOptions.MinIO('key', 'secret', 'localhost:9000'));
```

Resolva a facade ou os providers:

```pascal
Cloud := TDextServices.GetRequiredService<IDextCloud>(Provider);
Cloud.Storage.UploadAsync(...);
```

## Template

```bash
dext new cloud MyCloud
dext new cloud MyCloud --profile memory
```

Gera `AddDextCloud` e `GET /cloud/ping`.

Smoke live MinIO / Azurite / AWS continua gated pelo operador.
