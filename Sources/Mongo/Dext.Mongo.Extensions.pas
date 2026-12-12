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
  Dext.Mongo.Memory;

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

end.
