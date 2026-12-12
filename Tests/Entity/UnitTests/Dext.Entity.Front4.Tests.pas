{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
unit Dext.Entity.Front4.Tests;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.TypInfo,
  Dext.Assertions,
  Dext.Testing,
  Dext.Testing.Attributes,
  Dext.Entity,
  Dext.Entity.Attributes,
  Dext.Entity.Core,
  Dext.Entity.Context,
  Dext.Entity.Dialects,
  Dext.Entity.Mapping,
  Dext.Entity.Drivers.FireDAC,
  Dext.Collections,
  Dext.Collections.Pool,
  Dext.DI.Core,
  Dext.DI.Interfaces,
  Dext.Specifications.Types,
  Dext.Specifications.SQL.Generator,
  FireDAC.Comp.Client,
  FireDAC.Phys.SQLite,
  FireDAC.Stan.Def;

type
  {$M+}
  [Table('front4_items')]
  TFront4Item = class
  private
    FId: Integer;
    FName: string;
    FActive: Boolean;
  public
    [PK]
    property Id: Integer read FId write FId;
    property Name: string read FName write FName;
    property Active: Boolean read FActive write FActive;
  end;
  {$M-}

  TFront4Context = class(TDbContext)
  protected
    procedure OnModelCreating(Builder: TModelBuilder); override;
  public
    function Items: IDbSet<TFront4Item>;
  end;

  TSpyCommandInterceptor = class(TDbCommandInterceptor)
  public
    ExecutingCount: Integer;
    LastSQL: string;
    procedure CommandExecuting(const Context: IDbContext; var CommandText: string); override;
  end;

  TSpySeeder = class(TInterfacedObject, IDbSeeder)
  public
    Ran: Boolean;
    procedure Seed(const Provider: IServiceProvider);
  end;

  [TestFixture('Dext Entity Front4')]
  TDextEntityFront4Tests = class
  public
    [Test]
    procedure NamedQueryFilter_IgnoreOnlyNamed_LeavesUnnamed;
    [Test]
    procedure CommandInterceptor_FiresOnEnsureCreatedDdl;
    [Test]
    procedure AddDbContextPool_RegistersAndAcquires;
    [Test]
    procedure AddDbSeeder_ResolvesFromDI;
  end;

implementation

{ TFront4Context }

procedure TFront4Context.OnModelCreating(Builder: TModelBuilder);
begin
  inherited;
  Builder.Entity<TFront4Item>
    .HasQueryFilter('ActiveOnly',
      TBinaryExpression.Create('Active', boEqual, True));
end;

function TFront4Context.Items: IDbSet<TFront4Item>;
begin
  Result := Entities<TFront4Item>;
end;

{ TSpyCommandInterceptor }

procedure TSpyCommandInterceptor.CommandExecuting(const Context: IDbContext;
  var CommandText: string);
begin
  Inc(ExecutingCount);
  LastSQL := CommandText;
end;

{ TSpySeeder }

procedure TSpySeeder.Seed(const Provider: IServiceProvider);
begin
  Ran := True;
end;

{ TDextEntityFront4Tests }

procedure TDextEntityFront4Tests.NamedQueryFilter_IgnoreOnlyNamed_LeavesUnnamed;
var
  Map: TEntityMap;
  Gen: TSQLGenerator<TFront4Item>;
  SqlAll, SqlNamedOff: string;
begin
  Map := TEntityMap.Create(TypeInfo(TFront4Item));
  try
    Map.QueryFilters.Add(TBinaryExpression.Create('Name', boNotEqual, ''));
    Map.NamedQueryFilters.AddOrSetValue('ActiveOnly',
      TBinaryExpression.Create('Active', boEqual, True));

    Gen := TSQLGenerator<TFront4Item>.Create(TSQLiteDialect.Create, Map);
    try
      SqlAll := Gen.GetQueryFiltersSQL;
      Dext.Assertions.Should(Pos('Active', SqlAll) > 0).BeTrue;
      Dext.Assertions.Should(Pos('Name', SqlAll) > 0).BeTrue;

      Gen.IgnoredFilterNames := ['ActiveOnly'];
      SqlNamedOff := Gen.GetQueryFiltersSQL;
      Dext.Assertions.Should(Pos('Active', SqlNamedOff) > 0).BeFalse;
      Dext.Assertions.Should(Pos('Name', SqlNamedOff) > 0).BeTrue;
    finally
      Gen.Free;
    end;
  finally
    Map.Free;
  end;
end;

procedure TDextEntityFront4Tests.CommandInterceptor_FiresOnEnsureCreatedDdl;
var
  Conn: TFDConnection;
  Db: TFront4Context;
  Spy: TSpyCommandInterceptor;
begin
  Conn := TFDConnection.Create(nil);
  try
    Conn.DriverName := 'SQLite';
    Conn.Params.Add('Database=:memory:');
    Conn.Connected := True;
    Db := TFront4Context.Create(
      TFireDACConnection.Create(Conn, False), TSQLiteDialect.Create);
    try
      Spy := TSpyCommandInterceptor.Create;
      Db.AddCommandInterceptor(Spy);
      Db.EnsureCreated;
      Dext.Assertions.Should(Spy.ExecutingCount > 0).BeTrue;
      Dext.Assertions.Should(Spy.LastSQL <> '').BeTrue;
    finally
      Db.Free;
    end;
  finally
    Conn.Free;
  end;
end;

procedure TDextEntityFront4Tests.AddDbContextPool_RegistersAndAcquires;
var
  Services: IServiceCollection;
  Provider: IServiceProvider;
  Pool: IDextPool<TFront4Context>;
  Ctx: TFront4Context;
  PoolIntf: IInterface;
begin
  Services := TDextServiceCollection.Create;
  TPersistence.AddDbContextPool<TFront4Context>(Services,
    procedure(O: TDbContextOptions)
    begin
      O.UseSQLite(':memory:');
    end, 4);

  Provider := Services.BuildServiceProvider;
  PoolIntf := Provider.GetServiceAsInterface(
    TServiceType.FromInterface(TypeInfo(IDextPool<TFront4Context>)));
  Dext.Assertions.Should(PoolIntf <> nil).BeTrue;
  Pool := PoolIntf as IDextPool<TFront4Context>;
  Dext.Assertions.Should(Pool.Acquire(Ctx)).BeTrue;
  try
    Dext.Assertions.Should(Ctx <> nil).BeTrue;
    Ctx.EnsureCreated;
  finally
    Pool.Release(Ctx);
  end;
end;

procedure TDextEntityFront4Tests.AddDbSeeder_ResolvesFromDI;
var
  Services: IServiceCollection;
  Provider: IServiceProvider;
  Spy: TSpySeeder;
  Seeder: IDbSeeder;
  SeederIntf: IInterface;
begin
  Spy := TSpySeeder.Create;
  Seeder := Spy;
  Services := TDextServiceCollection.Create;
  TPersistence.AddDbSeeder(Services, Seeder);
  Provider := Services.BuildServiceProvider;
  SeederIntf := Provider.GetServiceAsInterface(
    TServiceType.FromInterface(TypeInfo(IDbSeeder)));
  Dext.Assertions.Should(SeederIntf <> nil).BeTrue;
  (SeederIntf as IDbSeeder).Seed(Provider);
  Dext.Assertions.Should(Spy.Ran).BeTrue;
end;

end.
