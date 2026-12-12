{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
unit DextDistributedTests;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  Dext.Assertions,
  Dext.Testing,
  Dext.Testing.Attributes,
  Dext.Distributed.Lock,
  Dext.Distributed.RateLimit;

type
  [TestFixture('Distributed Lock / RateLimit doubles')]
  TDextDistributedTests = class
  public
    [Test]
    procedure Lock_SecondAcquireFailsUntilRelease;
    [Test]
    procedure Lock_SharedStore_IsExclusiveAcrossInstances;
    [Test]
    procedure RateLimit_SharedStore_CapsAcrossInstances;
  end;

implementation

{ TDextDistributedTests }

procedure TDextDistributedTests.Lock_SecondAcquireFailsUntilRelease;
var
  Locks: IDistributedLock;
  H1, H2: IDistributedLockHandle;
begin
  Locks := TMemoryDistributedLock.Create;
  Dext.Assertions.Should(Locks.TryAcquire('res', 5000, H1)).BeTrue;
  Dext.Assertions.Should(H1.IsHeld).BeTrue;
  Dext.Assertions.Should(Locks.TryAcquire('res', 5000, H2)).BeFalse;
  H1.Release;
  Dext.Assertions.Should(Locks.TryAcquire('res', 5000, H2)).BeTrue;
  H2.Release;
end;

procedure TDextDistributedTests.Lock_SharedStore_IsExclusiveAcrossInstances;
var
  Store: TMemoryLockStore;
  A, B: IDistributedLock;
  HA, HB: IDistributedLockHandle;
begin
  Store := TMemoryLockStore.Create;
  try
    A := TMemoryDistributedLock.Create(Store);
    B := TMemoryDistributedLock.Create(Store);
    Dext.Assertions.Should(A.TryAcquire('k', 5000, HA)).BeTrue;
    Dext.Assertions.Should(B.TryAcquire('k', 5000, HB)).BeFalse;
    HA.Release;
    Dext.Assertions.Should(B.TryAcquire('k', 5000, HB)).BeTrue;
    HB.Release;
  finally
    // A/B released interfaces first via scope end — free store after
    A := nil;
    B := nil;
    Store.Free;
  end;
end;

procedure TDextDistributedTests.RateLimit_SharedStore_CapsAcrossInstances;
var
  Store: TSharedRateLimitStore;
  N1, N2: TMemoryClusterRateLimiter;
  R: TDistributedRateLimitResult;
begin
  Store := TSharedRateLimitStore.Create;
  N1 := TMemoryClusterRateLimiter.Create(Store, 3, 60000);
  N2 := TMemoryClusterRateLimiter.Create(Store, 3, 60000);
  try
    R := N1.TryAcquire('ip');
    Dext.Assertions.Should(R.Allowed).BeTrue;
    R := N2.TryAcquire('ip');
    Dext.Assertions.Should(R.Allowed).BeTrue;
    R := N1.TryAcquire('ip');
    Dext.Assertions.Should(R.Allowed).BeTrue;
    Dext.Assertions.Should(R.Remaining).Be(0);
    R := N2.TryAcquire('ip');
    Dext.Assertions.Should(R.Allowed).BeFalse;
  finally
    N1.Free;
    N2.Free;
    Store.Free;
  end;
end;

end.
