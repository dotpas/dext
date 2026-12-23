{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2025 Cesar Romero & Dext Contributors             }
{                                                                           }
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
{           License.                                                        }
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-12-12                                                      }
{                                                                           }
{  Multi-instance rate-limit double (shared in-process store).              }
{                                                                           }
{***************************************************************************}
unit Dext.Distributed.RateLimit;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.SyncObjs,
  System.Diagnostics,
  Dext.Collections,
  Dext.Collections.Dict;

type
  /// <summary>Result of a distributed rate-limit attempt.</summary>
  TDistributedRateLimitResult = record
    Allowed: Boolean;
    Remaining: Integer;
    Limit: Integer;
    class function Allow(ARemaining, ALimit: Integer): TDistributedRateLimitResult; static;
    class function Deny(ALimit: Integer): TDistributedRateLimitResult; static;
  end;

  /// <summary>Shared counter store for multi-"node" rate limiting in tests.</summary>
  TSharedRateLimitStore = class
  private
    FLock: TCriticalSection;
    FCounts: IDictionary<string, Integer>;
    FWindowStart: IDictionary<string, Int64>;
  public
    constructor Create;
    destructor Destroy; override;
    function TryAcquire(const APartitionKey: string; ALimit, AWindowMs: Integer;
      out ARemaining: Integer): Boolean;
  end;

  /// <summary>
  ///   Redis multi-instance rate-limit stub: several limiter instances share one
  ///   <see cref="TSharedRateLimitStore"/> so caps apply cluster-wide in-process.
  /// </summary>
  TMemoryClusterRateLimiter = class(TInterfacedObject)
  private
    FStore: TSharedRateLimitStore;
    FOwnsStore: Boolean;
    FLimit: Integer;
    FWindowMs: Integer;
  public
    constructor Create(ALimit, AWindowMs: Integer); overload;
    constructor Create(AStore: TSharedRateLimitStore; ALimit, AWindowMs: Integer); overload;
    destructor Destroy; override;
    function TryAcquire(const APartitionKey: string): TDistributedRateLimitResult;
  end;

implementation

function MonoMs: Int64;
begin
  Result := TStopwatch.GetTimeStamp * 1000 div TStopwatch.Frequency;
end;

{ TDistributedRateLimitResult }

class function TDistributedRateLimitResult.Allow(ARemaining,
  ALimit: Integer): TDistributedRateLimitResult;
begin
  Result.Allowed := True;
  Result.Remaining := ARemaining;
  Result.Limit := ALimit;
end;

class function TDistributedRateLimitResult.Deny(ALimit: Integer): TDistributedRateLimitResult;
begin
  Result.Allowed := False;
  Result.Remaining := 0;
  Result.Limit := ALimit;
end;

{ TSharedRateLimitStore }

constructor TSharedRateLimitStore.Create;
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FCounts := TCollections.CreateDictionary<string, Integer>;
  FWindowStart := TCollections.CreateDictionary<string, Int64>;
end;

destructor TSharedRateLimitStore.Destroy;
begin
  FreeAndNil(FLock);
  inherited Destroy;
end;

function TSharedRateLimitStore.TryAcquire(const APartitionKey: string;
  ALimit, AWindowMs: Integer; out ARemaining: Integer): Boolean;
var
  Key: string;
  NowMs, StartMs: Int64;
  Count: Integer;
begin
  Key := APartitionKey;
  if Key = '' then
    Key := '_';
  if ALimit <= 0 then
  begin
    ARemaining := 0;
    Exit(False);
  end;
  if AWindowMs <= 0 then
    AWindowMs := 1000;
  NowMs := MonoMs;
  FLock.Enter;
  try
    if not FWindowStart.TryGetValue(Key, StartMs) or (NowMs - StartMs >= AWindowMs) then
    begin
      StartMs := NowMs;
      FWindowStart.AddOrSetValue(Key, StartMs);
      Count := 0;
    end
    else if not FCounts.TryGetValue(Key, Count) then
      Count := 0;

    if Count >= ALimit then
    begin
      ARemaining := 0;
      Exit(False);
    end;
    Inc(Count);
    FCounts.AddOrSetValue(Key, Count);
    ARemaining := ALimit - Count;
    Result := True;
  finally
    FLock.Leave;
  end;
end;

{ TMemoryClusterRateLimiter }

constructor TMemoryClusterRateLimiter.Create(ALimit, AWindowMs: Integer);
begin
  Create(TSharedRateLimitStore.Create, ALimit, AWindowMs);
  FOwnsStore := True;
end;

constructor TMemoryClusterRateLimiter.Create(AStore: TSharedRateLimitStore;
  ALimit, AWindowMs: Integer);
begin
  inherited Create;
  if AStore = nil then
    raise EArgumentNilException.Create('AStore');
  FStore := AStore;
  FOwnsStore := False;
  FLimit := ALimit;
  FWindowMs := AWindowMs;
end;

destructor TMemoryClusterRateLimiter.Destroy;
begin
  if FOwnsStore then
    FreeAndNil(FStore);
  inherited Destroy;
end;

function TMemoryClusterRateLimiter.TryAcquire(
  const APartitionKey: string): TDistributedRateLimitResult;
var
  Remaining: Integer;
begin
  if FStore.TryAcquire(APartitionKey, FLimit, FWindowMs, Remaining) then
    Result := TDistributedRateLimitResult.Allow(Remaining, FLimit)
  else
    Result := TDistributedRateLimitResult.Deny(FLimit);
end;

end.
