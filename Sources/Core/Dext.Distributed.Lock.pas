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
{  Distributed lock contract + in-process RedLock-style double.             }
{                                                                           }
{***************************************************************************}
unit Dext.Distributed.Lock;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.SyncObjs,
  System.Diagnostics,
  Dext.Collections,
  Dext.Collections.Dict,
  Dext.Types.UUID;

type
  /// <summary>Held lock lease; release explicitly or via refcount drop.</summary>
  IDistributedLockHandle = interface
    ['{D15C0101-2222-4333-8444-55556666D101}']
    function GetKey: string;
    function GetToken: string;
    function IsHeld: Boolean;
    procedure Release;
    property Key: string read GetKey;
    property Token: string read GetToken;
  end;

  /// <summary>Acquire short-lived distributed locks (Redis RedLock-shaped).</summary>
  IDistributedLock = interface
    ['{D15C0102-2222-4333-8444-55556666D102}']
    function TryAcquire(const AKey: string; ATtlMs: Integer;
      out AHandle: IDistributedLockHandle): Boolean;
  end;

  /// <summary>Process-local lock store shared by memory lock instances.</summary>
  TMemoryLockStore = class
  private
    FLock: TCriticalSection;
    FEntries: IDictionary<string, string>; // key → token
    FExpiry: IDictionary<string, Int64>;   // key → expiry ticks
  public
    constructor Create;
    destructor Destroy; override;
    function TryAcquire(const AKey, AToken: string; ATtlMs: Integer): Boolean;
    function Release(const AKey, AToken: string): Boolean;
    function IsHeld(const AKey, AToken: string): Boolean;
  end;

  /// <summary>In-process RedLock double for unit tests (no Redis).</summary>
  TMemoryDistributedLock = class(TInterfacedObject, IDistributedLock)
  private
    FStore: TMemoryLockStore;
    FOwnsStore: Boolean;
  public
    constructor Create; overload;
    constructor Create(AStore: TMemoryLockStore); overload;
    destructor Destroy; override;
    function TryAcquire(const AKey: string; ATtlMs: Integer;
      out AHandle: IDistributedLockHandle): Boolean;
  end;

implementation

type
  TMemoryLockHandle = class(TInterfacedObject, IDistributedLockHandle)
  private
    FStore: TMemoryLockStore;
    FKey: string;
    FToken: string;
    FReleased: Boolean;
  public
    constructor Create(AStore: TMemoryLockStore; const AKey, AToken: string);
    destructor Destroy; override;
    function GetKey: string;
    function GetToken: string;
    function IsHeld: Boolean;
    procedure Release;
  end;

function MonoMs: Int64;
begin
  Result := TStopwatch.GetTimeStamp * 1000 div TStopwatch.Frequency;
end;

{ TMemoryLockStore }

constructor TMemoryLockStore.Create;
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FEntries := TCollections.CreateDictionary<string, string>;
  FExpiry := TCollections.CreateDictionary<string, Int64>;
end;

destructor TMemoryLockStore.Destroy;
begin
  FreeAndNil(FLock);
  inherited Destroy;
end;

function TMemoryLockStore.TryAcquire(const AKey, AToken: string;
  ATtlMs: Integer): Boolean;
var
  Existing: string;
  Exp: Int64;
  NowMs: Int64;
begin
  if AKey = '' then
    Exit(False);
  if ATtlMs <= 0 then
    ATtlMs := 1000;
  NowMs := MonoMs;
  FLock.Enter;
  try
    if FEntries.TryGetValue(AKey, Existing) then
    begin
      Exp := FExpiry[AKey];
      if Exp > NowMs then
        Exit(False);
      // expired — steal
    end;
    FEntries.AddOrSetValue(AKey, AToken);
    FExpiry.AddOrSetValue(AKey, NowMs + ATtlMs);
    Result := True;
  finally
    FLock.Leave;
  end;
end;

function TMemoryLockStore.Release(const AKey, AToken: string): Boolean;
var
  Existing: string;
begin
  Result := False;
  FLock.Enter;
  try
    if FEntries.TryGetValue(AKey, Existing) and (Existing = AToken) then
    begin
      FEntries.Remove(AKey);
      FExpiry.Remove(AKey);
      Result := True;
    end;
  finally
    FLock.Leave;
  end;
end;

function TMemoryLockStore.IsHeld(const AKey, AToken: string): Boolean;
var
  Existing: string;
  Exp: Int64;
begin
  FLock.Enter;
  try
    if not FEntries.TryGetValue(AKey, Existing) then
      Exit(False);
    if Existing <> AToken then
      Exit(False);
    Exp := FExpiry[AKey];
    Result := Exp > MonoMs;
  finally
    FLock.Leave;
  end;
end;

{ TMemoryLockHandle }

constructor TMemoryLockHandle.Create(AStore: TMemoryLockStore;
  const AKey, AToken: string);
begin
  inherited Create;
  FStore := AStore;
  FKey := AKey;
  FToken := AToken;
  FReleased := False;
end;

destructor TMemoryLockHandle.Destroy;
begin
  Release;
  inherited Destroy;
end;

function TMemoryLockHandle.GetKey: string;
begin
  Result := FKey;
end;

function TMemoryLockHandle.GetToken: string;
begin
  Result := FToken;
end;

function TMemoryLockHandle.IsHeld: Boolean;
begin
  Result := (not FReleased) and FStore.IsHeld(FKey, FToken);
end;

procedure TMemoryLockHandle.Release;
begin
  if FReleased then
    Exit;
  FReleased := True;
  FStore.Release(FKey, FToken);
end;

{ TMemoryDistributedLock }

constructor TMemoryDistributedLock.Create;
begin
  inherited Create;
  FStore := TMemoryLockStore.Create;
  FOwnsStore := True;
end;

constructor TMemoryDistributedLock.Create(AStore: TMemoryLockStore);
begin
  inherited Create;
  if AStore = nil then
    raise EArgumentNilException.Create('AStore');
  FStore := AStore;
  FOwnsStore := False;
end;

destructor TMemoryDistributedLock.Destroy;
begin
  if FOwnsStore then
    FreeAndNil(FStore);
  inherited Destroy;
end;

function TMemoryDistributedLock.TryAcquire(const AKey: string; ATtlMs: Integer;
  out AHandle: IDistributedLockHandle): Boolean;
var
  Token: string;
begin
  AHandle := nil;
  Token := StringReplace(TUUID.NewV7.ToString, '-', '', [rfReplaceAll]);
  Result := FStore.TryAcquire(AKey, Token, ATtlMs);
  if Result then
    AHandle := TMemoryLockHandle.Create(FStore, AKey, Token);
end;

end.
