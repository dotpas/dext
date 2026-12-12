{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
unit DextTestingContainersTests;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  Dext.Assertions,
  Dext.Testing,
  Dext.Testing.Attributes,
  Dext.Testing.Containers;

type
  [TestFixture('Dext Testing Containers')]
  TDextTestingContainersTests = class
  public
    [Test]
    procedure MemoryRuntime_StartsPostgresPreset;
    [Test]
    procedure MemoryRuntime_MapsEphemeralPorts;
    [Test]
    procedure Container_Stop_ChangesState;
  end;

implementation

{ TDextTestingContainersTests }

procedure TDextTestingContainersTests.MemoryRuntime_StartsPostgresPreset;
var
  Runtime: IDextContainerRuntime;
  C: IDextContainer;
begin
  Runtime := TMemoryContainerRuntime.Create(41000);
  C := Runtime.Start(TDextContainerImages.Postgres);
  Dext.Assertions.Should(C.State = csRunning).BeTrue;
  Dext.Assertions.Should(C.Image).Contain('postgres');
  Dext.Assertions.Should(C.GetMappedPort(5432)).Be(41000);
  Dext.Assertions.Should(C.ConnectionString).Contain('postgresql://');
  Dext.Assertions.Should(C.ConnectionString).Contain(':41000/');
  Dext.Assertions.Should(C.GetEnv('POSTGRES_USER')).Be('dext');
end;

procedure TDextTestingContainersTests.MemoryRuntime_MapsEphemeralPorts;
var
  Runtime: IDextContainerRuntime;
  R, M: IDextContainer;
begin
  Runtime := TMemoryContainerRuntime.Create(42000);
  R := Runtime.Start(TDextContainerImages.Redis);
  M := Runtime.Start(TDextContainerImages.Mongo);
  Dext.Assertions.Should(R.GetMappedPort(6379)).Be(42000);
  Dext.Assertions.Should(M.GetMappedPort(27017)).Be(42001);
  Dext.Assertions.Should(R.ConnectionString).Contain('redis://');
  Dext.Assertions.Should(M.ConnectionString).Contain('mongodb://');
end;

procedure TDextTestingContainersTests.Container_Stop_ChangesState;
var
  Runtime: IDextContainerRuntime;
  C: IDextContainer;
begin
  Runtime := TMemoryContainerRuntime.Create;
  C := Runtime.Start(TDextContainerImages.Minio);
  C.Stop;
  Dext.Assertions.Should(C.State = csStopped).BeTrue;
end;

end.
