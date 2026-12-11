unit Dext.Entity.ScaffoldingTypes.Tests;

{***************************************************************************}
{  Regression: SQLTypeToDelphiType matched integer types with Contains      }
{  ('INT'), so INTERVAL and POINT (PostgreSQL) were scaffolded as Integer.  }
{***************************************************************************}

interface

uses
  System.SysUtils,
  Dext.Testing.Attributes,
  Dext.Assertions,
  Dext.Entity.Scaffolding;

type
  [TestFixture]
  TScaffoldingTypesTests = class
  private
    FGenerator: TDelphiEntityGenerator;
    FOwner: IEntityGenerator;
  public
    [Setup]
    procedure Setup;
    [Test]
    procedure Interval_Is_Not_An_Integer;
    [Test]
    procedure Point_Is_Not_An_Integer;
    [Test]
    procedure Integer_Types_Keep_Working;
    [Test]
    procedure SqlServer_UniqueIdentifier_Is_A_Guid;
    [Test]
    procedure Firebird_Text_Blob_Is_A_String_And_Binary_Blob_Is_Bytes;
    [Test]
    procedure Tinyint_One_Is_A_Boolean;
    [Test]
    procedure Unbounded_Text_Declares_No_MaxLength;
    [Test]
    procedure Metadata_Class_Has_Typed_Properties;
    [Test]
    procedure Smart_Entities_Get_No_Metadata_Class;
  end;

implementation

procedure TScaffoldingTypesTests.Setup;
begin
  FGenerator := TDelphiEntityGenerator.Create;
  FOwner := FGenerator;
end;

procedure TScaffoldingTypesTests.Interval_Is_Not_An_Integer;
begin
  Should(FGenerator.SQLTypeToDelphiType('INTERVAL')).Be('string');
  Should(FGenerator.SQLTypeToDelphiType('INTERVAL DAY TO SECOND'))
    .Be('string');
end;

procedure TScaffoldingTypesTests.Point_Is_Not_An_Integer;
begin
  Should(FGenerator.SQLTypeToDelphiType('POINT')).Be('string');
end;

procedure TScaffoldingTypesTests.Integer_Types_Keep_Working;
begin
  Should(FGenerator.SQLTypeToDelphiType('INT')).Be('Integer');
  Should(FGenerator.SQLTypeToDelphiType('INTEGER')).Be('Integer');
  Should(FGenerator.SQLTypeToDelphiType('BIGINT')).Be('Int64');
  Should(FGenerator.SQLTypeToDelphiType('SMALLINT')).Be('SmallInt');
  Should(FGenerator.SQLTypeToDelphiType('TINYINT')).Be('Integer');
  Should(FGenerator.SQLTypeToDelphiType('SERIAL')).Be('Integer');
end;

procedure TScaffoldingTypesTests.SqlServer_UniqueIdentifier_Is_A_Guid;
begin
  // FireDAC reports the SQL Server type as "uniqueidentifier".
  Should(FGenerator.SQLTypeToDelphiType('uniqueidentifier')).Be('TGUID');
end;

procedure TScaffoldingTypesTests.Firebird_Text_Blob_Is_A_String_And_Binary_Blob_Is_Bytes;
begin
  Should(FGenerator.SQLTypeToDelphiType('BLOB SUB_TYPE 1')).Be('string');
  Should(FGenerator.SQLTypeToDelphiType('BLOB SUB_TYPE TEXT')).Be('string');
  Should(FGenerator.SQLTypeToDelphiType('BLOB SUB_TYPE 0')).Be('TBytes');
  Should(FGenerator.SQLTypeToDelphiType('BLOB')).Be('TBytes');
end;

procedure TScaffoldingTypesTests.Tinyint_One_Is_A_Boolean;
begin
  // MySQL and MariaDB have no BOOLEAN: it is a TINYINT(1).
  Should(FGenerator.SQLTypeToDelphiType('TINYINT', 1)).Be('Boolean');
  Should(FGenerator.SQLTypeToDelphiType('TINYINT', 4)).Be('Integer');
end;

procedure TScaffoldingTypesTests.Unbounded_Text_Declares_No_MaxLength;
var
  Tabela: TMetaTable;
  Col: TMetaColumn;
  Codigo: string;
begin
  // NVARCHAR(MAX) comes with a length of MaxInt: there is no limit to declare.
  Tabela.Name := 'notas';
  Tabela.ForeignKeys := [];
  Col := Default(TMetaColumn);
  Col.Name := 'texto';
  Col.DataType := 'nvarchar';
  Col.Length := MaxInt;
  Col.IsNullable := True;
  Tabela.Columns := [Col];

  Codigo := FGenerator.GenerateUnit('Gerado', [Tabela], msAttributes, psPOCO, False);

  Should(Codigo).Contain('property Texto: string');
  Should(Codigo.Contains('MaxLength')).BeFalse;
end;

function ClientesEPedidos: TArray<TMetaTable>;
var
  Clientes, Pedidos: TMetaTable;
  Col: TMetaColumn;
  FK: TMetaForeignKey;
begin
  Clientes.Name := 'clientes';
  Clientes.ForeignKeys := [];
  Col := Default(TMetaColumn);
  Col.Name := 'id';
  Col.DataType := 'INTEGER';
  Col.IsPrimaryKey := True;
  Clientes.Columns := [Col];
  Col := Default(TMetaColumn);
  Col.Name := 'nome';
  Col.DataType := 'VARCHAR';
  Col.Length := 80;
  Clientes.Columns := Clientes.Columns + [Col];
  Col := Default(TMetaColumn);
  Col.Name := 'idade';
  Col.DataType := 'INTEGER';
  Col.IsNullable := True;
  Clientes.Columns := Clientes.Columns + [Col];

  Pedidos.Name := 'pedidos';
  Col := Default(TMetaColumn);
  Col.Name := 'id';
  Col.DataType := 'INTEGER';
  Col.IsPrimaryKey := True;
  Pedidos.Columns := [Col];
  Col := Default(TMetaColumn);
  Col.Name := 'cliente_id';
  Col.DataType := 'INTEGER';
  Pedidos.Columns := Pedidos.Columns + [Col];
  FK := Default(TMetaForeignKey);
  FK.Name := 'fk_pedidos_clientes';
  FK.ColumnName := 'cliente_id';
  FK.ReferencedTable := 'clientes';
  FK.ReferencedColumn := 'id';
  Pedidos.ForeignKeys := [FK];

  Result := [Clientes, Pedidos];
end;

procedure TScaffoldingTypesTests.Metadata_Class_Has_Typed_Properties;
var
  Codigo: string;
begin
  // The metadata class of a plain entity declares TProp<T> with the type of
  // each property, so a comparison with the wrong type does not compile.
  Codigo := FGenerator.GenerateUnit('Gerado', ClientesEPedidos, msAttributes, psPOCO, True);

  Should(Codigo).Contain('ClientesEntity = class(TEntityType<TClientes>)');
  Should(Codigo).Contain('class var Id: TProp<Integer>;');
  Should(Codigo).Contain('class var Nome: TProp<string>;');
  Should(Codigo).Contain('class var Idade: TProp<Nullable<Integer>>;');
  Should(Codigo).Contain('class var Cliente: TProp<Lazy<TClientes>>;');
  Should(Codigo).Contain(
    'Nome := TPropertyInfo.Create(''Nome'', GetPropInfo(TypeInfo(TClientes), ''Nome''), TypeInfo(string));');
  Should(Codigo).Contain(
    'Cliente := TPropertyInfo.Create(''Cliente'', GetPropInfo(TypeInfo(TPedidos), ''Cliente''), TypeInfo(Lazy<TClientes>));');
  // The metadata class owns the TPropertyInfo objects
  Should(Codigo).Contain('class destructor ClientesEntity.Destroy;');
  Should(Codigo).Contain('Nome.Info.Free;');
  Should(Codigo).Contain('System.TypInfo,');
  Should(Codigo.Contains('TPropExpression')).BeFalse;
end;

procedure TScaffoldingTypesTests.Smart_Entities_Get_No_Metadata_Class;
var
  Codigo: string;
begin
  // An entity of smart properties is its own metadata (the prototype).
  Codigo := FGenerator.GenerateUnit('Gerado', ClientesEPedidos, msAttributes, psSmart, True);

  Should(Codigo.Contains('TEntityType<')).BeFalse;
  Should(Codigo.Contains('TProp<')).BeFalse;
  Should(Codigo.Contains('System.TypInfo')).BeFalse;
end;

end.
