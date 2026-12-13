{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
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
{  Created: 2026-11-16                                                      }
{                                                                           }
{  S53 — Vendor-neutral document DB (NoSQL) contracts.                      }
{                                                                           }
{***************************************************************************}
unit Dext.Cloud.DocumentDb;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  Dext.Threading.Async;

type
  /// <summary>One JSON document with optional partition key.</summary>
  TDextDocumentDbItem = record
    /// <summary>Document id (Cosmos <c>id</c> property).</summary>
    Id: string;
    /// <summary>Partition key value (string form).</summary>
    PartitionKey: string;
    /// <summary>Raw JSON body (must include <c>id</c> when upserting).</summary>
    Json: string;
  end;

  /// <summary>Schema-less document store surface (Cosmos NoSQL first).</summary>
  IDextDocumentDbProvider = interface
    ['{B7E4C910-2A5D-4F18-8E6B-91C0D3A4F772}']
    /// <summary>Creates or replaces a document (upsert).</summary>
    function UpsertAsync(const ADatabase, AContainer: string;
      const AItem: TDextDocumentDbItem): TAsyncBuilder<TDextDocumentDbItem>;
    /// <summary>Reads a document by id + partition key.</summary>
    function GetAsync(const ADatabase, AContainer, AId, APartitionKey: string)
      : TAsyncBuilder<TDextDocumentDbItem>;
    /// <summary>Deletes a document by id + partition key.</summary>
    function DeleteAsync(const ADatabase, AContainer, AId, APartitionKey: string)
      : TAsyncBuilder<Boolean>;
  end;

  /// <summary>Raised for document DB configuration or protocol errors.</summary>
  EDextDocumentDbException = class(Exception);

  /// <summary>Azure Cosmos DB NoSQL REST configuration (master key).</summary>
  TDextCosmosDbConfig = record
    /// <summary>Account name (subdomain of documents.azure.com).</summary>
    AccountName: string;
    /// <summary>Primary/secondary master key (Base64).</summary>
    MasterKey: string;
    /// <summary>Optional custom endpoint host (emulator: localhost:8081).</summary>
    Endpoint: string;
    /// <summary>x-ms-version header (default 2018-12-31).</summary>
    ApiVersion: string;
    UseSSL: Boolean;
    class function Default: TDextCosmosDbConfig; static;
    class function ForAccount(const AAccountName, AMasterKey: string): TDextCosmosDbConfig; static;
  end;

implementation

class function TDextCosmosDbConfig.Default: TDextCosmosDbConfig;
begin
  Result.AccountName := '';
  Result.MasterKey := '';
  Result.Endpoint := '';
  Result.ApiVersion := '2018-12-31';
  Result.UseSSL := True;
end;

class function TDextCosmosDbConfig.ForAccount(const AAccountName,
  AMasterKey: string): TDextCosmosDbConfig;
begin
  Result := Default;
  Result.AccountName := AAccountName;
  Result.MasterKey := AMasterKey;
end;

end.
