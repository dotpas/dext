unit Dext.Entity.SmartNullableUpdate.Tests;

// A Prop<Nullable<T>> column that went from null to a value was written as NULL by
// the UPDATE. IsNullable matched any type name that contained "Nullable<", so the
// smart property itself was read as a Nullable, at the wrong offset, and the SQL
// generator found no value. Only the outer generic type decides now.

interface

uses
  System.Rtti,
  System.SysUtils,
  System.TypInfo,
  FireDAC.Comp.Client,
  Dext.Assertions,
  Dext.Testing.Attributes,
  Dext.Collections,
  Dext.Collections.Dict,
  Dext.Core.SmartTypes,
  Dext.Types.Nullable,
  Dext.Entity.Core,
  Dext.Entity.Context,
  Dext.Entity.Mapping,
  Dext.Entity.BatchStrategy,
  Dext.Entity.Setup,
  Dext.Entity.Drivers.Interfaces,
  Dext.Entity.Drivers.FireDAC;

type
  TSmartNullableRow = class
  private
    FId: IntType;
    FPaidAt: Prop<Nullable<TDateTime>>;
    FRecordedAt: Prop<Nullable<TDateTime>>;
  public
    procedure MarkPaid(const AWhen: TDateTime);
    property Id: IntType read FId write FId;
    property PaidAt: Prop<Nullable<TDateTime>> read FPaidAt write FPaidAt;
    // Read-only: mapped with UseField
    property RecordedAt: Prop<Nullable<TDateTime>> read FRecordedAt;
  end;

  TSmartNullableContext = class(TDbContext)
  private
    function GetRows: IDbSet<TSmartNullableRow>;
  protected
    procedure OnModelCreating(Builder: TModelBuilder); override;
  public
    property Rows: IDbSet<TSmartNullableRow> read GetRows;
  end;

  [TestFixture('Prop<Nullable<T>> on UPDATE')]
  TSmartNullableUpdateTests = class
  private
    FConn: TFDConnection;
    FContext: TSmartNullableContext;
    function CountWithValue(const AColumn: string): Integer;
  public
    [Setup]
    procedure Setup;
    [TearDown]
    procedure TearDown;

    [Test]
    [Description('A smart property that wraps a Nullable is not a Nullable itself')]
    procedure IsNullable_Looks_Only_At_The_Outer_Type;

    [Test]
    [Description('SaveChanges writes the value of a Prop<Nullable<T>> that went from null to set')]
    procedure Update_Writes_The_Value_Of_A_Smart_Nullable;

    [Test]
    [Description('SaveChanges writes NULL when a Prop<Nullable<T>> goes back to null')]
    procedure Update_Writes_Null_When_The_Smart_Nullable_Is_Cleared;

    [Test]
    [Description('The array DML batch UPDATE writes the value of a Prop<Nullable<T>>')]
    procedure Batch_Update_Writes_The_Value_Of_A_Smart_Nullable;
  end;

implementation

{ TSmartNullableRow }

procedure TSmartNullableRow.MarkPaid(const AWhen: TDateTime);
begin
  FPaidAt := Nullable<TDateTime>.Create(AWhen);
  FRecordedAt := Nullable<TDateTime>.Create(AWhen);
end;

{ TSmartNullableContext }

function TSmartNullableContext.GetRows: IDbSet<TSmartNullableRow>;
begin
  Result := Entities<TSmartNullableRow>;
end;

procedure TSmartNullableContext.OnModelCreating(Builder: TModelBuilder);
begin
  Builder.Entity<TSmartNullableRow>
    .Table('smart_nullable_rows')
    .HasKey('Id')
    .Prop('RecordedAt').UseField;
end;

{ TSmartNullableUpdateTests }

procedure TSmartNullableUpdateTests.Setup;
var
  Options: TDbContextOptions;
begin
  FConn := TFDConnection.Create(nil);
  FConn.DriverName := 'SQLite';
  FConn.Params.Add('Database=:memory:');
  FConn.Connected := True;
  FConn.ExecSQL('CREATE TABLE smart_nullable_rows (Id INTEGER PRIMARY KEY, PaidAt DATETIME, RecordedAt DATETIME)');

  Options := TDbContextOptions.Create;
  try
    Options.UseSQLite(':memory:');
    Options.CustomConnection := TFireDACConnection.Create(FConn, False);
    FContext := TSmartNullableContext.Create(Options);
  finally
    Options.Free;
  end;
end;

procedure TSmartNullableUpdateTests.TearDown;
begin
  FreeAndNil(FContext);
  FreeAndNil(FConn);
end;

function TSmartNullableUpdateTests.CountWithValue(const AColumn: string): Integer;
begin
  Result := FConn.ExecSQLScalar('SELECT COUNT(*) FROM smart_nullable_rows WHERE ' + AColumn + ' IS NOT NULL');
end;

procedure TSmartNullableUpdateTests.IsNullable_Looks_Only_At_The_Outer_Type;
begin
  Should(IsNullable(TypeInfo(Nullable<TDateTime>))).BeTrue;
  Should(IsNullable(TypeInfo(Prop<Nullable<TDateTime>>))).BeFalse;
  Should(IsNullable(TypeInfo(Prop<TDateTime>))).BeFalse;
end;

procedure TSmartNullableUpdateTests.Update_Writes_The_Value_Of_A_Smart_Nullable;
var
  Row: TSmartNullableRow;
begin
  Row := TSmartNullableRow.Create;
  Row.Id := 1;
  FContext.Rows.Add(Row);
  FContext.SaveChanges;

  Row.MarkPaid(EncodeDate(2026, 12, 17));
  FContext.SaveChanges;

  Should(CountWithValue('PaidAt')).Be(1);
  Should(CountWithValue('RecordedAt')).Be(1);
end;

procedure TSmartNullableUpdateTests.Update_Writes_Null_When_The_Smart_Nullable_Is_Cleared;
var
  Row: TSmartNullableRow;
begin
  Row := TSmartNullableRow.Create;
  Row.Id := 1;
  Row.MarkPaid(EncodeDate(2026, 12, 17));
  FContext.Rows.Add(Row);
  FContext.SaveChanges;

  Row.PaidAt := Default(Nullable<TDateTime>);
  FContext.SaveChanges;

  Should(CountWithValue('PaidAt')).Be(0);
  Should(CountWithValue('RecordedAt')).Be(1);
end;

function NewPaidRow(const AId: Integer): TSmartNullableRow;
begin
  Result := TSmartNullableRow.Create;
  Result.Id := AId;
  Result.MarkPaid(EncodeDate(2026, 12, 17));
end;

procedure TSmartNullableUpdateTests.Batch_Update_Writes_The_Value_Of_A_Smart_Nullable;
var
  Ctx: TRttiContext;
  RType: TRttiType;
  SetProps, WhereProps: IList<TPair<TRttiProperty, string>>;
  Rows: TArray<TObject>;
  i: Integer;
begin
  FConn.ExecSQL('INSERT INTO smart_nullable_rows (Id) VALUES (1), (2)');
  Ctx := TRttiContext.Create;
  RType := Ctx.GetType(TSmartNullableRow);
  SetProps := TCollections.CreateList<TPair<TRttiProperty, string>>;
  SetProps.Add(TPair<TRttiProperty, string>.Create(RType.GetProperty('PaidAt'), 'PaidAt'));
  WhereProps := TCollections.CreateList<TPair<TRttiProperty, string>>;
  WhereProps.Add(TPair<TRttiProperty, string>.Create(RType.GetProperty('Id'), 'Id'));

  SetLength(Rows, 2);
  try
    for i := 0 to High(Rows) do
      Rows[i] := NewPaidRow(i + 1);

    TDextNativeArrayDmlStrategy.ExecuteUpdateBatch(FContext, 'smart_nullable_rows',
      SetProps, WhereProps, Rows, 100);

    Should(CountWithValue('PaidAt')).Be(2);
  finally
    for i := 0 to High(Rows) do
      Rows[i].Free;
  end;
end;

end.
