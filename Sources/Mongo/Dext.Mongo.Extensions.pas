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
{  Created: 2026-11-15                                                      }
{                                                                           }
{  S81 — DI registration for Dext.Mongo.                                    }
{                                                                           }
{***************************************************************************}
unit Dext.Mongo.Extensions;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.TypInfo,
  Dext.DI.Interfaces,
  Dext.DI.Core,
  Dext.Mongo.Client,
  Dext.Mongo.Memory,
  Dext.Mongo.Wire;

type
  /// <summary>Service collection helpers for Mongo.</summary>
  TMongoServiceExtensions = class
  public
    /// <summary>
    ///   Registers <see cref="IMongoClient"/> with an in-memory store (tests / local).
    ///   Connection string is validated as mongodb / mongodb+srv.
    /// </summary>
    class function AddMongo(const AServices: IServiceCollection;
      const AConnectionString: string): IServiceCollection; overload; static;
    /// <summary>Registers <see cref="IMongoClient"/> with a custom document store.</summary>
    class function AddMongo(const AServices: IServiceCollection;
      const AConnectionString: string;
      const AStore: IMongoDocumentStore): IServiceCollection; overload; static;
    /// <summary>
    ///   Registers a wire-backed client using a mock OP_MSG transport (unit path).
    /// </summary>
    class function AddMongoWireMock(const AServices: IServiceCollection;
      const AConnectionString: string): IServiceCollection; static;
    /// <summary>
    ///   Registers a TCP/TLS wire client from the URI (live Atlas path; tests Ignore).
    /// </summary>
    class function AddMongoWire(const AServices: IServiceCollection;
      const AConnectionString: string): IServiceCollection; static;
  end;

implementation

class function TMongoServiceExtensions.AddMongo(const AServices: IServiceCollection;
  const AConnectionString: string): IServiceCollection;
begin
  Result := AddMongo(AServices, AConnectionString, TMemoryMongoStore.Create);
end;

class function TMongoServiceExtensions.AddMongo(const AServices: IServiceCollection;
  const AConnectionString: string; const AStore: IMongoDocumentStore): IServiceCollection;
var
  Store: IMongoDocumentStore;
  Client: TMongoClient;
begin
  if AServices = nil then
    raise EArgumentNilException.Create('AServices');
  Store := AStore;
  if Store = nil then
    Store := TMemoryMongoStore.Create;

  Client := TMongoClient.Create(AConnectionString, Store);
  AServices.AddSingleton(
    TServiceType.FromInterface(TypeInfo(IMongoClient)),
    Client);
  Result := AServices;
end;

class function TMongoServiceExtensions.AddMongoWireMock(
  const AServices: IServiceCollection;
  const AConnectionString: string): IServiceCollection;
var
  Transport: IMongoWireTransport;
begin
  Transport := TMockMongoWireTransport.Create;
  Result := AddMongo(AServices, AConnectionString, TWireMongoStore.Create(Transport));
end;

class function TMongoServiceExtensions.AddMongoWire(
  const AServices: IServiceCollection;
  const AConnectionString: string): IServiceCollection;
begin
  Result := AddMongo(AServices, AConnectionString,
    TWireMongoStore.CreateTcpFromUri(AConnectionString));
end;

end.
