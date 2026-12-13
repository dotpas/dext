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
{  Created: 2026-12-12                                                      }
{                                                                           }
{  Aspire-style AppHost scaffold (resource graph + env injection).          }
{  Does not spawn Docker/processes — unit/local topology only.              }
{                                                                           }
{***************************************************************************}
unit Dext.Aspire.AppHost;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.Classes,
  Dext.Collections,
  Dext.Collections.Dict;

type
  TAppHostResourceKind = (ahrContainer, ahrProject, ahrRedis, ahrPostgres, ahrMongo);

  /// <summary>Named resource in the AppHost graph.</summary>
  IAppHostResource = interface
    ['{7C030301-30E5-4B11-9C01-ABCDEF007C03}']
    function GetName: string;
    function GetKind: TAppHostResourceKind;
    function GetConnectionString: string;
    procedure SetConnectionString(const AValue: string);
    property Name: string read GetName;
    property Kind: TAppHostResourceKind read GetKind;
    property ConnectionString: string read GetConnectionString write SetConnectionString;
  end;

  /// <summary>Executable project resource with env bag for references.</summary>
  IAppHostProjectResource = interface(IAppHostResource)
    ['{7C030302-30E5-4B11-9C01-ABCDEF007C03}']
    function GetExecutable: string;
    function GetEnvironment: IDictionary<string, string>;
    function WithReference(const AResource: IAppHostResource): IAppHostProjectResource;
    property Executable: string read GetExecutable;
    property Environment: IDictionary<string, string> read GetEnvironment;
  end;

  /// <summary>Built topology: resources + materialized service env.</summary>
  IDistributedApplication = interface
    ['{7C030303-30E5-4B11-9C01-ABCDEF007C03}']
    function GetResources: IList<IAppHostResource>;
    /// <summary>Materializes connection/env injection; returns resource count.</summary>
    function Run: Integer;
    property Resources: IList<IAppHostResource> read GetResources;
  end;

  /// <summary>Fluent builder inspired by .NET Aspire AppHost.</summary>
  TDistributedApplicationBuilder = class
  private
    FResources: IList<IAppHostResource>;
    FProjects: IList<IAppHostProjectResource>;
  public
    constructor Create;
    function AddRedis(const AName: string;
      const AConnectionString: string = ''): IAppHostResource;
    function AddPostgres(const AName: string;
      const AConnectionString: string = ''): IAppHostResource;
    function AddMongo(const AName: string;
      const AConnectionString: string = ''): IAppHostResource;
    function AddProject(const AName, AExecutable: string): IAppHostProjectResource;
    function Build: IDistributedApplication;
  end;

implementation

type
  TAppHostResource = class(TInterfacedObject, IAppHostResource)
  private
    FName: string;
    FKind: TAppHostResourceKind;
    FConnectionString: string;
  public
    constructor Create(const AName: string; AKind: TAppHostResourceKind;
      const AConnectionString: string);
    function GetName: string;
    function GetKind: TAppHostResourceKind;
    function GetConnectionString: string;
    procedure SetConnectionString(const AValue: string);
  end;

  TAppHostProjectResource = class(TAppHostResource, IAppHostProjectResource)
  private
    FExecutable: string;
    FEnvironment: IDictionary<string, string>;
  public
    constructor Create(const AName, AExecutable: string);
    function GetExecutable: string;
    function GetEnvironment: IDictionary<string, string>;
    function WithReference(const AResource: IAppHostResource): IAppHostProjectResource;
  end;

  TDistributedApplication = class(TInterfacedObject, IDistributedApplication)
  private
    FResources: IList<IAppHostResource>;
    FProjects: IList<IAppHostProjectResource>;
  public
    constructor Create(const AResources: IList<IAppHostResource>;
      const AProjects: IList<IAppHostProjectResource>);
    function GetResources: IList<IAppHostResource>;
    function Run: Integer;
  end;

function KindToken(AKind: TAppHostResourceKind): string;
begin
  case AKind of
    ahrRedis: Result := 'redis';
    ahrPostgres: Result := 'postgres';
    ahrMongo: Result := 'mongo';
    ahrProject: Result := 'project';
  else
    Result := 'container';
  end;
end;

function DefaultConn(AKind: TAppHostResourceKind; const AName: string): string;
begin
  case AKind of
    ahrRedis:
      Result := Format('localhost:6379,name=%s', [AName]);
    ahrPostgres:
      Result := Format('Host=localhost;Database=%s;Username=postgres;Password=postgres', [AName]);
    ahrMongo:
      Result := Format('mongodb://localhost:27017/%s', [AName]);
  else
    Result := '';
  end;
end;

{ TAppHostResource }

constructor TAppHostResource.Create(const AName: string; AKind: TAppHostResourceKind;
  const AConnectionString: string);
begin
  inherited Create;
  if AName = '' then
    raise EArgumentException.Create('AName is required');
  FName := AName;
  FKind := AKind;
  if AConnectionString <> '' then
    FConnectionString := AConnectionString
  else
    FConnectionString := DefaultConn(AKind, AName);
end;

function TAppHostResource.GetName: string;
begin
  Result := FName;
end;

function TAppHostResource.GetKind: TAppHostResourceKind;
begin
  Result := FKind;
end;

function TAppHostResource.GetConnectionString: string;
begin
  Result := FConnectionString;
end;

procedure TAppHostResource.SetConnectionString(const AValue: string);
begin
  FConnectionString := AValue;
end;

{ TAppHostProjectResource }

constructor TAppHostProjectResource.Create(const AName, AExecutable: string);
begin
  inherited Create(AName, ahrProject, '');
  if AExecutable = '' then
    raise EArgumentException.Create('AExecutable is required');
  FExecutable := AExecutable;
  FEnvironment := TCollections.CreateDictionary<string, string>;
end;

function TAppHostProjectResource.GetExecutable: string;
begin
  Result := FExecutable;
end;

function TAppHostProjectResource.GetEnvironment: IDictionary<string, string>;
begin
  Result := FEnvironment;
end;

function TAppHostProjectResource.WithReference(
  const AResource: IAppHostResource): IAppHostProjectResource;
var
  Key: string;
begin
  if AResource = nil then
    raise EArgumentNilException.Create('AResource');
  Key := Format('ConnectionStrings__%s', [AResource.Name]);
  FEnvironment.AddOrSetValue(Key, AResource.ConnectionString);
  FEnvironment.AddOrSetValue(
    Format('services__%s__%s__0', [AResource.Name, KindToken(AResource.Kind)]),
    AResource.ConnectionString);
  Result := Self;
end;

{ TDistributedApplication }

constructor TDistributedApplication.Create(const AResources: IList<IAppHostResource>;
  const AProjects: IList<IAppHostProjectResource>);
begin
  inherited Create;
  FResources := AResources;
  FProjects := AProjects;
end;

function TDistributedApplication.GetResources: IList<IAppHostResource>;
begin
  Result := FResources;
end;

function TDistributedApplication.Run: Integer;
begin
  // Scaffold: materialize graph only (no process/Docker spawn).
  Result := FResources.Count;
end;

{ TDistributedApplicationBuilder }

constructor TDistributedApplicationBuilder.Create;
begin
  inherited Create;
  FResources := TCollections.CreateList<IAppHostResource>;
  FProjects := TCollections.CreateList<IAppHostProjectResource>;
end;

function TDistributedApplicationBuilder.AddRedis(const AName,
  AConnectionString: string): IAppHostResource;
begin
  Result := TAppHostResource.Create(AName, ahrRedis, AConnectionString);
  FResources.Add(Result);
end;

function TDistributedApplicationBuilder.AddPostgres(const AName,
  AConnectionString: string): IAppHostResource;
begin
  Result := TAppHostResource.Create(AName, ahrPostgres, AConnectionString);
  FResources.Add(Result);
end;

function TDistributedApplicationBuilder.AddMongo(const AName,
  AConnectionString: string): IAppHostResource;
begin
  Result := TAppHostResource.Create(AName, ahrMongo, AConnectionString);
  FResources.Add(Result);
end;

function TDistributedApplicationBuilder.AddProject(const AName,
  AExecutable: string): IAppHostProjectResource;
begin
  Result := TAppHostProjectResource.Create(AName, AExecutable);
  FResources.Add(Result);
  FProjects.Add(Result);
end;

function TDistributedApplicationBuilder.Build: IDistributedApplication;
begin
  Result := TDistributedApplication.Create(FResources, FProjects);
end;

end.
