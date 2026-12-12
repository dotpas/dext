unit Dext.Entity.Migrations.Tests;

interface

uses
  System.Classes,
  Data.DB,
  Dext.Collections,
  Dext.Testing,
  Dext.Entity,
  Dext.Entity.Attributes,
  Dext.Entity.Core,
  Dext.Entity.Setup,
  Dext.Entity.Dialects,
  Dext.Specifications.Interfaces,
  Dext.Entity.Migrations.Extractor,
  FireDAC.Phys.SQLite,
  FireDAC.Stan.Def,
  FireDAC.Stan.Async,
  FireDAC.Phys.SQLiteWrapper.Stat,
  Dext.Entity.Drivers.FireDAC,
  Dext.Entity.Migrations.Model,
  Dext.Entity.Migrations.Differ,
  Dext.Entity.Migrations.Operations,
  Dext.Core.SmartTypes,
  System.Variants,
  Dext.Entity.Migrations.Builder,
  Dext.Entity.Migrations.Runner,
  Dext.Entity.Migrations.Generator,
  Dext.Entity.Migrations.Serializers.Json,
  System.SysUtils;

type
  {$M+}
  [Table('Users'), RenamedFrom('LegacyUsers')]
  TRenamedUser = class
  private
    FId: Integer;
    FName: string;
    FMail: string;
  public
    [PK]
    property Id: Integer read FId write FId;
    [RenamedFrom('Full_Name')]
    property Name: string read FName write FName;
    property Mail: string read FMail write FMail;
  end;
  {$M-}

  TRenamedModelContext = class(TDbContext)
  public
    function Users: IDbSet<TRenamedUser>;
  end;

  {$M+}
  [Table('Typed')]
  TTypedColumns = class
  private
    FId: Integer;
    FCode: string;
    FTitle: StringType;
    FNote: string;
    FQty: IntType;
    FPrice: Currency;
    FPaid: Boolean;
  public
    [PK]
    property Id: Integer read FId write FId;
    [MaxLength(40)]
    property Code: string read FCode write FCode;
    [MaxLength(30)]
    property Title: StringType read FTitle write FTitle;
    property Note: string read FNote write FNote;
    property Qty: IntType read FQty write FQty;
    [Precision(12, 2)]
    property Price: Currency read FPrice write FPrice;
    property Paid: Boolean read FPaid write FPaid;
  end;
  {$M-}

  TTypedModelContext = class(TDbContext)
  public
    function Typed: IDbSet<TTypedColumns>;
  end;

  [TestFixture]
  TMigrationTests = class
  public
    [Test]
    [Description('DDL runs inside a transaction only where the server can roll it back')]
    procedure Ddl_Transaction_Follows_The_Server;

    [Test]
    [Description('A script with several statements is split into one command each')]
    procedure SplitStatements_Splits_On_Semicolons;

    [Test]
    [Description('A semicolon inside a string literal does not end a statement')]
    procedure SplitStatements_Ignores_Semicolons_In_Strings;

    [Test]
    [Description('Seed data on Firebird becomes one INSERT per command')]
    procedure Seed_Data_Becomes_One_Command_Per_Row;

    [Test]
    [Description('Firebird and InterBase rename a column with ALTER COLUMN ... TO')]
    procedure Firebird_Renames_Column_With_Alter_To;

    [Test]
    [Description('Firebird locks with WITH LOCK and refuses what it cannot do')]
    procedure Firebird_Locking_Clause;

    [Test]
    [Description('MySQL and MariaDB drop an index naming its table')]
    procedure MySQL_Drop_Index_Names_The_Table;

    [Test]
    [Description('Firebird and InterBase change a column type with ALTER COLUMN ... TYPE')]
    procedure PostgreSQL_Alters_Column_Type_With_Type_Keyword;
    [Test]
    [Description('Oracle writes the types of a column from its field type with types that exist on Oracle')]
    procedure Oracle_Field_Types_Exist_On_Oracle;

    [Test]
    [Description('Oracle changes a column type with MODIFY, and has no ALTER COLUMN')]
    procedure Oracle_Alters_Column_Type_With_Modify;

    [Test]
    [Description('Oracle stores a TStrings property in a CLOB, not in a VARCHAR2(255)')]
    procedure Oracle_Maps_A_Strings_Property_To_Clob;
    [Test]
    procedure Firebird_Identity_Column_Has_The_Type_Of_The_Key;
    [Test]
    procedure Firebird_Alters_Column_Type_With_Type_Keyword;

    [Test]
    [Description('Firebird and InterBase drop a column without the COLUMN keyword')]
    procedure Firebird_Drops_Column_Without_Column_Keyword;

    [Test]
    [Description('Firebird and InterBase have no table rename and refuse it')]
    procedure Firebird_Refuses_Table_Rename;

    [Test]
    [Description('InterBase needs NOT NULL on every primary key column')]
    procedure InterBase_Primary_Key_Columns_Are_Not_Null;

    [Test]
    procedure Test_Rename_Table_Detection;
    [Test]
    procedure Test_Rename_Column_Detection;
    [Test]
    procedure Test_Extractor_ReadsRenamedFromAttributes;
    [Test]
    procedure Test_Rename_Column_Emits_Only_The_Rename;
    [Test]
    procedure Test_Leftover_RenamedFrom_Emits_Nothing;
    [Test]
    procedure Test_Extractor_Uses_Bare_Varchar_With_The_Length;
    [Test]
    procedure Test_Extractor_Unwraps_Smart_Types;
    [Test]
    procedure Test_Extractor_Types_Columns_Like_EnsureCreated;
    [Test]
    procedure Test_Seed_Inserts_Every_Row;
    [Test]
    procedure Test_Builder_Seed_And_DeleteData_Operations;
    [Test]
    procedure Test_DeleteData_Removes_Exactly_The_Given_Rows;
    [Test]
    procedure Test_Json_RoundTrip_Seed_And_DeleteData;
    [Test]
    procedure Test_Generator_Seed_Up_Has_DeleteData_Down;
    [Test]
    procedure Test_Context_Exposes_The_Migrator;
    [Test]
    procedure Test_TableBuilder_ForeignKey_Becomes_An_Operation;
    [Test]
    procedure Test_TableBuilder_Composite_ForeignKey;
    [Test]
    procedure Test_Generator_Emits_Composite_ForeignKey_Arrays;
    [Test]
    procedure Test_Dialect_Sql_For_Composite_ForeignKey;
    [Test]
    procedure Test_Builder_Rename_Operations;
    [Test]
    procedure Test_Json_RoundTrip_Rename_Operations;
    [Test]
    procedure Test_Generator_Unit_Uses_Builder_And_Writes_Rename;
    [Test]
    procedure Test_Generator_Down_Reverses_The_Operations;
  end;

implementation

{ TRenamedModelContext }

function TRenamedModelContext.Users: IDbSet<TRenamedUser>;
begin
  Result := Entities<TRenamedUser>;
end;

{ TMigrationTests }

procedure TMigrationTests.Test_Extractor_ReadsRenamedFromAttributes;
var
  Db: TRenamedModelContext;
  Model: TSnapshotModel;
  Table: TSnapshotTable;
begin
  Db := TRenamedModelContext.Create(DbContextOptions.UseSQLite(':memory:'));
  try
    Db.Users;
    Model := TDbContextModelExtractor.Extract(Db);
    try
      Table := Model.FindTable('Users');
      Should(Table <> nil).BeTrue;
      Should(Table.RenamedFrom).Be('LegacyUsers');
      Should(Table.FindColumn('Name').RenamedFrom).Be('Full_Name');
      Should(Table.FindColumn('Mail').RenamedFrom).Be('');
    finally
      Model.Free;
    end;
  finally
    Db.Free;
  end;
end;

procedure TMigrationTests.Test_Rename_Table_Detection;
var
  OldModel, NewModel: TSnapshotModel;
  OldTable, NewTable: TSnapshotTable;
  Differ: TModelDiffer;
  Ops: IList<TMigrationOperation>;
  Found: Boolean;
  Op: TMigrationOperation;
begin
  OldModel := TSnapshotModel.Create;
  OldTable := TSnapshotTable.Create;
  OldTable.Name := 'OldUsers';
  OldModel.Tables.Add(OldTable);

  NewModel := TSnapshotModel.Create;
  NewTable := TSnapshotTable.Create;
  NewTable.Name := 'Users';
  NewTable.RenamedFrom := 'OldUsers'; // Simulate attribute
  NewModel.Tables.Add(NewTable);

  Differ := TModelDiffer.Create;
  try
    Ops := Differ.Diff(NewModel, OldModel);
    
    Found := False;
    for Op in Ops do
      if Op is TRenameTableOperation then
      begin
        Should(TRenameTableOperation(Op).OldName).Be('OldUsers');
        Should(TRenameTableOperation(Op).NewName).Be('Users');
        Found := True;
      end;
      
    Should(Found).BeTrue;
  finally
    Differ.Free;
    OldModel.Free;
    NewModel.Free;
  end;
end;

procedure TMigrationTests.Test_Rename_Column_Detection;
var
  OldModel, NewModel: TSnapshotModel;
  Table, NewTable: TSnapshotTable;
  OldCol, NewCol: TSnapshotColumn;
  Differ: TModelDiffer;
  Ops: IList<TMigrationOperation>;
  Found: Boolean;
  Op: TMigrationOperation;
begin
  OldModel := TSnapshotModel.Create;
  Table := TSnapshotTable.Create;
  Table.Name := 'Users';
  OldCol := TSnapshotColumn.Create;
  OldCol.Name := 'Full_Name';
  Table.Columns.Add(OldCol);
  OldModel.Tables.Add(Table);

  NewModel := TSnapshotModel.Create;
  NewTable := TSnapshotTable.Create;
  NewTable.Name := 'Users';
  NewCol := TSnapshotColumn.Create;
  NewCol.Name := 'Name';
  NewCol.RenamedFrom := 'Full_Name';
  NewTable.Columns.Add(NewCol);
  NewModel.Tables.Add(NewTable);

  Differ := TModelDiffer.Create;
  try
    Ops := Differ.Diff(NewModel, OldModel);
    
    Found := False;
    for Op in Ops do
      if Op is TRenameColumnOperation then
      begin
        Should(TRenameColumnOperation(Op).TableName).Be('Users');
        Should(TRenameColumnOperation(Op).OldName).Be('Full_Name');
        Should(TRenameColumnOperation(Op).NewName).Be('Name');
        Found := True;
      end;
      
    Should(Found).BeTrue;
  finally
    Differ.Free;
    OldModel.Free;
    NewModel.Free;
  end;
end;

procedure TMigrationTests.Test_Rename_Column_Emits_Only_The_Rename;
var
  OldModel, NewModel: TSnapshotModel;
  OldTable, NewTable: TSnapshotTable;
  OldCol, NewCol: TSnapshotColumn;
  Ops: IList<TMigrationOperation>;
begin
  OldModel := TSnapshotModel.Create;
  NewModel := TSnapshotModel.Create;
  try
    OldTable := TSnapshotTable.Create;
    OldTable.Name := 'Users';
    OldCol := TSnapshotColumn.Create;
    OldCol.Name := 'Full_Name';
    OldCol.ColumnType := 'VARCHAR';
    OldCol.Length := 40;
    OldTable.Columns.Add(OldCol);
    OldModel.Tables.Add(OldTable);

    NewTable := TSnapshotTable.Create;
    NewTable.Name := 'Users';
    NewCol := TSnapshotColumn.Create;
    NewCol.Name := 'Name';
    NewCol.ColumnType := 'VARCHAR';
    NewCol.Length := 40;
    NewCol.RenamedFrom := 'Full_Name';
    NewTable.Columns.Add(NewCol);
    NewModel.Tables.Add(NewTable);

    Ops := TModelDiffer.Diff(NewModel, OldModel);

    // A renamed column with the same definition is just a rename: no
    // AlterColumn on top of it.
    Should(Ops.Count).Be(1);
    Should(Ops[0] is TRenameColumnOperation).BeTrue;
  finally
    NewModel.Free;
    OldModel.Free;
  end;
end;

procedure TMigrationTests.Test_Leftover_RenamedFrom_Emits_Nothing;
var
  OldModel, NewModel: TSnapshotModel;
  OldTable, NewTable: TSnapshotTable;
  OldCol, NewCol: TSnapshotColumn;
  Ops: IList<TMigrationOperation>;
begin
  OldModel := TSnapshotModel.Create;
  NewModel := TSnapshotModel.Create;
  try
    OldTable := TSnapshotTable.Create;
    OldTable.Name := 'Users';
    OldCol := TSnapshotColumn.Create;
    OldCol.Name := 'Name';
    OldCol.ColumnType := 'VARCHAR';
    OldCol.Length := 40;
    OldCol.RenamedFrom := 'Full_Name';
    OldTable.Columns.Add(OldCol);
    OldModel.Tables.Add(OldTable);

    NewTable := TSnapshotTable.Create;
    NewTable.Name := 'Users';
    NewCol := TSnapshotColumn.Create;
    NewCol.Name := 'Name';
    NewCol.ColumnType := 'VARCHAR';
    NewCol.Length := 40;
    NewTable.Columns.Add(NewCol);
    NewModel.Tables.Add(NewTable);

    Ops := TModelDiffer.Diff(NewModel, OldModel);

    // RenamedFrom is a mapping hint, not part of the column definition:
    // dropping the attribute after the rename was applied changes nothing.
    Should(Ops.Count).Be(0);
  finally
    NewModel.Free;
    OldModel.Free;
  end;
end;

function TTypedModelContext.Typed: IDbSet<TTypedColumns>;
begin
  Result := Entities<TTypedColumns>;
end;

procedure TMigrationTests.Test_Extractor_Uses_Bare_Varchar_With_The_Length;
var
  Db: TTypedModelContext;
  Model: TSnapshotModel;
  Table: TSnapshotTable;
begin
  Db := TTypedModelContext.Create(DbContextOptions.UseSQLite(':memory:'));
  try
    Db.Typed;
    Model := TDbContextModelExtractor.Extract(Db);
    try
      Table := Model.FindTable('Typed');
      // The size lives in Length: the DDL appends "(40)" itself, so a type
      // such as TEXT or VARCHAR(255) here would produce invalid SQL.
      Should(Table.FindColumn('Code').ColumnType).Be('VARCHAR');
      Should(Table.FindColumn('Code').Length).Be(40);
      // Without MaxLength the column keeps what EnsureCreated writes for it.
      Should(Table.FindColumn('Note').ColumnType).Be('VARCHAR(255)');
      Should(Table.FindColumn('Note').Length).Be(0);
    finally
      Model.Free;
    end;
  finally
    Db.Free;
  end;
end;

procedure TMigrationTests.Test_Extractor_Unwraps_Smart_Types;
var
  Db: TTypedModelContext;
  Model: TSnapshotModel;
  Table: TSnapshotTable;
begin
  Db := TTypedModelContext.Create(DbContextOptions.UseSQLite(':memory:'));
  try
    Db.Typed;
    Model := TDbContextModelExtractor.Extract(Db);
    try
      Table := Model.FindTable('Typed');
      // StringType and IntType are records around the value; the column is
      // the type of the value, as in EnsureCreated.
      Should(Table.FindColumn('Title').ColumnType).Be('VARCHAR');
      Should(Table.FindColumn('Title').Length).Be(30);
      Should(Table.FindColumn('Qty').ColumnType).Be('INTEGER');
    finally
      Model.Free;
    end;
  finally
    Db.Free;
  end;
end;

procedure TMigrationTests.Test_Extractor_Types_Columns_Like_EnsureCreated;
var
  Db: TTypedModelContext;
  Model: TSnapshotModel;
  Table: TSnapshotTable;
  Reader: IDbReader;
  Declared: string;
begin
  Db := TTypedModelContext.Create(DbContextOptions.UseSQLite(':memory:'));
  try
    Db.EnsureCreated;
    // What EnsureCreated wrote for the same columns.
    Reader := Db.Connection.CreateCommand(
      'SELECT type FROM pragma_table_info(''Typed'') WHERE name = ''Price''')
      .ExecuteQuery;
    Reader.Next;
    Declared := Reader.GetValue(0).ToString;
    Should(Declared).Be('DECIMAL(12,2)');

    Model := TDbContextModelExtractor.Extract(Db);
    try
      Table := Model.FindTable('Typed');
      // A Currency with Precision is a DECIMAL(12,2) for the migration as
      // well (the size lives in Precision/Scale), not a floating REAL.
      Should(Table.FindColumn('Price').ColumnType).Be('DECIMAL');
      Should(Table.FindColumn('Price').Precision).Be(12);
      Should(Table.FindColumn('Price').Scale).Be(2);
      Should(Table.FindColumn('Paid').ColumnType).Be('BOOLEAN');
    finally
      Model.Free;
    end;
  finally
    Db.Free;
  end;
end;

procedure TMigrationTests.Test_Seed_Inserts_Every_Row;
var
  Db: TRenamedModelContext;
  Op: TSeedDataOperation;
  Reader: IDbReader;
  Total: string;
begin
  Db := TRenamedModelContext.Create(DbContextOptions.UseSQLite(':memory:'));
  try
    Db.Connection.CreateCommand(
      'CREATE TABLE "Seeds" ("Id" INTEGER, "Name" TEXT)').ExecuteNonQuery;
    Op := TSeedDataOperation.Create('Seeds', ['Id', 'Name'],
      [[1, 'Ana'], [2, 'O''Neil'], [3, Null]]);
    try
      Db.Connection.CreateCommand(
        Db.Dialect.GenerateMigration(Op)).ExecuteNonQuery;
    finally
      Op.Free;
    end;

    Reader := Db.Connection.CreateCommand(
      'SELECT COUNT(*) FROM "Seeds"').ExecuteQuery;
    Reader.Next;
    Total := Reader.GetValue(0).ToString;
    Should(Total).Be('3');
  finally
    Db.Free;
  end;
end;

procedure TMigrationTests.Test_Builder_Seed_And_DeleteData_Operations;
var
  Builder: TSchemaBuilder;
  Seed: TSeedDataOperation;
  Del: TDeleteDataOperation;
begin
  Builder := TSchemaBuilder.Create;
  try
    Builder
      .Seed('Users', ['Id', 'Name'], [[1, 'Ana'], [2, 'Bia']])
      .DeleteData('Users', ['Id', 'Name'], [[1, 'Ana']]);

    Should(Builder.Operations.Count).Be(2);
    Should(Builder.Operations[0] is TSeedDataOperation).BeTrue;
    Seed := TSeedDataOperation(Builder.Operations[0]);
    Should(Seed.TableName).Be('Users');
    Should(Length(Seed.Columns)).Be(2);
    Should(Length(Seed.Data)).Be(2);
    Should(VarToStr(Seed.Data[1][1])).Be('Bia');
    Should(Builder.Operations[1] is TDeleteDataOperation).BeTrue;
    Del := TDeleteDataOperation(Builder.Operations[1]);
    Should(Del.TableName).Be('Users');
    Should(Length(Del.Data)).Be(1);
  finally
    Builder.Free;
  end;
end;

procedure TMigrationTests.Test_DeleteData_Removes_Exactly_The_Given_Rows;
var
  Db: TRenamedModelContext;
  Op: TDeleteDataOperation;
  Reader: IDbReader;
  Total: string;
begin
  Db := TRenamedModelContext.Create(DbContextOptions.UseSQLite(':memory:'));
  try
    Db.Connection.CreateCommand(
      'CREATE TABLE "Seeds" ("Id" INTEGER, "Name" TEXT)').ExecuteNonQuery;
    Db.Connection.CreateCommand(
      'INSERT INTO "Seeds" VALUES (1, ''Ana''), (2, ''O''''Neil''), ' +
      '(3, NULL), (4, ''Dani'')').ExecuteNonQuery;

    // A row is matched by every column it names; NULL needs IS NULL.
    Op := TDeleteDataOperation.Create('Seeds', ['Id', 'Name'],
      [[2, 'O''Neil'], [3, Null]]);
    try
      Db.Connection.CreateCommand(
        Db.Dialect.GenerateMigration(Op)).ExecuteNonQuery;
    finally
      Op.Free;
    end;

    Reader := Db.Connection.CreateCommand(
      'SELECT GROUP_CONCAT("Id") FROM "Seeds"').ExecuteQuery;
    Reader.Next;
    Total := Reader.GetValue(0).ToString;
    Should(Total).Be('1,4');
  finally
    Db.Free;
  end;
end;

procedure TMigrationTests.Test_Json_RoundTrip_Seed_And_DeleteData;
var
  Ops, Back: IList<TMigrationOperation>;
  Seed: TSeedDataOperation;
begin
  Ops := TCollections.CreateList<TMigrationOperation>(True);
  Ops.Add(TSeedDataOperation.Create('Users', ['Id', 'Name', 'Active'],
    [[1, 'Ana', True], [2, Null, False]]));
  Ops.Add(TDeleteDataOperation.Create('Users', ['Id'], [[1], [2]]));

  Back := TMigrationJsonSerializer.Deserialize(
    TMigrationJsonSerializer.Serialize(Ops));

  Should(Back.Count).Be(2);
  Should(Back[0] is TSeedDataOperation).BeTrue;
  Seed := TSeedDataOperation(Back[0]);
  Should(Seed.TableName).Be('Users');
  Should(Seed.Columns[2]).Be('Active');
  Should(VarToStr(Seed.Data[0][0])).Be('1');
  Should(VarToStr(Seed.Data[0][1])).Be('Ana');
  Should(VarType(Seed.Data[0][2]) = varBoolean).BeTrue;
  Should(Boolean(Seed.Data[0][2])).BeTrue;
  Should(VarIsNull(Seed.Data[1][1])).BeTrue;
  Should(Back[1] is TDeleteDataOperation).BeTrue;
  Should(Length(TDeleteDataOperation(Back[1]).Data)).Be(2);
end;

procedure TMigrationTests.Test_Generator_Seed_Up_Has_DeleteData_Down;
var
  Ops: IList<TMigrationOperation>;
  Code, Down: string;
begin
  Ops := TCollections.CreateList<TMigrationOperation>(True);
  Ops.Add(TSeedDataOperation.Create('Users', ['Id', 'Name', 'Active'],
    [[1, 'O''Neil', True], [2, Null, False]]));

  Code := TMigrationGenerator.GenerateUnit('Migrations.Sample',
    'TMigration_20260101_Seed', Ops);
  Down := Code.Substring(Code.IndexOf('.Down(Builder'));

  Should(Code.Contains('Builder.Seed(''Users'', [''Id'', ''Name'', ''Active''], ' +
    '[[1, ''O''''Neil'', True], [2, Null, False]]);')).BeTrue;
  // The inverse of a seed deletes exactly the rows it inserted.
  Should(Down.Contains('Builder.DeleteData(''Users'', [''Id'', ''Name'', ''Active''], ' +
    '[[1, ''O''''Neil'', True], [2, Null, False]]);')).BeTrue;
end;

procedure TMigrationTests.Test_Context_Exposes_The_Migrator;
var
  Db: TRenamedModelContext;
begin
  Db := TRenamedModelContext.Create(DbContextOptions.UseSQLite(':memory:'));
  try
    // One migrator per context, created on first use and owned by it.
    Should(Db.Migrator <> nil).BeTrue;
    Should(Db.Migrator = Db.Migrator).BeTrue;
    Should(Db.Migrator.GetAppliedMigrations.Count).Be(0);
  finally
    Db.Free;
  end;
end;

procedure TMigrationTests.Test_TableBuilder_ForeignKey_Becomes_An_Operation;
var
  Builder: TSchemaBuilder;
  Fk: TAddForeignKeyOperation;
begin
  Builder := TSchemaBuilder.Create;
  try
    Builder.CreateTable('Orders',
      procedure(T: TTableBuilder)
      begin
        T.Column('Id', 'INTEGER').PrimaryKey;
        T.Column('UserId', 'INTEGER').NotNull;
        T.ForeignKey('FK_Orders_Users', 'UserId', 'Users', 'Id');
      end);

    // The foreign key was silently dropped: it must follow the CREATE TABLE
    // as its own operation.
    Should(Builder.Operations.Count).Be(2);
    Should(Builder.Operations[0] is TCreateTableOperation).BeTrue;
    Should(Builder.Operations[1] is TAddForeignKeyOperation).BeTrue;
    Fk := TAddForeignKeyOperation(Builder.Operations[1]);
    Should(Fk.Table).Be('Orders');
    Should(Fk.Name).Be('FK_Orders_Users');
    Should(Fk.Columns[0]).Be('UserId');
    Should(Fk.ReferencedTable).Be('Users');
    Should(Fk.ReferencedColumns[0]).Be('Id');
  finally
    Builder.Free;
  end;
end;

procedure TMigrationTests.Test_TableBuilder_Composite_ForeignKey;
var
  Builder: TSchemaBuilder;
  Fk: TAddForeignKeyOperation;
begin
  Builder := TSchemaBuilder.Create;
  try
    Builder.CreateTable('OrderLines',
      procedure(T: TTableBuilder)
      begin
        T.Column('TenantId', 'INTEGER').NotNull;
        T.Column('OrderId', 'INTEGER').NotNull;
        T.ForeignKey('FK_Lines_Orders', ['TenantId', 'OrderId'], 'Orders',
          ['TenantId', 'Id']);
      end);

    Should(Builder.Operations.Count).Be(2);
    Fk := TAddForeignKeyOperation(Builder.Operations[1]);
    Should(Fk.Name).Be('FK_Lines_Orders');
    Should(Length(Fk.Columns)).Be(2);
    Should(Fk.Columns[0]).Be('TenantId');
    Should(Fk.Columns[1]).Be('OrderId');
    Should(Fk.ReferencedColumns[0]).Be('TenantId');
    Should(Fk.ReferencedColumns[1]).Be('Id');
  finally
    Builder.Free;
  end;
end;

procedure TMigrationTests.Test_Generator_Emits_Composite_ForeignKey_Arrays;
var
  Ops: IList<TMigrationOperation>;
  Code: string;
begin
  Ops := TCollections.CreateList<TMigrationOperation>(True);
  Ops.Add(TAddForeignKeyOperation.Create('OrderLines', 'FK_Lines_Orders',
    ['TenantId', 'OrderId'], 'Orders', ['TenantId', 'Id']));
  Code := TMigrationGenerator.GenerateUnit('Migrations.CompositeFk',
    'TMigration_CompositeFk', Ops);
  Should(Code.Contains('AddForeignKey(')).BeTrue;
  Should(Code.Contains('[''TenantId'', ''OrderId'']')).BeTrue;
  Should(Code.Contains('[''TenantId'', ''Id'']')).BeTrue;
  Should(Code.Contains('// Unsupported composite FK')).BeFalse;
end;

procedure TMigrationTests.Test_Dialect_Sql_For_Composite_ForeignKey;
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
      Should(Sql.Contains('FOREIGN KEY')).BeTrue;
      Should(Sql.Contains('TenantId')).BeTrue;
      Should(Sql.Contains('OrderId')).BeTrue;
      Should(Sql.Contains('REFERENCES')).BeTrue;
    finally
      Op.Free;
    end;
  finally
    Dialect.Free;
  end;
end;

procedure TMigrationTests.Test_Builder_Rename_Operations;
var
  Builder: TSchemaBuilder;
begin
  Builder := TSchemaBuilder.Create;
  try
    Builder.RenameTable('OldUsers', 'Users').RenameColumn('Users', 'Full_Name', 'Name');

    Should(Builder.Operations.Count).Be(2);
    Should(Builder.Operations[0] is TRenameTableOperation).BeTrue;
    Should(TRenameTableOperation(Builder.Operations[0]).OldName).Be('OldUsers');
    Should(TRenameTableOperation(Builder.Operations[0]).NewName).Be('Users');
    Should(Builder.Operations[1] is TRenameColumnOperation).BeTrue;
    Should(TRenameColumnOperation(Builder.Operations[1]).TableName).Be('Users');
    Should(TRenameColumnOperation(Builder.Operations[1]).OldName).Be('Full_Name');
    Should(TRenameColumnOperation(Builder.Operations[1]).NewName).Be('Name');
  finally
    Builder.Free;
  end;
end;

procedure TMigrationTests.Test_Json_RoundTrip_Rename_Operations;
var
  Ops, Back: IList<TMigrationOperation>;
begin
  Ops := TCollections.CreateList<TMigrationOperation>(True);
  Ops.Add(TRenameTableOperation.Create('OldUsers', 'Users'));
  Ops.Add(TRenameColumnOperation.Create('Users', 'Full_Name', 'Name'));

  Back := TMigrationJsonSerializer.Deserialize(
    TMigrationJsonSerializer.Serialize(Ops));

  Should(Back.Count).Be(2);
  Should(TRenameTableOperation(Back[0]).OldName).Be('OldUsers');
  Should(TRenameTableOperation(Back[0]).NewName).Be('Users');
  Should(TRenameColumnOperation(Back[1]).TableName).Be('Users');
  Should(TRenameColumnOperation(Back[1]).OldName).Be('Full_Name');
  Should(TRenameColumnOperation(Back[1]).NewName).Be('Name');
end;

procedure TMigrationTests.Test_Generator_Unit_Uses_Builder_And_Writes_Rename;
var
  Ops: IList<TMigrationOperation>;
  Code: string;
begin
  Ops := TCollections.CreateList<TMigrationOperation>(True);
  Ops.Add(TRenameColumnOperation.Create('Users', 'Full_Name', 'Name'));

  Code := TMigrationGenerator.GenerateUnit('Migrations.Sample',
    'TMigration_20260101_Rename', Ops);

  // TSchemaBuilder lives in the Builder unit: without it in the uses clause
  // the generated unit does not compile.
  Should(Code.Contains('Dext.Entity.Migrations.Builder')).BeTrue;
  Should(Code.Contains(
    'Builder.RenameColumn(''Users'', ''Full_Name'', ''Name'');')).BeTrue;
  Should(Code.Contains('Unsupported')).BeFalse;
end;

procedure TMigrationTests.Test_Generator_Down_Reverses_The_Operations;
var
  Ops: IList<TMigrationOperation>;
  Code, Down: string;
  Col: TColumnDefinition;
  P1, P2: Integer;
begin
  Ops := TCollections.CreateList<TMigrationOperation>(True);
  Col := TColumnDefinition.Create('Email', 'VARCHAR');
  Col.Length := 120;
  Ops.Add(TAddColumnOperation.Create('Users', Col));
  Ops.Add(TRenameColumnOperation.Create('Users', 'Full_Name', 'Name'));
  Ops.Add(TCreateIndexOperation.Create('Users', 'ix_users_name', ['Name']));
  Ops.Add(TDropColumnOperation.Create('Users', 'Legacy'));

  Code := TMigrationGenerator.GenerateUnit('Migrations.Sample',
    'TMigration_20260101_Evolution', Ops);
  Down := Code.Substring(Code.IndexOf('.Down(Builder'));

  Should(Down.Contains('TODO: Implement Down')).BeFalse;
  // Reverse order: index first, then the rename back, then the column.
  P1 := Down.IndexOf('Builder.DropIndex(''Users'', ''ix_users_name'');');
  P2 := Down.IndexOf('Builder.RenameColumn(''Users'', ''Name'', ''Full_Name'');');
  Should(P1 >= 0).BeTrue;
  Should(P2 > P1).BeTrue;
  Should(Down.IndexOf('Builder.DropColumn(''Users'', ''Email'');') > P2).BeTrue;
  // What cannot be inverted without the old definition is flagged, not lost.
  Should(Down.Contains('Irreversible')).BeTrue;
  Should(Down.Contains('Legacy')).BeTrue;
end;

procedure TMigrationTests.SplitStatements_Splits_On_Semicolons;
var
  Parts: TArray<string>;
begin
  Parts := TMigrator.SplitStatements('INSERT INTO a VALUES (1);' + sLineBreak + 'INSERT INTO a VALUES (2);' + sLineBreak);
  Should(Length(Parts)).Be(2);
  Should(Parts[0]).Be('INSERT INTO a VALUES (1)');
  Should(Parts[1]).Be('INSERT INTO a VALUES (2)');
  Should(Length(TMigrator.SplitStatements('CREATE TABLE a (id INT)'))).Be(1);
  Should(Length(TMigrator.SplitStatements(''))).Be(0);
end;

procedure TMigrationTests.SplitStatements_Ignores_Semicolons_In_Strings;
var
  Parts: TArray<string>;
begin
  Parts := TMigrator.SplitStatements('INSERT INTO a VALUES (''x;y'');INSERT INTO a VALUES (''it''''s;'')');
  Should(Length(Parts)).Be(2);
  Should(Parts[0]).Be('INSERT INTO a VALUES (''x;y'')');
  Should(Parts[1]).Be('INSERT INTO a VALUES (''it''''s;'')');
end;

procedure TMigrationTests.Seed_Data_Becomes_One_Command_Per_Row;
var
  Op: TSeedDataOperation;
  Sql: string;
  Dialect: ISQLDialect;
begin
  Dialect := TFirebirdDialect.Create;
  Op := TSeedDataOperation.Create('T', ['A'], [[1], [2]]);
  try
    Sql := Dialect.GenerateMigration(Op);
    Should(Length(TMigrator.SplitStatements(Sql))).Be(2);
  finally
    Op.Free;
  end;
end;

procedure TMigrationTests.Firebird_Renames_Column_With_Alter_To;
var
  Op: TRenameColumnOperation;
  Firebird, InterBase: ISQLDialect;
begin
  Firebird := TFirebirdDialect.Create;
  InterBase := TInterBaseDialect.Create;
  Op := TRenameColumnOperation.Create('T', 'Old', 'New');
  try
    Should(Firebird.GenerateMigration(Op)).Be('ALTER TABLE "T" ALTER COLUMN "Old" TO "New"');
    Should(InterBase.GenerateMigration(Op)).Be('ALTER TABLE "T" ALTER COLUMN "Old" TO "New"');
  finally
    Op.Free;
  end;
end;

procedure TMigrationTests.Firebird_Locking_Clause;
var
  Firebird, InterBase: ISQLDialect;
begin
  Firebird := TFirebirdDialect.Create;
  InterBase := TInterBaseDialect.Create;
  Should(Firebird.GetLockingSQL(lmExclusive)).Be('FOR UPDATE WITH LOCK');
  Should(procedure begin Firebird.GetLockingSQL(lmShared); end).Throw<ENotSupportedException>;
  Should(procedure begin Firebird.GetLockingSQL(lmExclusiveNoWait); end).Throw<ENotSupportedException>;
  Should(procedure begin InterBase.GetLockingSQL(lmExclusive); end).Throw<ENotSupportedException>;
end;

procedure TMigrationTests.MySQL_Drop_Index_Names_The_Table;
var
  Op: TDropIndexOperation;
  MySql, Maria: ISQLDialect;
begin
  MySql := TMySQLDialect.Create;
  Maria := TMariaDBDialect.Create;
  Op := TDropIndexOperation.Create('clientes', 'ux_nome');
  try
    Should(MySql.GenerateMigration(Op)).Be('DROP INDEX `ux_nome` ON `clientes`');
    Should(Maria.GenerateMigration(Op)).Be('DROP INDEX `ux_nome` ON `clientes`');
  finally
    Op.Free;
  end;
end;

procedure TMigrationTests.PostgreSQL_Alters_Column_Type_With_Type_Keyword;
var
  B: TSchemaBuilder;
  Postgres: ISQLDialect;
begin
  // PostgreSQL rejects ALTER COLUMN <name> <type>: the type needs TYPE.
  Postgres := TPostgreSQLDialect.Create;
  B := TSchemaBuilder.Create;
  try
    B.AlterColumn('t', 'c', 'VARCHAR(60)');
    Should(Postgres.GenerateMigration(B.Operations[0]))
      .Be('ALTER TABLE "t" ALTER COLUMN "c" TYPE VARCHAR(60)');
  finally
    B.Free;
  end;
end;

procedure TMigrationTests.Oracle_Field_Types_Exist_On_Oracle;
var
  Oracle: ISQLDialect;
begin
  // Oracle has no BOOLEAN, BIGINT, TEXT or TIME column types (ORA-00902).
  Oracle := TOracleDialect.Create;
  Should(Oracle.GetColumnTypeForField(ftBoolean)).Be('NUMBER(1)');
  Should(Oracle.GetColumnTypeForField(ftLargeint)).Be('NUMBER(19)');
  Should(Oracle.GetColumnTypeForField(ftMemo)).Be('CLOB');
  Should(Oracle.GetColumnTypeForField(ftWideMemo)).Be('CLOB');
  Should(Oracle.GetColumnTypeForField(ftTime)).Be('TIMESTAMP');
  Should(Oracle.GetColumnTypeForField(ftWideString)).Be('VARCHAR2(255)');
  Should(Oracle.GetColumnTypeForField(ftInteger)).Be('NUMBER(10)');
  Should(Oracle.GetColumnTypeForField(ftDateTime)).Be('TIMESTAMP');
end;

procedure TMigrationTests.Oracle_Maps_A_Strings_Property_To_Clob;
var
  Oracle: ISQLDialect;
begin
  // A long text bound to a VARCHAR2 column raises ORA-01461.
  Oracle := TOracleDialect.Create;
  Should(Oracle.GetColumnType(TypeInfo(TStrings), False, 0, 0)).Be('CLOB');
  Should(Oracle.GetColumnType(TypeInfo(TStringList), False, 0, 0)).Be('CLOB');
end;

procedure TMigrationTests.Oracle_Alters_Column_Type_With_Modify;
var
  B: TSchemaBuilder;
  Oracle: ISQLDialect;
begin
  // Oracle rejects ALTER COLUMN (ORA-01735): the column is changed with MODIFY.
  Oracle := TOracleDialect.Create;
  B := TSchemaBuilder.Create;
  try
    B.AlterColumn('t', 'c', 'VARCHAR2(60)');
    Should(Oracle.GenerateMigration(B.Operations[0]))
      .Be('ALTER TABLE "t" MODIFY ("c" VARCHAR2(60))');
  finally
    B.Free;
  end;
end;

procedure TMigrationTests.Firebird_Identity_Column_Has_The_Type_Of_The_Key;
var
  Firebird: ISQLDialect;
begin
  // A foreign key column must have the type of the key it points to, and
  // Firebird refuses an INTEGER column that references a BIGINT key.
  Firebird := TFirebirdDialect.Create;
  Should(Firebird.GetColumnType(TypeInfo(Integer), True))
    .Be('INTEGER GENERATED BY DEFAULT AS IDENTITY');
  Should(Firebird.GetColumnType(TypeInfo(Int64), True))
    .Be('BIGINT GENERATED BY DEFAULT AS IDENTITY');
end;

procedure TMigrationTests.Firebird_Alters_Column_Type_With_Type_Keyword;
var
  B: TSchemaBuilder;
  Firebird, InterBase: ISQLDialect;
begin
  Firebird := TFirebirdDialect.Create;
  InterBase := TInterBaseDialect.Create;
  B := TSchemaBuilder.Create;
  try
    B.AlterColumn('t', 'c', 'VARCHAR(60)');
    Should(Firebird.GenerateMigration(B.Operations[0]))
      .Be('ALTER TABLE "t" ALTER COLUMN "c" TYPE VARCHAR(60)');
    Should(InterBase.GenerateMigration(B.Operations[0]))
      .Be('ALTER TABLE "t" ALTER COLUMN "c" TYPE VARCHAR(60)');
  finally
    B.Free;
  end;
end;

procedure TMigrationTests.Firebird_Drops_Column_Without_Column_Keyword;
var
  B: TSchemaBuilder;
  Firebird, InterBase: ISQLDialect;
begin
  Firebird := TFirebirdDialect.Create;
  InterBase := TInterBaseDialect.Create;
  B := TSchemaBuilder.Create;
  try
    B.DropColumn('t', 'c');
    Should(Firebird.GenerateMigration(B.Operations[0])).Be('ALTER TABLE "t" DROP "c"');
    Should(InterBase.GenerateMigration(B.Operations[0])).Be('ALTER TABLE "t" DROP "c"');
  finally
    B.Free;
  end;
end;

procedure TMigrationTests.Firebird_Refuses_Table_Rename;
var
  B: TSchemaBuilder;
  Firebird, InterBase: ISQLDialect;
begin
  Firebird := TFirebirdDialect.Create;
  InterBase := TInterBaseDialect.Create;
  B := TSchemaBuilder.Create;
  try
    B.RenameTable('a', 'b');
    Should(procedure begin Firebird.GenerateMigration(B.Operations[0]); end)
      .Throw<ENotSupportedException>;
    Should(procedure begin InterBase.GenerateMigration(B.Operations[0]); end)
      .Throw<ENotSupportedException>;
  finally
    B.Free;
  end;
end;

procedure TMigrationTests.InterBase_Primary_Key_Columns_Are_Not_Null;
var
  B: TSchemaBuilder;
  InterBase: ISQLDialect;
  Sql: string;
begin
  InterBase := TInterBaseDialect.Create;
  B := TSchemaBuilder.Create;
  try
    B.CreateTable('t',
      procedure(T: TTableBuilder)
      begin
        T.Column('Id', 'INTEGER').PrimaryKey;
        T.Column('Nome', 'VARCHAR', 10);
      end);
    B.CreateTable('u',
      procedure(T: TTableBuilder)
      begin
        T.Column('A', 'INTEGER');
        T.Column('B', 'INTEGER');
        T.PrimaryKey(['A', 'B']);
      end);
    Sql := InterBase.GenerateMigration(B.Operations[0]);
    Should(Sql).Contain('"Id" INTEGER NOT NULL PRIMARY KEY');
    Should(Sql).Contain('"Nome" VARCHAR(10)');
    Should(Sql).NotContain('"Nome" VARCHAR(10) NOT NULL');
    Sql := InterBase.GenerateMigration(B.Operations[1]);
    Should(Sql).Contain('"A" INTEGER NOT NULL');
    Should(Sql).Contain('"B" INTEGER NOT NULL');
  finally
    B.Free;
  end;
end;

procedure TMigrationTests.Ddl_Transaction_Follows_The_Server;
var
  D: ISQLDialect;
begin
  // MySQL and MariaDB commit on every DDL statement: a transaction around the
  // migration ends under it, and the final Commit fails.
  D := TMySQLDialect.Create;
  Should(TMigrator.RunsDdlInTransaction(D)).BeFalse;
  D := TMariaDBDialect.Create;
  Should(TMigrator.RunsDdlInTransaction(D)).BeFalse;
  D := TPostgreSQLDialect.Create;
  Should(TMigrator.RunsDdlInTransaction(D)).BeTrue;
  D := TSQLiteDialect.Create;
  Should(TMigrator.RunsDdlInTransaction(D)).BeTrue;
  D := TFirebirdDialect.Create;
  Should(TMigrator.RunsDdlInTransaction(D)).BeTrue;
  D := TInterBaseDialect.Create;
  Should(TMigrator.RunsDdlInTransaction(D)).BeTrue;
  D := TSQLServerDialect.Create;
  Should(TMigrator.RunsDdlInTransaction(D)).BeTrue;
end;

end.
