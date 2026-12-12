program Dext.Migrations.CompositeFk.Tests;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  Dext.Utils,
  Dext.Testing,
  Dext.Collections,
  Dext.Assertions,
  Dext.Testing.Attributes,
  Dext.Entity.Migrations.Operations,
  Dext.Entity.Migrations.Builder,
  Dext.Entity.Migrations.Generator,
  Dext.Entity.Dialects;

type
  [TestFixture('Migrations Composite FK')]
  TCompositeFkTests = class
  public
    [Test]
    procedure Builder_AcceptsCompositeForeignKey;
    [Test]
    procedure Generator_EmitsArrayOverload;
    [Test]
    procedure Dialect_EmitsCompositeSql;
    [Test]
    procedure Builder_RejectsMismatchedColumnCounts;
    [Test]
    procedure Builder_FluentOnDeleteOnUpdate;
    [Test]
    procedure Dialect_EmitsOnDeleteOnUpdate;
    [Test]
    procedure Generator_EmitsOnDeleteOnUpdate;
  end;

{ TCompositeFkTests }

procedure TCompositeFkTests.Builder_AcceptsCompositeForeignKey;
var
  Builder: TSchemaBuilder;
  Fk: TAddForeignKeyOperation;
begin
  Builder := TSchemaBuilder.Create;
  try
    Builder.AddForeignKey('OrderLines', 'FK_Lines_Orders',
      ['TenantId', 'OrderId'], 'Orders', ['TenantId', 'Id']);
    Fk := TAddForeignKeyOperation(Builder.Operations[0]);
    Dext.Assertions.Should(Length(Fk.Columns)).Be(2);
    Dext.Assertions.Should(Fk.Columns[1]).Be('OrderId');
    Dext.Assertions.Should(Fk.ReferencedColumns[1]).Be('Id');
  finally
    Builder.Free;
  end;
end;

procedure TCompositeFkTests.Generator_EmitsArrayOverload;
var
  Ops: IList<TMigrationOperation>;
  Code: string;
begin
  Ops := TCollections.CreateList<TMigrationOperation>(True);
  Ops.Add(TAddForeignKeyOperation.Create('OrderLines', 'FK_Lines_Orders',
    ['TenantId', 'OrderId'], 'Orders', ['TenantId', 'Id']));
  Code := TMigrationGenerator.GenerateUnit('Migrations.CompositeFk',
    'TMigration_CompositeFk', Ops);
  Dext.Assertions.Should(Code.Contains('[''TenantId'', ''OrderId'']')).BeTrue;
  Dext.Assertions.Should(Code.Contains('// Unsupported composite FK')).BeFalse;
end;

procedure TCompositeFkTests.Dialect_EmitsCompositeSql;
var
  Dialect: TSQLiteDialect;
  Op: TAddForeignKeyOperation;
  Sql: string;
begin
  Dialect := TSQLiteDialect.Create;
  try
    Op := TAddForeignKeyOperation.Create('OrderLines', 'FK_Lines_Orders',
      ['TenantId', 'OrderId'], 'Orders', ['TenantId', 'Id']);
    try
      Sql := Dialect.GenerateMigration(Op);
      Dext.Assertions.Should(Sql.Contains('FOREIGN KEY ("TenantId", "OrderId")') or
        Sql.Contains('FOREIGN KEY (TenantId, OrderId)')).BeTrue;
      Dext.Assertions.Should(Sql.Contains('REFERENCES')).BeTrue;
    finally
      Op.Free;
    end;
  finally
    Dialect.Free;
  end;
end;

procedure TCompositeFkTests.Builder_RejectsMismatchedColumnCounts;
var
  Builder: TSchemaBuilder;
  Raised: Boolean;
begin
  Builder := TSchemaBuilder.Create;
  try
    Raised := False;
    try
      Builder.AddForeignKey('T', 'fk', ['A', 'B'], 'R', ['X']);
    except
      on EArgumentException do
        Raised := True;
    end;
    Dext.Assertions.Should(Raised).BeTrue;
  finally
    Builder.Free;
  end;
end;

procedure TCompositeFkTests.Builder_FluentOnDeleteOnUpdate;
var
  Builder: TSchemaBuilder;
  Fk: TAddForeignKeyOperation;
begin
  Builder := TSchemaBuilder.Create;
  try
    Builder.AddForeignKey('OrderLines', 'FK_Lines_Orders',
      ['TenantId', 'OrderId'], 'Orders', ['TenantId', 'Id'])
      .OnDelete('CASCADE')
      .OnUpdate('CASCADE');
    Fk := TAddForeignKeyOperation(Builder.Operations[0]);
    Dext.Assertions.Should(Fk.OnDelete).Be('CASCADE');
    Dext.Assertions.Should(Fk.OnUpdate).Be('CASCADE');
  finally
    Builder.Free;
  end;
end;

procedure TCompositeFkTests.Dialect_EmitsOnDeleteOnUpdate;
var
  Dialect: TSQLiteDialect;
  Op: TAddForeignKeyOperation;
  Sql: string;
begin
  Dialect := TSQLiteDialect.Create;
  try
    Op := TAddForeignKeyOperation.Create('OrderLines', 'FK_Lines_Orders',
      ['TenantId', 'OrderId'], 'Orders', ['TenantId', 'Id']);
    try
      Op.OnDelete := 'CASCADE';
      Op.OnUpdate := 'CASCADE';
      Sql := Dialect.GenerateMigration(Op);
      Dext.Assertions.Should(Sql.Contains('ON DELETE CASCADE')).BeTrue;
      Dext.Assertions.Should(Sql.Contains('ON UPDATE CASCADE')).BeTrue;
    finally
      Op.Free;
    end;
  finally
    Dialect.Free;
  end;
end;

procedure TCompositeFkTests.Generator_EmitsOnDeleteOnUpdate;
var
  Ops: IList<TMigrationOperation>;
  Op: TAddForeignKeyOperation;
  Code: string;
begin
  Ops := TCollections.CreateList<TMigrationOperation>(True);
  Op := TAddForeignKeyOperation.Create('OrderLines', 'FK_Lines_Orders',
    ['TenantId', 'OrderId'], 'Orders', ['TenantId', 'Id']);
  Op.OnDelete := 'CASCADE';
  Op.OnUpdate := 'SET NULL';
  Ops.Add(Op);
  Code := TMigrationGenerator.GenerateUnit('Migrations.CompositeFk',
    'TMigration_CompositeFk', Ops);
  Dext.Assertions.Should(Code.Contains('.OnDelete(''CASCADE'')')).BeTrue;
  Dext.Assertions.Should(Code.Contains('.OnUpdate(''SET NULL'')')).BeTrue;
end;

begin
  SetConsoleCharSet();
  try
    SafeWriteLn;
    SafeWriteLn('Dext Migrations Composite FK Tests');
    SafeWriteLn('==================================');
    SafeWriteLn;
    RunTests(TTest
      .Configure
      .Verbose
      .RegisterFixtures([
        TCompositeFkTests
      ]));
  except
    on E: Exception do
    begin
      SafeWriteLn('FATAL ERROR: ' + E.ClassName + ': ' + E.Message);
      ExitCode := 1;
    end;
  end;
end.
