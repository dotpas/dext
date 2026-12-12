# Stubs Tier 2 (MVP)

Stubs in-process que fecham superfícies Tier 2 para testes unitários e scaffold. Não são backends de produção.

## Audit

```pascal
uses Dext.Audit;

Log := TMemoryAuditLogger.Create;
Log.Write('alice', 'order.create', 'orders/1', '{"total":10}');
```

## Saga (compensa na falha)

```pascal
uses Dext.Sagas;

Saga := TSagaCoordinator.Create;
Saga.AddStep('reserve',
  function: TSagaStepResult begin Result := ssrOk; end,
  procedure begin ReleaseStock; end);
Outcome := Saga.Run; // na falha roda compensações em ordem inversa
```

## Notifier

```pascal
uses Dext.Notifier;

N := TMemoryNotifier.Create;
N.Notify(nsInfo, 'Deploy', 'v1.1 ready');
```

## SBOM (formato CycloneDX)

```pascal
uses Dext.Sbom;

Sbom := TDextSbomBuilder.Create('my-app', '1.0.0');
Sbom.AddComponent('Dext.Core', '1.1.0');
Sbom.AddPackagesFromDir('packages');
Json := Sbom.ToJson;
```

## Stubs de protocolo / plataforma (`Dext.Tier2.Stubs`)

| Stub | Papel |
|------|-------|
| `TGrpcWebStub` | content-type gRPC-Web + wrap de frame + lista de reflection |
| `TTlsHotReloadStub` | contador de watch de certificado (`NotifyFileChanged`) |
| `THttp3Stub` | header `Alt-Svc` + flag de suporte da plataforma |
| `TContractTestStub` | lista de verify de interação consumer-driven |
| `TDevTunnelStub` | mint de `LocalUrl(Port)` (sem cloud) |
