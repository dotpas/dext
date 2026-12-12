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
{  S95 — DI helpers for IDextSecretStore.                                   }
{                                                                           }
{***************************************************************************}
unit Dext.Secrets.Extensions;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  Dext.DI.Interfaces,
  Dext.Secrets;

type
  /// <summary>Registers <c>IDextSecretStore</c> with the service collection.</summary>
  TDextSecretStoreServicesHelper = record helper for TDextServices
  public
    function AddSecretStore(const Store: IDextSecretStore): TDextServices;
    function AddWindowsCredentialSecretStore(const ScopeId: string;
      UseTestPrefix: Boolean = False): TDextServices;
  end;

implementation

uses
  Dext.DI.Core,
  Dext.Secrets.Windows.CredentialManager;

{ TDextSecretStoreServicesHelper }

function TDextSecretStoreServicesHelper.AddSecretStore(
  const Store: IDextSecretStore): TDextServices;
begin
  if Store = nil then
    raise EDextSecretStoreException.Create('IDextSecretStore cannot be nil.');
  Result := AddSingleton<IDextSecretStore>(Store);
end;

function TDextSecretStoreServicesHelper.AddWindowsCredentialSecretStore(
  const ScopeId: string; UseTestPrefix: Boolean): TDextServices;
var
  Scope: string;
  TestPrefix: Boolean;
begin
  Scope := ScopeId;
  TestPrefix := UseTestPrefix;
  Result := AddSingleton<IDextSecretStore, TWindowsCredentialSecretStore>(
    function(Provider: IServiceProvider): TObject
    begin
      Result := TWindowsCredentialSecretStore.Create(Scope, TestPrefix);
    end);
end;

end.
