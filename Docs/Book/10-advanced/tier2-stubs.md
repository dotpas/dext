# Tier 2 stubs (MVP)

In-process stubs that close Tier 2 surfaces for unit tests and scaffolding. They are not production backends.

## Audit

```pascal
uses Dext.Audit;

Log := TMemoryAuditLogger.Create;
Log.Write('alice', 'order.create', 'orders/1', '{"total":10}');
```

## Saga (compensate on fail)

```pascal
uses Dext.Sagas;

Saga := TSagaCoordinator.Create;
Saga.AddStep('reserve',
  function: TSagaStepResult begin Result := ssrOk; end,
  procedure begin ReleaseStock; end);
Outcome := Saga.Run; // on failure runs compensations in reverse
```

## Notifier

```pascal
uses Dext.Notifier;

N := TMemoryNotifier.Create;
N.Notify(nsInfo, 'Deploy', 'v1.1 ready');
```

## SBOM (CycloneDX-shaped)

```pascal
uses Dext.Sbom;

Sbom := TDextSbomBuilder.Create('my-app', '1.0.0');
Sbom.AddComponent('Dext.Core', '1.1.0');
Sbom.AddPackagesFromDir('packages');
Json := Sbom.ToJson;
```

## Protocol / platform stubs (`Dext.Tier2.Stubs`)

| Stub | Role |
|------|------|
| `TGrpcWebStub` | Length-prefixed gRPC-Web frames (`WrapFrame`/`UnwrapFrame`) + reflection catalog |
| `TTlsHotReloadStub` | Cert path watch + content-hash reload + `OnReloaded` callback |
| `THttp3Stub` | `Alt-Svc` / ALPN `h3` connection info (QUIC engine still pending) |
| `TContractTestStub` | Pact-like interactions, `Match`, JSON round-trip |
| `TDevTunnelStub` | `Reserve`/`Stop` leases + `LocalUrl` (no cloud control plane) |

Live QUIC sockets, real cert file watchers, and hosted tunnels stay Cesar-gated / Ignore.
