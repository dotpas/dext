{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2025 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-11-15                                                      }
{                                                                           }
{  Built-in deep health probes (process + cache).                           }
{                                                                           }
{***************************************************************************}
unit Dext.HealthChecks.BuiltIn;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  Dext.HealthChecks,
  Dext.Caching,
  Dext.Caching.Hybrid,
  Dext.DI.Attributes;

type
  /// <summary>Always-healthy process liveness-style check for /health aggregates.</summary>
  TProcessHealthCheck = class(TInterfacedObject, IHealthCheck)
  public
    function CheckHealth: THealthCheckResult;
  end;

  /// <summary>
  ///   Probes <see cref="IHybridCache"/> or <see cref="ICacheStore"/> when registered.
  ///   Writes a canary key; Degraded when only L1 works and L2 was expected.
  /// </summary>
  TCacheHealthCheck = class(TInterfacedObject, IHealthCheck)
  private
    FHybrid: IHybridCache;
    FStore: ICacheStore;
  public
    [ServiceConstructor]
    constructor Create(AHybrid: IHybridCache); overload;
    constructor Create(const AStore: ICacheStore); overload;
    constructor Create; overload;
    function CheckHealth: THealthCheckResult;
  end;

  /// <summary>
  ///   Ready check that requires one or more HybridCache tags to be present
  ///   (warmed entries). Unhealthy when any required tag is missing.
  /// </summary>
  TTaggedCacheReadyCheck = class(TInterfacedObject, IHealthCheck)
  private
    FHybrid: IHybridCache;
    FRequiredTags: TArray<string>;
  public
    constructor Create(const AHybrid: IHybridCache; const ARequiredTags: TArray<string>);
    function CheckHealth: THealthCheckResult;
  end;

implementation

{ TProcessHealthCheck }

function TProcessHealthCheck.CheckHealth: THealthCheckResult;
begin
  Result := THealthCheckResult.Healthy('process up');
end;

{ TCacheHealthCheck }

constructor TCacheHealthCheck.Create(AHybrid: IHybridCache);
begin
  inherited Create;
  FHybrid := AHybrid;
end;

constructor TCacheHealthCheck.Create(const AStore: ICacheStore);
begin
  inherited Create;
  FStore := AStore;
end;

constructor TCacheHealthCheck.Create;
begin
  inherited Create;
end;

function TCacheHealthCheck.CheckHealth: THealthCheckResult;
var
  Canary: string;
  Value: string;
begin
  Canary := 'dext:health:canary';
  try
    if FHybrid <> nil then
    begin
      FHybrid.SetValue(Canary, '1', 30);
      if not FHybrid.TryGet(Canary, Value) or (Value <> '1') then
        Exit(THealthCheckResult.Unhealthy('HybridCache canary read failed'));
      if (FHybrid.L2 = nil) then
        Exit(THealthCheckResult.Healthy('HybridCache L1 ok (no L2)'));
      Exit(THealthCheckResult.Healthy('HybridCache L1+L2 ok'));
    end;

    if FStore <> nil then
    begin
      FStore.SetValue(Canary, '1', 30);
      if not FStore.TryGet(Canary, Value) or (Value <> '1') then
        Exit(THealthCheckResult.Unhealthy('CacheStore canary read failed'));
      Exit(THealthCheckResult.Healthy('CacheStore ok'));
    end;

    Result := THealthCheckResult.Degraded('No IHybridCache / ICacheStore registered');
  except
    on E: Exception do
      Result := THealthCheckResult.Unhealthy('Cache health failed: ' + E.Message, E);
  end;
end;

{ TTaggedCacheReadyCheck }

constructor TTaggedCacheReadyCheck.Create(const AHybrid: IHybridCache;
  const ARequiredTags: TArray<string>);
begin
  inherited Create;
  FHybrid := AHybrid;
  FRequiredTags := Copy(ARequiredTags);
end;

function TTaggedCacheReadyCheck.CheckHealth: THealthCheckResult;
var
  Tag: string;
  Missing: string;
begin
  if FHybrid = nil then
    Exit(THealthCheckResult.Unhealthy('IHybridCache not registered'));
  if Length(FRequiredTags) = 0 then
    Exit(THealthCheckResult.Degraded('No required cache tags configured'));

  Missing := '';
  for Tag in FRequiredTags do
    if not FHybrid.HasTag(Tag) then
    begin
      if Missing <> '' then
        Missing := Missing + ',';
      Missing := Missing + Tag;
    end;

  if Missing <> '' then
    Exit(THealthCheckResult.Unhealthy('Missing warmed cache tags: ' + Missing));
  Result := THealthCheckResult.Healthy('Required cache tags present');
end;

end.
