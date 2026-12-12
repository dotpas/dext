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
  Dext.Search.Core,
  Dext.Search.Sqlite;

type
  /// <summary>Service collection helpers for unified search.</summary>
  TSearchServiceExtensions = class
  public
    /// <summary>
    ///   Registers <see cref="IDextSearch"/>. <c>spAuto</c>/<c>spMemory</c> use
    ///   the in-memory fallback; <c>spSqliteFts5</c> requires
    ///   <see cref="AddDextSearchSqlite"/>.
    /// </summary>
    class function AddDextSearch(const AServices: IServiceCollection;
      AProvider: TDextSearchProvider = spAuto): IServiceCollection; overload; static;
    /// <summary>Registers the local SQLite FTS5 sidecar at <paramref name="ADbPath"/>.</summary>
    class function AddDextSearchSqlite(const AServices: IServiceCollection;
      const ADbPath: string): IServiceCollection; static;
    /// <summary>
    ///   Registers search with an explicit provider. For <c>spSqliteFts5</c>,
    ///   <paramref name="ASqlitePath"/> is required.
    /// </summary>
    class function AddDextSearch(const AServices: IServiceCollection;
      AProvider: TDextSearchProvider; const ASqlitePath: string): IServiceCollection; overload; static;
  end;

implementation

class function TSearchServiceExtensions.AddDextSearch(const AServices: IServiceCollection;
  AProvider: TDextSearchProvider): IServiceCollection;
begin
  Result := AddDextSearch(AServices, AProvider, '');
end;

class function TSearchServiceExtensions.AddDextSearchSqlite(const AServices: IServiceCollection;
  const ADbPath: string): IServiceCollection;
begin
  Result := AddDextSearch(AServices, spSqliteFts5, ADbPath);
end;

class function TSearchServiceExtensions.AddDextSearch(const AServices: IServiceCollection;
  AProvider: TDextSearchProvider; const ASqlitePath: string): IServiceCollection;
var
  Instance: TObject;
begin
  if AServices = nil then
    raise EArgumentNilException.Create('AServices');

  case AProvider of
    spAuto, spMemory:
      Instance := TMemorySearchEngine.Create;
    spSqliteFts5:
      begin
        if Trim(ASqlitePath) = '' then
          raise EArgumentException.Create(
            'spSqliteFts5 requires a database path — use AddDextSearchSqlite or pass ASqlitePath');
        Instance := TSqliteFts5SearchEngine.Create(ASqlitePath);
      end;
  else
    Instance := TMemorySearchEngine.Create;
  end;

  AServices.AddSingleton(
    TServiceType.FromInterface(TypeInfo(IDextSearch)),
    Instance);
  Result := AServices;
end;

end.
