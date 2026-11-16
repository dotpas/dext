{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-11-15                                                      }
{                                                                           }
{  S82 — DI registration for Dext.Search.                                   }
{                                                                           }
{***************************************************************************}
unit Dext.Search.Extensions;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.TypInfo,
  Dext.DI.Interfaces,
  Dext.DI.Core,
  Dext.Search.Core;

type
  /// <summary>Service collection helpers for unified search.</summary>
  TSearchServiceExtensions = class
  public
    /// <summary>
    ///   Registers <see cref="IDextSearch"/> (and index). MVP always uses the
    ///   in-memory FTS fallback; <c>spSqliteFts5</c> is reserved.
    /// </summary>
    class function AddDextSearch(const AServices: IServiceCollection;
      AProvider: TDextSearchProvider = spAuto): IServiceCollection; static;
  end;

implementation

class function TSearchServiceExtensions.AddDextSearch(const AServices: IServiceCollection;
  AProvider: TDextSearchProvider): IServiceCollection;
var
  Engine: TMemorySearchEngine;
begin
  if AServices = nil then
    raise EArgumentNilException.Create('AServices');

  case AProvider of
    spAuto, spMemory:
      Engine := TMemorySearchEngine.Create;
    spSqliteFts5:
      raise Exception.Create(
        'SQLite FTS5 sidecar is reserved (S82). Use spMemory / spAuto for the MVP fallback.');
  else
    Engine := TMemorySearchEngine.Create;
  end;

  // Index is the same instance via IDextSearch.Index
  AServices.AddSingleton(
    TServiceType.FromInterface(TypeInfo(IDextSearch)),
    Engine);
  Result := AServices;
end;

end.
