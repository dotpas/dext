{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2025 Cesar Romero & Dext Contributors             }
{                                                                           }
{           Licensed under the Apache License, Version 2.0 (the "License"); }
{           you may not use this file except in compliance with the License.}
{           You may obtain a copy of the License at                         }
{                                                                           }
{               http://www.apache.org/licenses/LICENSE-2.0                  }
{                                                                           }
{           Unless required by applicable law or agreed to in writing,      }
{           software distributed under the License is distributed on an     }
{           "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND,    }
{           either express or implied. See the License for the specific     }
{           language governing permissions and limitations under the        }
{                                                                           }
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-11-15                                                      }
{                                                                           }
{  HybridCache — L1 memory + optional L2 distributed store (.NET 9 style).  }
{                                                                           }
{***************************************************************************}
unit Dext.Caching.Hybrid;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.SyncObjs,
  System.TypInfo,
  Dext.Caching,
  Dext.Collections,
  Dext.Collections.Dict,
  Dext.DI.Interfaces,
  Dext.DI.Core,
  Dext.Logging.Tracing;

type
  /// <summary>Factory used when both L1 and L2 miss.</summary>
  THybridCacheFactory = reference to function: string;

  /// <summary>Stampede / factory counters for HybridCache.</summary>
  THybridCacheStampedeMetrics = record
    /// <summary>Times a waiting caller reused a value created by another thread.</summary>
    StampedeAvoided: Int64;
    /// <summary>Times the factory ran after both layers missed.</summary>
    FactoryRuns: Int64;
    /// <summary>Successful L1 or L2 hits without entering the create path.</summary>
    CacheHits: Int64;
  end;

  /// <summary>
  ///   Unified cache API: try L1 (memory), then L2 (Redis/custom), then factory.
  ///   Populates L1 (and L2 when present) on miss. Stampede-protected per key.
  /// </summary>
  IHybridCache = interface
    ['{A7B1D001-CA5E-4A11-9F01-ABCDEF000001}']
    /// <summary>Gets a value or creates it via factory (stampede-safe).</summary>
    function GetOrCreate(const AKey: string; const AFactory: THybridCacheFactory;
      ADurationSeconds: Integer = 60): string; overload;
    /// <summary>Gets or creates and associates cache tags for invalidation.</summary>
    function GetOrCreate(const AKey: string; const AFactory: THybridCacheFactory;
      const ATags: TArray<string>; ADurationSeconds: Integer = 60): string; overload;
    /// <summary>Tries L1 then L2 without creating.</summary>
    function TryGet(const AKey: string; out AValue: string): Boolean;
    /// <summary>Writes through L1 and L2.</summary>
    procedure SetValue(const AKey, AValue: string; ADurationSeconds: Integer = 60); overload;
    /// <summary>Writes through L1 and L2 and records tags.</summary>
    procedure SetValue(const AKey, AValue: string; const ATags: TArray<string>;
      ADurationSeconds: Integer = 60); overload;
    /// <summary>Removes from L1 and L2.</summary>
    procedure Remove(const AKey: string);
    /// <summary>Removes every key previously associated with <paramref name="ATag"/>.</summary>
    procedure InvalidateByTag(const ATag: string);
    /// <summary>True when at least one live key is associated with <paramref name="ATag"/>.</summary>
    function HasTag(const ATag: string): Boolean;
    /// <summary>Snapshot of stampede / hit counters.</summary>
    function GetStampedeMetrics: THybridCacheStampedeMetrics;
    /// <summary>L1 store (always present).</summary>
    function GetL1: ICacheStore;
    /// <summary>L2 store (nil when memory-only).</summary>
    function GetL2: ICacheStore;
    property L1: ICacheStore read GetL1;
    property L2: ICacheStore read GetL2;
  end;

  /// <summary>Default HybridCache implementation.</summary>
  THybridCache = class(TInterfacedObject, IHybridCache)
  private
    FL1: ICacheStore;
    FL2: ICacheStore;
    FLock: TCriticalSection;
    FKeyLocks: IDictionary<string, TCriticalSection>;
    FKeyTags: IDictionary<string, TArray<string>>;
    FTagKeys: IDictionary<string, TArray<string>>;
    FMetrics: THybridCacheStampedeMetrics;
    function LockFor(const AKey: string): TCriticalSection;
    procedure TrackTags(const AKey: string; const ATags: TArray<string>);
    procedure UntrackKey(const AKey: string);
  public
    /// <summary>
    ///   Creates a hybrid cache. When AL2 is nil, operates as L1-only.
    /// </summary>
    constructor Create(const AL1: ICacheStore = nil; const AL2: ICacheStore = nil);
    destructor Destroy; override;
    function GetOrCreate(const AKey: string; const AFactory: THybridCacheFactory;
      ADurationSeconds: Integer = 60): string; overload;
    function GetOrCreate(const AKey: string; const AFactory: THybridCacheFactory;
      const ATags: TArray<string>; ADurationSeconds: Integer = 60): string; overload;
    function TryGet(const AKey: string; out AValue: string): Boolean;
    procedure SetValue(const AKey, AValue: string; ADurationSeconds: Integer = 60); overload;
    procedure SetValue(const AKey, AValue: string; const ATags: TArray<string>;
      ADurationSeconds: Integer = 60); overload;
    procedure Remove(const AKey: string);
    procedure InvalidateByTag(const ATag: string);
    function HasTag(const ATag: string): Boolean;
    function GetStampedeMetrics: THybridCacheStampedeMetrics;
    function GetL1: ICacheStore;
    function GetL2: ICacheStore;
  end;

  /// <summary>DI helpers for HybridCache.</summary>
  THybridCacheExtensions = class
  public
    /// <summary>Registers memory-only HybridCache as singleton <see cref="IHybridCache"/>.</summary>
    class function AddHybridCache(const AServices: IServiceCollection;
      AMaxL1Size: Integer = 1000): IServiceCollection; overload; static;
    /// <summary>Registers HybridCache with an explicit L2 store (e.g. Redis).</summary>
    class function AddHybridCache(const AServices: IServiceCollection;
      const AL2: ICacheStore; AMaxL1Size: Integer = 1000): IServiceCollection; overload; static;
  end;

implementation

constructor THybridCache.Create(const AL1, AL2: ICacheStore);
begin
  inherited Create;
  if AL1 <> nil then
    FL1 := AL1
  else
    FL1 := TMemoryCacheStore.Create;
  FL2 := AL2;
  FLock := TCriticalSection.Create;
  FKeyLocks := TCollections.CreateDictionary<string, TCriticalSection>;
  FKeyTags := TCollections.CreateDictionary<string, TArray<string>>;
  FTagKeys := TCollections.CreateDictionary<string, TArray<string>>;
  FMetrics := Default(THybridCacheStampedeMetrics);
end;

destructor THybridCache.Destroy;
var
  Key: string;
  Section: TCriticalSection;
begin
  for Key in FKeyLocks.Keys do
  begin
    Section := FKeyLocks[Key];
    Section.Free;
  end;
  FreeAndNil(FLock);
  inherited Destroy;
end;

function THybridCache.LockFor(const AKey: string): TCriticalSection;
begin
  FLock.Enter;
  try
    if not FKeyLocks.TryGetValue(AKey, Result) then
    begin
      Result := TCriticalSection.Create;
      FKeyLocks.AddOrSetValue(AKey, Result);
    end;
  finally
    FLock.Leave;
  end;
end;

procedure THybridCache.TrackTags(const AKey: string; const ATags: TArray<string>);
var
  Tag: string;
  Keys: TArray<string>;
  I: Integer;
  Found: Boolean;
begin
  if Length(ATags) = 0 then
    Exit;
  FLock.Enter;
  try
    UntrackKey(AKey);
    FKeyTags.AddOrSetValue(AKey, Copy(ATags));
    for Tag in ATags do
    begin
      if Tag = '' then
        Continue;
      if not FTagKeys.TryGetValue(Tag, Keys) then
        SetLength(Keys, 0);
      Found := False;
      for I := 0 to High(Keys) do
        if SameText(Keys[I], AKey) then
        begin
          Found := True;
          Break;
        end;
      if not Found then
      begin
        SetLength(Keys, Length(Keys) + 1);
        Keys[High(Keys)] := AKey;
      end;
      FTagKeys.AddOrSetValue(Tag, Keys);
    end;
  finally
    FLock.Leave;
  end;
end;

procedure THybridCache.UntrackKey(const AKey: string);
var
  Tags: TArray<string>;
  Tag: string;
  Keys, Kept: TArray<string>;
  I: Integer;
begin
  // Caller must hold FLock when needed; InvalidateByTag / TrackTags coordinate.
  if not FKeyTags.TryGetValue(AKey, Tags) then
    Exit;
  FKeyTags.Remove(AKey);
  for Tag in Tags do
  begin
    if not FTagKeys.TryGetValue(Tag, Keys) then
      Continue;
    SetLength(Kept, 0);
    for I := 0 to High(Keys) do
      if not SameText(Keys[I], AKey) then
      begin
        SetLength(Kept, Length(Kept) + 1);
        Kept[High(Kept)] := Keys[I];
      end;
    if Length(Kept) = 0 then
      FTagKeys.Remove(Tag)
    else
      FTagKeys.AddOrSetValue(Tag, Kept);
  end;
end;

function THybridCache.GetL1: ICacheStore;
begin
  Result := FL1;
end;

function THybridCache.GetL2: ICacheStore;
begin
  Result := FL2;
end;

function THybridCache.TryGet(const AKey: string; out AValue: string): Boolean;
begin
  Result := FL1.TryGet(AKey, AValue);
  if Result then
    Exit;
  if FL2 = nil then
    Exit(False);
  Result := FL2.TryGet(AKey, AValue);
  if Result then
    FL1.SetValue(AKey, AValue, 60); // promote to L1 with short default
end;

procedure THybridCache.SetValue(const AKey, AValue: string; ADurationSeconds: Integer);
begin
  SetValue(AKey, AValue, nil, ADurationSeconds);
end;

procedure THybridCache.SetValue(const AKey, AValue: string; const ATags: TArray<string>;
  ADurationSeconds: Integer);
begin
  if ADurationSeconds <= 0 then
    ADurationSeconds := 60;
  FL1.SetValue(AKey, AValue, ADurationSeconds);
  if FL2 <> nil then
    FL2.SetValue(AKey, AValue, ADurationSeconds);
  if Length(ATags) = 0 then
  begin
    FLock.Enter;
    try
      UntrackKey(AKey);
    finally
      FLock.Leave;
    end;
  end
  else
    TrackTags(AKey, ATags);
end;

procedure THybridCache.Remove(const AKey: string);
begin
  FL1.Remove(AKey);
  if FL2 <> nil then
    FL2.Remove(AKey);
  FLock.Enter;
  try
    UntrackKey(AKey);
  finally
    FLock.Leave;
  end;
end;

procedure THybridCache.InvalidateByTag(const ATag: string);
var
  Keys: TArray<string>;
  Key: string;
  Snapshot: TArray<string>;
begin
  if ATag = '' then
    Exit;
  FLock.Enter;
  try
    if not FTagKeys.TryGetValue(ATag, Keys) then
      Exit;
    Snapshot := Copy(Keys);
  finally
    FLock.Leave;
  end;
  for Key in Snapshot do
    Remove(Key);
end;

function THybridCache.HasTag(const ATag: string): Boolean;
var
  Keys: TArray<string>;
begin
  if ATag = '' then
    Exit(False);
  FLock.Enter;
  try
    Result := FTagKeys.TryGetValue(ATag, Keys) and (Length(Keys) > 0);
  finally
    FLock.Leave;
  end;
end;

function THybridCache.GetStampedeMetrics: THybridCacheStampedeMetrics;
begin
  FLock.Enter;
  try
    Result := FMetrics;
  finally
    FLock.Leave;
  end;
end;

function THybridCache.GetOrCreate(const AKey: string; const AFactory: THybridCacheFactory;
  ADurationSeconds: Integer): string;
begin
  Result := GetOrCreate(AKey, AFactory, nil, ADurationSeconds);
end;

function THybridCache.GetOrCreate(const AKey: string; const AFactory: THybridCacheFactory;
  const ATags: TArray<string>; ADurationSeconds: Integer): string;
var
  KeyLock: TCriticalSection;
  Span: TSpan;
begin
  if AKey = '' then
    raise EArgumentException.Create('Cache key is required');
  if not Assigned(AFactory) then
    raise EArgumentNilException.Create('AFactory');
  if ADurationSeconds <= 0 then
    ADurationSeconds := 60;

  if TryGet(AKey, Result) then
  begin
    FLock.Enter;
    try
      Inc(FMetrics.CacheHits);
    finally
      FLock.Leave;
    end;
    Exit;
  end;

  KeyLock := LockFor(AKey);
  KeyLock.Enter;
  try
    // double-check after acquiring lock (stampede protection)
    if TryGet(AKey, Result) then
    begin
      FLock.Enter;
      try
        Inc(FMetrics.StampedeAvoided);
      finally
        FLock.Leave;
      end;
      Exit;
    end;

    Span := TTracer.BeginSpan('HybridCache.GetOrCreate', 'CACHE');
    try
      Span.SetAttribute('cache.key', AKey);
      Span.SetAttribute('cache.hit', False);
      Result := AFactory();
      SetValue(AKey, Result, ATags, ADurationSeconds);
      FLock.Enter;
      try
        Inc(FMetrics.FactoryRuns);
      finally
        FLock.Leave;
      end;
    finally
      Span.Finish;
    end;
  finally
    KeyLock.Leave;
  end;
end;

{ THybridCacheExtensions }

class function THybridCacheExtensions.AddHybridCache(const AServices: IServiceCollection;
  AMaxL1Size: Integer): IServiceCollection;
begin
  Result := AddHybridCache(AServices, nil, AMaxL1Size);
end;

class function THybridCacheExtensions.AddHybridCache(const AServices: IServiceCollection;
  const AL2: ICacheStore; AMaxL1Size: Integer): IServiceCollection;
var
  L2: ICacheStore;
  MaxSize: Integer;
  Cache: THybridCache;
begin
  if AServices = nil then
    raise EArgumentNilException.Create('AServices');
  L2 := AL2;
  MaxSize := AMaxL1Size;
  if MaxSize <= 0 then
    MaxSize := 1000;
  Cache := THybridCache.Create(TMemoryCacheStore.Create(MaxSize), L2);
  AServices.AddSingleton(
    TServiceType.FromInterface(TypeInfo(IHybridCache)),
    Cache);
  Result := AServices;
end;

end.
