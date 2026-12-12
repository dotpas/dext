{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
unit DextHybridCacheTests;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  Dext.Assertions,
  Dext.Testing,
  Dext.Testing.Attributes,
  Dext.Caching,
  Dext.Caching.Hybrid,
  Dext.HealthChecks,
  Dext.HealthChecks.BuiltIn;

type
  [TestFixture('Dext HybridCache & Health')]
  TDextHybridCacheTests = class
  public
    [Test]
    procedure GetOrCreate_PopulatesL1_AndReturnsCached;
    [Test]
    procedure L2_PromotesToL1_OnHit;
    [Test]
    procedure Health_DegradedFactory_AndProcessCheck;
    [Test]
    procedure CacheHealthCheck_WithHybrid_IsHealthy;
    [Test]
    procedure InvalidateByTag_RemovesTaggedKeys;
    [Test]
    procedure TaggedReadyCheck_RequiresWarmedTags;
    [Test]
    procedure StampedeMetrics_CountHitsAndFactoryRuns;
  end;

implementation

{ TDextHybridCacheTests }

procedure TDextHybridCacheTests.GetOrCreate_PopulatesL1_AndReturnsCached;
var
  Cache: IHybridCache;
  Calls: Integer;
  Value: string;
begin
  Calls := 0;
  Cache := THybridCache.Create;
  Value := Cache.GetOrCreate('k1',
    function: string
    begin
      Inc(Calls);
      Result := 'v1';
    end, 60);
  Dext.Assertions.Should(Value).Be('v1');
  Value := Cache.GetOrCreate('k1',
    function: string
    begin
      Inc(Calls);
      Result := 'v2';
    end, 60);
  Dext.Assertions.Should(Value).Be('v1');
  Dext.Assertions.Should(Calls).Be(1);
end;

procedure TDextHybridCacheTests.L2_PromotesToL1_OnHit;
var
  L1: ICacheStore;
  L2: ICacheStore;
  Cache: IHybridCache;
  Value: string;
begin
  L1 := TMemoryCacheStore.Create;
  L2 := TMemoryCacheStore.Create;
  L2.SetValue('promo', 'from-l2', 60);
  Cache := THybridCache.Create(L1, L2);
  Dext.Assertions.Should(Cache.TryGet('promo', Value)).BeTrue;
  Dext.Assertions.Should(Value).Be('from-l2');
  Dext.Assertions.Should(L1.TryGet('promo', Value)).BeTrue;
end;

procedure TDextHybridCacheTests.Health_DegradedFactory_AndProcessCheck;
var
  Res: THealthCheckResult;
  Check: IHealthCheck;
begin
  Res := THealthCheckResult.Degraded('slow dependency');
  Dext.Assertions.Should(Ord(Res.Status)).Be(Ord(Degraded));
  Check := TProcessHealthCheck.Create;
  Res := Check.CheckHealth;
  Dext.Assertions.Should(Ord(Res.Status)).Be(Ord(Healthy));
end;

procedure TDextHybridCacheTests.CacheHealthCheck_WithHybrid_IsHealthy;
var
  Hybrid: IHybridCache;
  Check: IHealthCheck;
  Res: THealthCheckResult;
begin
  Hybrid := THybridCache.Create;
  Check := TCacheHealthCheck.Create(Hybrid);
  Res := Check.CheckHealth;
  Dext.Assertions.Should(Ord(Res.Status)).Be(Ord(Healthy));
end;

procedure TDextHybridCacheTests.InvalidateByTag_RemovesTaggedKeys;
var
  Cache: IHybridCache;
  Value: string;
begin
  Cache := THybridCache.Create;
  Cache.SetValue('a', '1', ['products', 'catalog']);
  Cache.SetValue('b', '2', ['catalog']);
  Cache.SetValue('c', '3', ['other']);
  Dext.Assertions.Should(Cache.HasTag('catalog')).BeTrue;
  Cache.InvalidateByTag('catalog');
  Dext.Assertions.Should(Cache.TryGet('a', Value)).BeFalse;
  Dext.Assertions.Should(Cache.TryGet('b', Value)).BeFalse;
  Dext.Assertions.Should(Cache.TryGet('c', Value)).BeTrue;
  Dext.Assertions.Should(Cache.HasTag('catalog')).BeFalse;
  Dext.Assertions.Should(Cache.HasTag('other')).BeTrue;
end;

procedure TDextHybridCacheTests.TaggedReadyCheck_RequiresWarmedTags;
var
  Cache: IHybridCache;
  Check: IHealthCheck;
  Res: THealthCheckResult;
begin
  Cache := THybridCache.Create;
  Check := TTaggedCacheReadyCheck.Create(Cache, ['ready', 'warm']);
  Res := Check.CheckHealth;
  Dext.Assertions.Should(Ord(Res.Status)).Be(Ord(Unhealthy));
  Cache.SetValue('k1', 'v', ['ready']);
  Res := Check.CheckHealth;
  Dext.Assertions.Should(Ord(Res.Status)).Be(Ord(Unhealthy));
  Cache.SetValue('k2', 'v', ['warm']);
  Res := Check.CheckHealth;
  Dext.Assertions.Should(Ord(Res.Status)).Be(Ord(Healthy));
end;

procedure TDextHybridCacheTests.StampedeMetrics_CountHitsAndFactoryRuns;
var
  Cache: IHybridCache;
  Metrics: THybridCacheStampedeMetrics;
  Calls: Integer;
begin
  Calls := 0;
  Cache := THybridCache.Create;
  Cache.GetOrCreate('m1',
    function: string
    begin
      Inc(Calls);
      Result := 'x';
    end, ['m']);
  Cache.GetOrCreate('m1',
    function: string
    begin
      Inc(Calls);
      Result := 'y';
    end);
  Metrics := Cache.GetStampedeMetrics;
  Dext.Assertions.Should(Calls).Be(1);
  Dext.Assertions.Should(Metrics.FactoryRuns).Be(1);
  Dext.Assertions.Should(Metrics.CacheHits).Be(1);
end;

end.
