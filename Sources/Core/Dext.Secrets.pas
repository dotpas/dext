{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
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
{                                                                           }
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-12-12                                                      }
{                                                                           }
{  S95 — IDextSecretStore contract + in-memory provider.                    }
{                                                                           }
{***************************************************************************}
unit Dext.Secrets;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.Generics.Collections,
  System.SyncObjs;

const
  /// <summary>Credential Manager target prefix for application secrets.</summary>
  DEXT_SECRET_TARGET_PREFIX = 'DextSecret/';
  /// <summary>
  ///   Credential Manager target prefix reserved for automated tests.
  ///   Unit tests must use this prefix only — never write under DEXT_SECRET_TARGET_PREFIX.
  /// </summary>
  DEXT_SECRET_TEST_TARGET_PREFIX = 'DextTestSecret/';

type
  /// <summary>Raised when a secret store operation fails or a required secret is missing.</summary>
  EDextSecretStoreException = class(Exception);

  /// <summary>
  ///   Vendor-neutral secret store (local CredMan now; cloud managers later).
  ///   Names are configuration-style keys (e.g. <c>Database:Password</c>) under a scope id.
  /// </summary>
  IDextSecretStore = interface
    ['{A7C3E91B-4D2F-4B8A-9E15-6F0D8C2A1B47}']
    /// <summary>Tries to read a secret by name.</summary>
    function TryGet(const Name: string; out Value: string): Boolean;
    /// <summary>Reads a secret by name; raises if missing.</summary>
    function Get(const Name: string): string;
    /// <summary>Creates or updates a secret.</summary>
    procedure SetValue(const Name, Value: string);
    /// <summary>Deletes a secret; returns True if it existed.</summary>
    function Delete(const Name: string): Boolean;
    /// <summary>Returns True when the named secret exists.</summary>
    function Exists(const Name: string): Boolean;
    /// <summary>Lists secret names in this scope (not values).</summary>
    function ListNames: TArray<string>;
    /// <summary>Scope / project id that namespaces this store.</summary>
    function GetScopeId: string;
  end;

  /// <summary>In-memory secret store for unit tests and non-Windows fallbacks.</summary>
  TMemorySecretStore = class(TInterfacedObject, IDextSecretStore)
  private
    FScopeId: string;
    FData: TDictionary<string, string>;
    FLock: TCriticalSection;
  public
    constructor Create(const ScopeId: string);
    destructor Destroy; override;

    function TryGet(const Name: string; out Value: string): Boolean;
    function Get(const Name: string): string;
    procedure SetValue(const Name, Value: string);
    function Delete(const Name: string): Boolean;
    function Exists(const Name: string): Boolean;
    function ListNames: TArray<string>;
    function GetScopeId: string;
  end;

  /// <summary>Builds a Credential Manager target name for a scope + key.</summary>
  function BuildDextSecretTargetName(const ScopeId, Name: string;
    UseTestPrefix: Boolean = False): string;

  /// <summary>Returns True when TargetName starts with the Dext test prefix.</summary>
  function IsDextSecretTestTarget(const TargetName: string): Boolean;

implementation

uses
  System.StrUtils;

function BuildDextSecretTargetName(const ScopeId, Name: string;
  UseTestPrefix: Boolean): string;
var
  Prefix: string;
  Scope: string;
begin
  if Trim(ScopeId) = '' then
    raise EDextSecretStoreException.Create('Secret store ScopeId cannot be empty.');
  if Trim(Name) = '' then
    raise EDextSecretStoreException.Create('Secret name cannot be empty.');

  if UseTestPrefix then
    Prefix := DEXT_SECRET_TEST_TARGET_PREFIX
  else
    Prefix := DEXT_SECRET_TARGET_PREFIX;

  Scope := Trim(ScopeId);
  // Keep keys hierarchical; forbid path injection into the target tree.
  if (Pos('/', Scope) > 0) or (Pos('\', Scope) > 0) then
    raise EDextSecretStoreException.Create('Secret store ScopeId cannot contain path separators.');

  Result := Prefix + Scope + '/' + Name;
end;

function IsDextSecretTestTarget(const TargetName: string): Boolean;
begin
  Result := StartsText(DEXT_SECRET_TEST_TARGET_PREFIX, TargetName);
end;

{ TMemorySecretStore }

constructor TMemorySecretStore.Create(const ScopeId: string);
begin
  inherited Create;
  if Trim(ScopeId) = '' then
    raise EDextSecretStoreException.Create('Secret store ScopeId cannot be empty.');
  FScopeId := Trim(ScopeId);
  FData := TDictionary<string, string>.Create;
  FLock := TCriticalSection.Create;
end;

destructor TMemorySecretStore.Destroy;
begin
  FLock.Free;
  FData.Free;
  inherited;
end;

function TMemorySecretStore.TryGet(const Name: string; out Value: string): Boolean;
begin
  FLock.Enter;
  try
    Result := FData.TryGetValue(Name, Value);
  finally
    FLock.Leave;
  end;
end;

function TMemorySecretStore.Get(const Name: string): string;
begin
  if not TryGet(Name, Result) then
    raise EDextSecretStoreException.CreateFmt('Secret "%s" was not found in scope "%s".',
      [Name, FScopeId]);
end;

procedure TMemorySecretStore.SetValue(const Name, Value: string);
begin
  if Trim(Name) = '' then
    raise EDextSecretStoreException.Create('Secret name cannot be empty.');
  FLock.Enter;
  try
    FData.AddOrSetValue(Name, Value);
  finally
    FLock.Leave;
  end;
end;

function TMemorySecretStore.Delete(const Name: string): Boolean;
begin
  FLock.Enter;
  try
    Result := FData.ContainsKey(Name);
    if Result then
      FData.Remove(Name);
  finally
    FLock.Leave;
  end;
end;

function TMemorySecretStore.Exists(const Name: string): Boolean;
begin
  FLock.Enter;
  try
    Result := FData.ContainsKey(Name);
  finally
    FLock.Leave;
  end;
end;

function TMemorySecretStore.ListNames: TArray<string>;
var
  Key: string;
  I: Integer;
begin
  FLock.Enter;
  try
    SetLength(Result, FData.Count);
    I := 0;
    for Key in FData.Keys do
    begin
      Result[I] := Key;
      Inc(I);
    end;
  finally
    FLock.Leave;
  end;
end;

function TMemorySecretStore.GetScopeId: string;
begin
  Result := FScopeId;
end;

end.
