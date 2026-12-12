# AddDextCloud

Unified DI registration for Dext cloud capabilities (Front 2 §7).

```pascal
uses Dext.Cloud;

// Local / unit path — in-memory doubles, no cloud account
TDextCloudServiceExtensions.AddDextCloud(Services);           // memory
TDextCloudServiceExtensions.AddDextCloud(Services, 'memory');

// Live profiles (credentials from env or options)
TDextCloudServiceExtensions.AddDextCloud(Services, 'minio');
TDextCloudServiceExtensions.AddDextCloud(Services, 'aws');
TDextCloudServiceExtensions.AddDextCloud(Services, 'azure');

TDextCloudServiceExtensions.AddDextCloud(Services,
  TDextCloudOptions.MinIO('key', 'secret', 'localhost:9000'));
```

Resolve the facade or individual providers:

```pascal
Cloud := TDextServices.GetRequiredService<IDextCloud>(Provider);
Cloud.Storage.UploadAsync(...);
```

## Template

```bash
dext new cloud MyCloud
dext new cloud MyCloud --profile memory
```

Scaffolds `AddDextCloud` plus `GET /cloud/ping`.

Live MinIO / Azurite / AWS smoke remains operator-gated.
