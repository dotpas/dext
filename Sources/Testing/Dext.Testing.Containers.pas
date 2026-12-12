{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2025 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-12-12                                                      }
{                                                                           }
{  Testcontainers-like DX: container defs + memory runtime (no Docker).     }
{                                                                           }
{***************************************************************************}
unit Dext.Testing.Containers;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  Dext.Collections,
  Dext.Collections.Dict;

type
  /// <summary>Lifecycle state of a managed test container.</summary>
  TDextContainerState = (
    csCreated,
    csStarting,
    csRunning,
    csStopped,
    csFailed
  );

  /// <summary>One running container handle.</summary>
  IDextContainer = interface
    ['{7C010101-2222-4333-8444-555566667C01}']
    function GetId: string;
    function GetImage: string;
    function GetState: TDextContainerState;
    function GetHost: string;
    function GetMappedPort(AContainerPort: Integer): Integer;
    function GetEnv(const AName: string): string;
    /// <summary>Connection hint (e.g. postgres URI); empty when unknown.</summary>
    function GetConnectionString: string;
    procedure Stop;
    property Id: string read GetId;
    property Image: string read GetImage;
    property State: TDextContainerState read GetState;
    property Host: string read GetHost;
    property ConnectionString: string read GetConnectionString;
  end;

  /// <summary>Wait until the container is ready for clients.</summary>
  IDextWaitStrategy = interface
    ['{7C010102-2222-4333-8444-555566667C02}']
    function WaitUntilReady(const AContainer: IDextContainer;
      ATimeoutMs: Integer): Boolean;
  end;

  /// <summary>Fluent builder for a container definition.</summary>
  TDextContainerBuilder = record
  private
    FImage: string;
    FEnv: IDictionary<string, string>;
    FPorts: IDictionary<Integer, Integer>; // container → preferred host (0 = ephemeral)
    FWait: IDextWaitStrategy;
    FConnectionTemplate: string;
  public
    class function Create(const AImage: string): TDextContainerBuilder; static;
    function WithEnv(const AName, AValue: string): TDextContainerBuilder;
    function WithExposedPort(AContainerPort: Integer;
      AHostPort: Integer = 0): TDextContainerBuilder;
    function WaitingFor(const AWait: IDextWaitStrategy): TDextContainerBuilder;
    function WithConnectionStringTemplate(const ATemplate: string): TDextContainerBuilder;
    property Image: string read FImage;
    property Env: IDictionary<string, string> read FEnv;
    property Ports: IDictionary<Integer, Integer> read FPorts;
    property Wait: IDextWaitStrategy read FWait;
    property ConnectionTemplate: string read FConnectionTemplate;
  end;

  /// <summary>Starts containers (Docker later; memory double for unit tests).</summary>
  IDextContainerRuntime = interface
    ['{7C010103-2222-4333-8444-555566667C03}']
    function Start(const ABuilder: TDextContainerBuilder): IDextContainer;
  end;

  /// <summary>Immediate-ready wait (tests / when no probe needed).</summary>
  TImmediateWaitStrategy = class(TInterfacedObject, IDextWaitStrategy)
  public
    function WaitUntilReady(const AContainer: IDextContainer;
      ATimeoutMs: Integer): Boolean;
  end;

  /// <summary>
  ///   In-process runtime: no Docker. Assigns ephemeral host ports and marks
  ///   containers running. Use for unit tests of the DX surface.
  /// </summary>
  TMemoryContainerRuntime = class(TInterfacedObject, IDextContainerRuntime)
  private
    FNextPort: Integer;
    FNextId: Integer;
  public
    constructor Create(APortBase: Integer = 39000);
    function Start(const ABuilder: TDextContainerBuilder): IDextContainer;
  end;

  /// <summary>Common image presets (connection templates for local doubles).</summary>
  TDextContainerImages = record
  public
    class function Postgres(const AUser: string = 'dext';
      const APassword: string = 'dext'; const ADatabase: string = 'dext'): TDextContainerBuilder; static;
    class function Redis: TDextContainerBuilder; static;
    class function Minio: TDextContainerBuilder; static;
    class function Mongo: TDextContainerBuilder; static;
  end;

implementation

type
  TMemoryContainer = class(TInterfacedObject, IDextContainer)
  private
    FId: string;
    FImage: string;
    FState: TDextContainerState;
    FHost: string;
    FMapped: IDictionary<Integer, Integer>;
    FEnv: IDictionary<string, string>;
    FConnection: string;
  public
    constructor Create(const AId, AImage, AHost: string;
      const AMapped: IDictionary<Integer, Integer>;
      const AEnv: IDictionary<string, string>;
      const AConnection: string);
    function GetId: string;
    function GetImage: string;
    function GetState: TDextContainerState;
    function GetHost: string;
    function GetMappedPort(AContainerPort: Integer): Integer;
    function GetEnv(const AName: string): string;
    function GetConnectionString: string;
    procedure Stop;
  end;

function EnvLookup(const AEnv: IDictionary<string, string>; const AName: string): string;
begin
  if (AEnv = nil) or not AEnv.TryGetValue(AName, Result) then
    Result := '';
end;

function ExpandTemplate(const ATemplate, AHost: string;
  const AMapped: IDictionary<Integer, Integer>;
  const AEnv: IDictionary<string, string>): string;
var
  Port: Integer;
  Pair: TPair<Integer, Integer>;
begin
  Result := ATemplate;
  Result := StringReplace(Result, '{host}', AHost, [rfReplaceAll, rfIgnoreCase]);
  Port := 0;
  for Pair in AMapped do
  begin
    Port := Pair.Value;
    Break;
  end;
  Result := StringReplace(Result, '{port}', IntToStr(Port), [rfReplaceAll, rfIgnoreCase]);
  Result := StringReplace(Result, '{user}', EnvLookup(AEnv, 'POSTGRES_USER'), [rfReplaceAll, rfIgnoreCase]);
  Result := StringReplace(Result, '{password}', EnvLookup(AEnv, 'POSTGRES_PASSWORD'), [rfReplaceAll, rfIgnoreCase]);
  Result := StringReplace(Result, '{database}', EnvLookup(AEnv, 'POSTGRES_DB'), [rfReplaceAll, rfIgnoreCase]);
  Result := StringReplace(Result, '{access}', EnvLookup(AEnv, 'MINIO_ROOT_USER'), [rfReplaceAll, rfIgnoreCase]);
  Result := StringReplace(Result, '{secret}', EnvLookup(AEnv, 'MINIO_ROOT_PASSWORD'), [rfReplaceAll, rfIgnoreCase]);
end;

{ TImmediateWaitStrategy }

function TImmediateWaitStrategy.WaitUntilReady(const AContainer: IDextContainer;
  ATimeoutMs: Integer): Boolean;
begin
  Result := (AContainer <> nil) and (AContainer.State = csRunning);
end;

{ TDextContainerBuilder }

class function TDextContainerBuilder.Create(const AImage: string): TDextContainerBuilder;
begin
  Result.FImage := AImage;
  Result.FEnv := TCollections.CreateDictionary<string, string>;
  Result.FPorts := TCollections.CreateDictionary<Integer, Integer>;
  Result.FWait := TImmediateWaitStrategy.Create;
  Result.FConnectionTemplate := '';
end;

function TDextContainerBuilder.WithEnv(const AName, AValue: string): TDextContainerBuilder;
begin
  FEnv.AddOrSetValue(AName, AValue);
  Result := Self;
end;

function TDextContainerBuilder.WithExposedPort(AContainerPort, AHostPort: Integer): TDextContainerBuilder;
begin
  FPorts.AddOrSetValue(AContainerPort, AHostPort);
  Result := Self;
end;

function TDextContainerBuilder.WaitingFor(const AWait: IDextWaitStrategy): TDextContainerBuilder;
begin
  if AWait <> nil then
    FWait := AWait;
  Result := Self;
end;

function TDextContainerBuilder.WithConnectionStringTemplate(
  const ATemplate: string): TDextContainerBuilder;
begin
  FConnectionTemplate := ATemplate;
  Result := Self;
end;

{ TMemoryContainer }

constructor TMemoryContainer.Create(const AId, AImage, AHost: string;
  const AMapped: IDictionary<Integer, Integer>;
  const AEnv: IDictionary<string, string>;
  const AConnection: string);
begin
  inherited Create;
  FId := AId;
  FImage := AImage;
  FHost := AHost;
  FMapped := AMapped;
  FEnv := AEnv;
  FConnection := AConnection;
  FState := csRunning;
end;

function TMemoryContainer.GetId: string;
begin
  Result := FId;
end;

function TMemoryContainer.GetImage: string;
begin
  Result := FImage;
end;

function TMemoryContainer.GetState: TDextContainerState;
begin
  Result := FState;
end;

function TMemoryContainer.GetHost: string;
begin
  Result := FHost;
end;

function TMemoryContainer.GetMappedPort(AContainerPort: Integer): Integer;
begin
  if not FMapped.TryGetValue(AContainerPort, Result) then
    Result := 0;
end;

function TMemoryContainer.GetEnv(const AName: string): string;
begin
  if not FEnv.TryGetValue(AName, Result) then
    Result := '';
end;

function TMemoryContainer.GetConnectionString: string;
begin
  Result := FConnection;
end;

procedure TMemoryContainer.Stop;
begin
  FState := csStopped;
end;

{ TMemoryContainerRuntime }

constructor TMemoryContainerRuntime.Create(APortBase: Integer);
begin
  inherited Create;
  FNextPort := APortBase;
  FNextId := 1;
end;

function TMemoryContainerRuntime.Start(
  const ABuilder: TDextContainerBuilder): IDextContainer;
var
  Mapped: IDictionary<Integer, Integer>;
  Pair: TPair<Integer, Integer>;
  HostPort: Integer;
  Id: string;
  Conn: string;
  Container: TMemoryContainer;
begin
  if ABuilder.Image = '' then
    raise EArgumentException.Create('Image is required');
  Mapped := TCollections.CreateDictionary<Integer, Integer>;
  for Pair in ABuilder.Ports do
  begin
    HostPort := Pair.Value;
    if HostPort <= 0 then
    begin
      HostPort := FNextPort;
      Inc(FNextPort);
    end;
    Mapped.AddOrSetValue(Pair.Key, HostPort);
  end;
  Id := Format('mem-%d', [FNextId]);
  Inc(FNextId);
  Conn := ExpandTemplate(ABuilder.ConnectionTemplate, '127.0.0.1', Mapped, ABuilder.Env);
  Container := TMemoryContainer.Create(Id, ABuilder.Image, '127.0.0.1', Mapped,
    ABuilder.Env, Conn);
  Result := Container;
  if (ABuilder.Wait <> nil) and not ABuilder.Wait.WaitUntilReady(Result, 5000) then
  begin
    Container.Stop;
    raise Exception.CreateFmt('Container %s failed wait strategy', [Id]);
  end;
end;

{ TDextContainerImages }

class function TDextContainerImages.Postgres(const AUser, APassword,
  ADatabase: string): TDextContainerBuilder;
begin
  Result := TDextContainerBuilder.Create('postgres:16-alpine')
    .WithEnv('POSTGRES_USER', AUser)
    .WithEnv('POSTGRES_PASSWORD', APassword)
    .WithEnv('POSTGRES_DB', ADatabase)
    .WithExposedPort(5432)
    .WithConnectionStringTemplate(
      'postgresql://{user}:{password}@{host}:{port}/{database}');
end;

class function TDextContainerImages.Redis: TDextContainerBuilder;
begin
  Result := TDextContainerBuilder.Create('redis:7-alpine')
    .WithExposedPort(6379)
    .WithConnectionStringTemplate('redis://{host}:{port}');
end;

class function TDextContainerImages.Minio: TDextContainerBuilder;
begin
  Result := TDextContainerBuilder.Create('minio/minio')
    .WithEnv('MINIO_ROOT_USER', 'minioadmin')
    .WithEnv('MINIO_ROOT_PASSWORD', 'minioadmin')
    .WithExposedPort(9000)
    .WithConnectionStringTemplate('http://{access}:{secret}@{host}:{port}');
end;

class function TDextContainerImages.Mongo: TDextContainerBuilder;
begin
  Result := TDextContainerBuilder.Create('mongo:7')
    .WithExposedPort(27017)
    .WithConnectionStringTemplate('mongodb://{host}:{port}');
end;

end.
