---
name: dext-tier2
description: Use Tier 2 MVP stubs — audit, saga, notifier, SBOM, gRPC-Web/TLS/HTTP3/contract/tunnel. Use for scaffolding and unit tests, not production backends.
---

# Tier 2 stubs (MVP)

In-process stubs that close Tier 2 surfaces for tests and scaffolding. **Not** production backends.

## Audit / saga / notifier / SBOM

```pascal
uses Dext.Audit, Dext.Sagas, Dext.Notifier, Dext.Sbom;

Log := TMemoryAuditLogger.Create;
Log.Write('alice', 'order.create', 'orders/1', '{"total":10}');

Saga := TSagaCoordinator.Create;
Saga.AddStep('reserve',
  function: TSagaStepResult begin Result := ssrOk; end,
  procedure begin ReleaseStock; end);
Outcome := Saga.Run; // failure → compensations reverse order

N := TMemoryNotifier.Create;
N.Notify(nsInfo, 'Deploy', 'v1.1 ready');

Sbom := TDextSbomBuilder.Create('my-app', '1.0.0');
Sbom.AddComponent('Dext.Core', '1.1.0');
Sbom.AddPackagesFromDir('packages');
Json := Sbom.ToJson;
```

## Protocol / platform stubs (`Dext.Tier2.Stubs`)

| Stub | Role |
|------|------|
| `TGrpcWebStub` | Length-prefixed gRPC-Web frames + reflection catalog |
| `TTlsHotReloadStub` | Cert path watch + content-hash reload + `OnReloaded` |
| `THttp3Stub` | `Alt-Svc` / ALPN `h3` info (QUIC engine pending) |
| `TContractTestStub` | Pact-like interactions, `Match`, JSON round-trip |
| `TDevTunnelStub` | `Reserve`/`Stop` leases + `LocalUrl` |

## Rules

- Generate against these types for unit coverage; do not invent live QUIC / hosted tunnel APIs.
- Live QUIC, real cert watchers, hosted tunnels = Cesar-gated / Ignore.

## Refs

- Book `10-advanced/tier2-stubs.md`
