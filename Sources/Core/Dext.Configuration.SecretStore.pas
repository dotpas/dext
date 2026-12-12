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
{  S95 — Configuration provider backed by IDextSecretStore (S67 layer).     }
{                                                                           }
{***************************************************************************}
unit Dext.Configuration.SecretStore;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  Dext.Configuration.Interfaces,
  Dext.Configuration.Core,
  Dext.Secrets;

type
  /// <summary>
  ///   Loads named secrets from an <c>IDextSecretStore</c> into the configuration tree.
  /// </summary>
  TSecretStoreConfigurationProvider = class(TConfigurationProvider)
  private
    FStore: IDextSecretStore;
    FOptional: Boolean;
  public
    constructor Create(const Store: IDextSecretStore; Optional: Boolean = True);
    procedure Load; override;
    property Store: IDextSecretStore read FStore;
  end;

  /// <summary>Configuration source for <c>IDextSecretStore</c>.</summary>
  TSecretStoreConfigurationSource = class(TInterfacedObject, IConfigurationSource)
  private
    FStore: IDextSecretStore;
    FOptional: Boolean;
  public
    constructor Create(const Store: IDextSecretStore; Optional: Boolean = True); overload;
    /// <summary>
    ///   Builds a Windows Credential Manager store for ScopeId.
    ///   On non-Windows platforms, builds an empty memory store when Optional.
    /// </summary>
    constructor Create(const ScopeId: string; Optional: Boolean = True;
      UseTestPrefix: Boolean = False); overload;
    function Build(Builder: IConfigurationBuilder): IConfigurationProvider;
  end;

  /// <summary>Fluent helpers for adding secret-store configuration sources.</summary>
  TDextConfigurationSecretStoreExtensions = record helper for TDextConfiguration
  public
    function AddSecretStore(const Store: IDextSecretStore;
      Optional: Boolean = True): TDextConfiguration; overload;
    function AddWindowsCredentialSecrets(const ScopeId: string;
      Optional: Boolean = True): TDextConfiguration; overload;
  end;

implementation

uses
  Dext.Secrets.Windows.CredentialManager;

{ TSecretStoreConfigurationProvider }

constructor TSecretStoreConfigurationProvider.Create(const Store: IDextSecretStore;
  Optional: Boolean);
begin
  inherited Create;
  if Store = nil then
    raise EDextSecretStoreException.Create('IDextSecretStore cannot be nil.');
  FStore := Store;
  FOptional := Optional;
end;

procedure TSecretStoreConfigurationProvider.Load;
var
  Names: TArray<string>;
  Name, Value: string;
begin
  ClearData;
  try
    Names := FStore.ListNames;
    for Name in Names do
      if FStore.TryGet(Name, Value) then
        FData.AddOrSetValue(Name, Value);
  except
    on E: Exception do
    begin
      if FOptional then
        Exit
      else
        raise EConfigurationException.CreateFmt(
          'Failed to load secrets from scope "%s": %s',
          [FStore.GetScopeId, E.Message]);
    end;
  end;
end;

{ TSecretStoreConfigurationSource }

constructor TSecretStoreConfigurationSource.Create(const Store: IDextSecretStore;
  Optional: Boolean);
begin
  inherited Create;
  if Store = nil then
    raise EDextSecretStoreException.Create('IDextSecretStore cannot be nil.');
  FStore := Store;
  FOptional := Optional;
end;

constructor TSecretStoreConfigurationSource.Create(const ScopeId: string;
  Optional: Boolean; UseTestPrefix: Boolean);
begin
  inherited Create;
  FOptional := Optional;
{$IFDEF MSWINDOWS}
  FStore := TWindowsCredentialSecretStore.Create(ScopeId, UseTestPrefix);
{$ELSE}
  if not Optional then
    raise EDextSecretStoreException.Create(
      'Windows Credential Manager secret store is only available on Windows.');
  FStore := TMemorySecretStore.Create(ScopeId);
{$ENDIF}
end;

function TSecretStoreConfigurationSource.Build(Builder: IConfigurationBuilder): IConfigurationProvider;
begin
  Result := TSecretStoreConfigurationProvider.Create(FStore, FOptional);
end;

{ TDextConfigurationSecretStoreExtensions }

function TDextConfigurationSecretStoreExtensions.AddSecretStore(
  const Store: IDextSecretStore; Optional: Boolean): TDextConfiguration;
begin
  Result := Add(TSecretStoreConfigurationSource.Create(Store, Optional));
end;

function TDextConfigurationSecretStoreExtensions.AddWindowsCredentialSecrets(
  const ScopeId: string; Optional: Boolean): TDextConfiguration;
begin
  Result := Add(TSecretStoreConfigurationSource.Create(ScopeId, Optional, False));
end;

end.
