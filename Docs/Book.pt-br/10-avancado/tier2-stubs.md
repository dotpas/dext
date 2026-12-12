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
| `TGrpcWebStub` | frames gRPC-Web com length-prefix (`WrapFrame`/`UnwrapFrame`) + reflection |
| `TTlsHotReloadStub` | watch de cert + reload por hash de conteúdo + `OnReloaded` |
| `THttp3Stub` | `Alt-Svc` / ALPN `h3` (engine QUIC ainda pending) |
| `TContractTestStub` | interações estilo pact, `Match`, round-trip JSON |
| `TDevTunnelStub` | leases `Reserve`/`Stop` + `LocalUrl` (sem control plane) |

Sockets QUIC live, watchers reais de certificado e tunnels hospedados ficam Cesar-gated / Ignore.
