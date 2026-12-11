unit Dext.Entity.ExpressionFunctions.Tests;

{***************************************************************************}
{  The scalar functions and the mod / div operators of the query DSL,       }
{  evaluated in memory (TExpressionEvaluator) and written as SQL.           }
{                                                                           }
{  - The evaluator did not resolve TFunctionExpression: ToUpper, Year and   }
{    the others compared as False in memory, with no error.                 }
{  - IsNull of a prototype property that knows its table had no property    }
{    name for the evaluator to read.                                        }
{***************************************************************************}

interface

uses
  System.SysUtils,
  System.DateUtils,
  System.Rtti,
  Dext.Testing,
  Dext.Testing.Attributes,
  Dext.Core.SmartTypes,
  Dext.Types.Nullable,
  Dext.Entity.Attributes,
  Dext.Entity.Dialects,
  Dext.Entity.TypeSystem,
  Dext.Specifications.Interfaces,
  Dext.Specifications.Types,
  Dext.Specifications.Evaluator,
  Dext.Specifications.SQL.Generator;

type
  TFnItem = class
  private
    FName: StringType;
    FCity: StringType;
    FTotal: CurrencyType;
    FQty: IntType;
    FWhen: DateTimeType;
    FDiscount: Nullable<Currency>;
  public
    property Name: StringType read FName write FName;
    property City: StringType read FCity write FCity;
    property Total: CurrencyType read FTotal write FTotal;
    property Qty: IntType read FQty write FQty;
    property When: DateTimeType read FWhen write FWhen;
    property Discount: Nullable<Currency> read FDiscount write FDiscount;
  end;

  /// <summary>A plain entity whose column is not named after the property.</summary>
  [Table('fn_mapped')]
  TFnMapped = class
  private
    FCity: string;
    FQty: Integer;
  public
    [Column('customer_city')]
    property City: string read FCity write FCity;
    property Qty: Integer read FQty write FQty;
  end;

  /// <summary>An entity of smart properties with a mapped column name.</summary>
  [Table('fn_mapped_smart')]
  TFnMappedSmart = class
  private
    FCity: StringType;
    FQty: IntType;
  public
    [Column('customer_city')]
    property City: StringType read FCity write FCity;
    property Qty: IntType read FQty write FQty;
  end;

  /// <summary>A tree built from the prototype of the ORM names the mapped
  ///   column for the SQL and the property for the evaluation in memory.</summary>
  [Fixture]
  [Category('ORM'), Category('Unit'), Category('ExpressionFunctions')]
  TMappedColumnTests = class
  private
    FItem: TFnMappedSmart;
    function Eval(const AExpression: IExpression): Boolean;
    function Sql(const AExpression: IExpression): string;
  public
    [Setup]
    procedure Setup;
    [TearDown]
    procedure TearDown;
    [Test]
    procedure Comparison_Is_Evaluated_In_Memory;
    [Test]
    procedure Text_Operators_And_Sets_Are_Evaluated_In_Memory;
    [Test]
    procedure IsNull_Is_Evaluated_In_Memory;
    [Test]
    procedure Function_Over_The_Column_Is_Evaluated_In_Memory;
    [Test]
    procedure Sql_And_Signature_Keep_The_Column;
  end;

  [Fixture]
  [Category('ORM'), Category('Unit'), Category('ExpressionFunctions')]
  TExpressionFunctionsMemoryTests = class
  private
    FItem: TFnItem;
    function Eval(const AExpression: IExpression): Boolean;
  public
    [Setup]
    procedure Setup;
    [TearDown]
    procedure TearDown;
    [Test]
    procedure Text_Functions_Are_Evaluated;
    [Test]
    procedure Date_Parts_Are_Evaluated;
    [Test]
    procedure Date_And_AddDays_Are_Evaluated;
    [Test]
    procedure Abs_And_Round_Are_Evaluated;
    [Test]
    procedure Round_Is_Half_Away_From_Zero;
    [Test]
    procedure Concat_And_Replace_Are_Evaluated;
    [Test]
    procedure Mod_And_Div_Are_Evaluated;
    [Test]
    procedure Mod_And_Div_Work_On_Plain_Values;
    [Test]
    procedure Coalesce_Replaces_A_Null;
    [Test]
    procedure Nullable_Without_Value_Is_Null;
    [Test]
    procedure IsNull_Of_A_Prototype_Property_Is_Evaluated;
    [Test]
    procedure Aggregate_In_Memory_Says_It_Cannot;
    [Test]
    procedure Order_On_A_Value_Says_So;
  end;

  [Fixture]
  [Category('ORM'), Category('Unit'), Category('ExpressionFunctions')]
  TExpressionFunctionsSqlTests = class
  private
    function Sql(const ADialect: ISQLDialect; const AExpression: IExpression): string;
  public
    [Test]
    procedure Mod_Is_A_Function_Where_There_Is_No_Operator;
    [Test]
    procedure Hour_Per_Dialect;
    [Test]
    procedure AddDays_Per_Dialect;
    [Test]
    procedure Concat_Per_Dialect;
    [Test]
    procedure Arguments_Are_Parameters_In_Order;
    [Test]
    procedure Cached_Statement_Gets_The_Same_Parameters;
  end;

  /// <summary>The same operators and functions on TProp&lt;T&gt;, the typed
  ///   property of a metadata class (TEntityType&lt;T&gt;) for plain entities.</summary>
  [Fixture]
  [Category('ORM'), Category('Unit'), Category('ExpressionFunctions')]
  TExpressionFunctionsTPropTests = class
  private
    FItem: TFnItem;
    FInfos: TArray<TObject>;
    FName: TProp<string>;
    FCity: TProp<string>;
    FTotal: TProp<Currency>;
    FQty: TProp<Integer>;
    FWhen: TProp<TDateTime>;
    function Info(const AName: string; ATypeInfo: Pointer): TPropertyInfo;
    function Eval(const AExpression: IExpression): Boolean;
  public
    [Setup]
    procedure Setup;
    [TearDown]
    procedure TearDown;
    [Test]
    procedure Comparisons_Still_Build_The_Same_Nodes;
    [Test]
    procedure Arithmetic_Is_Evaluated;
    [Test]
    procedure Functions_Are_Evaluated;
    [Test]
    procedure Property_Compared_With_Property;
    [Test]
    procedure Sql_Is_The_Same_As_Prop;
    [Test]
    procedure Uninitialized_Says_So;
    [Test]
    procedure Property_Name_In_Memory_Column_Name_In_Sql;
  end;

implementation

uses
  Dext.Entity.Prototype,
  Dext.Specifications.Base;

function Discount: IExpression;
begin
  Result := TPropertyExpression.Create('Discount');
end;

{ TMappedColumnTests }

procedure TMappedColumnTests.Setup;
begin
  FItem := TFnMappedSmart.Create;
  FItem.City := 'sp';
  FItem.Qty := 7;
end;

procedure TMappedColumnTests.TearDown;
begin
  FItem.Free;
end;

function TMappedColumnTests.Eval(const AExpression: IExpression): Boolean;
begin
  Result := TExpressionEvaluator.Evaluate(AExpression, FItem);
end;

function TMappedColumnTests.Sql(const AExpression: IExpression): string;
var
  Gen: TSQLWhereGenerator;
begin
  Gen := TSQLWhereGenerator.Create(TSQLiteDialect.Create,
    TSQLColumnMapper<TFnMappedSmart>.Create);
  try
    Result := Gen.Generate(AExpression);
  finally
    Gen.Free;
  end;
end;

procedure TMappedColumnTests.Comparison_Is_Evaluated_In_Memory;
var
  P: TFnMappedSmart;
begin
  P := Prototype.Entity<TFnMappedSmart>;
  Should(Eval(P.City = 'sp')).BeTrue;
  Should(Eval(P.City = 'rj')).BeFalse;
  Should(Eval((P.City = 'sp') and (P.Qty > 6))).BeTrue;
  Should(Eval(P.City = P.City)).BeTrue;
end;

procedure TMappedColumnTests.Text_Operators_And_Sets_Are_Evaluated_In_Memory;
var
  P: TFnMappedSmart;
begin
  P := Prototype.Entity<TFnMappedSmart>;
  Should(Eval(P.City.StartsWith('s'))).BeTrue;
  Should(Eval(P.City.EndsWith('x'))).BeFalse;
  Should(Eval(P.City.Contains('p'))).BeTrue;
  Should(Eval(P.City.Like('s%'))).BeTrue;
  Should(Eval(P.City.&In(['rj', 'sp']))).BeTrue;
  Should(Eval(P.City.NotIn(['rj', 'sp']))).BeFalse;
end;

procedure TMappedColumnTests.IsNull_Is_Evaluated_In_Memory;
var
  P: TFnMappedSmart;
begin
  P := Prototype.Entity<TFnMappedSmart>;
  Should(Eval(P.City.IsNull)).BeFalse;
  Should(Eval(P.City.IsNotNull)).BeTrue;
end;

procedure TMappedColumnTests.Function_Over_The_Column_Is_Evaluated_In_Memory;
var
  P: TFnMappedSmart;
begin
  P := Prototype.Entity<TFnMappedSmart>;
  Should(Eval(P.City.ToUpper = 'SP')).BeTrue;
  Should(Eval(P.City.Len = 2)).BeTrue;
end;

procedure TMappedColumnTests.Sql_And_Signature_Keep_The_Column;
var
  P: TFnMappedSmart;
  Expr: IExpression;
begin
  // The property name is for the memory only: the SQL and the text that
  // signs the cached statement are the ones of before.
  P := Prototype.Entity<TFnMappedSmart>;
  Expr := P.City = 'sp';
  Should(Sql(Expr)).Be('("customer_city" = :p1)');
  Should(Expr.ToString).Contain('fn_mapped_smart.customer_city');
  Should(Expr.ToString.Contains('City')).BeFalse;
  Should(Sql(P.City.IsNull)).Be('("customer_city" IS NULL)');
end;

{ TExpressionFunctionsMemoryTests }

procedure TExpressionFunctionsMemoryTests.Setup;
begin
  FItem := TFnItem.Create;
  FItem.Name := '  Maria Silva ';
  FItem.City := 'sp';
  FItem.Total := -12.5;
  FItem.Qty := 7;
  FItem.When := EncodeDateTime(2026, 3, 31, 14, 45, 0, 0);
end;

procedure TExpressionFunctionsMemoryTests.TearDown;
begin
  FItem.Free;
end;

function TExpressionFunctionsMemoryTests.Eval(const AExpression: IExpression): Boolean;
begin
  Result := TExpressionEvaluator.Evaluate(AExpression, FItem);
end;

procedure TExpressionFunctionsMemoryTests.Text_Functions_Are_Evaluated;
var
  P: TFnItem;
begin
  P := Prototype.Entity<TFnItem>;
  // Compared with a value that differs in case only where it must not match:
  // '=' in memory is the comparison of two strings.
  Should(Eval(P.City.ToUpper = 'SP')).BeTrue;
  Should(Eval(P.City.ToUpper = 'RJ')).BeFalse;
  Should(Eval(P.Name.Trim = 'Maria Silva')).BeTrue;
  Should(Eval(P.Name = 'Maria Silva')).BeFalse;
  Should(Eval(P.Name.Trim.ToLower = 'maria silva')).BeTrue;
  Should(Eval(P.City.Len = 2)).BeTrue;
  Should(Eval(P.City.Len = 3)).BeFalse;
  // zero-based, as in the SQL the generator writes
  Should(Eval(P.Name.Trim.Substring(6, 5) = 'Silva')).BeTrue;
  Should(Eval(P.Name.Trim.Substring(0, 5) = 'Silva')).BeFalse;
end;

procedure TExpressionFunctionsMemoryTests.Date_Parts_Are_Evaluated;
var
  P: TFnItem;
begin
  P := Prototype.Entity<TFnItem>;
  Should(Eval(P.When.Year = 2026)).BeTrue;
  Should(Eval(P.When.Year = 2025)).BeFalse;
  Should(Eval(P.When.Month = 3)).BeTrue;
  Should(Eval(P.When.Day = 31)).BeTrue;
  Should(Eval(P.When.Hour = 14)).BeTrue;
  Should(Eval(P.When.Hour = 2)).BeFalse;
  Should(Eval(P.When.Minute = 45)).BeTrue;
  Should(Eval((P.When.Year = 2026) and (P.When.Month > 3))).BeFalse;
end;

procedure TExpressionFunctionsMemoryTests.Date_And_AddDays_Are_Evaluated;
var
  P: TFnItem;
begin
  P := Prototype.Entity<TFnItem>;
  Should(Eval(P.When.Date = EncodeDate(2026, 3, 31))).BeTrue;
  Should(Eval(P.When = EncodeDate(2026, 3, 31))).BeFalse;
  // 31 March + 1 day is in April
  Should(Eval(P.When.AddDays(1).Month = 4)).BeTrue;
  Should(Eval(P.When.AddDays(-31).Month = 2)).BeTrue;
  Should(Eval(P.When.AddDays(30) > EncodeDate(2026, 4, 30))).BeTrue;
  Should(Eval(P.When.AddDays(29) > EncodeDate(2026, 4, 30))).BeFalse;
end;

procedure TExpressionFunctionsMemoryTests.Abs_And_Round_Are_Evaluated;
var
  P: TFnItem;
begin
  P := Prototype.Entity<TFnItem>;
  Should(Eval(P.Total.Abs = 12.5)).BeTrue;
  Should(Eval(P.Total = 12.5)).BeFalse;
  Should(Eval((P.Qty - 10).Abs = 3)).BeTrue;
  Should(Eval(P.Total.Abs.Round = 13)).BeTrue;
  Should(Eval(P.Total.Abs.Round = 12)).BeFalse;
end;

procedure TExpressionFunctionsMemoryTests.Round_Is_Half_Away_From_Zero;
var
  P: TFnItem;
begin
  P := Prototype.Entity<TFnItem>;
  // -12.5: banker's rounding would give -12
  Should(Eval(P.Total.Round = -13)).BeTrue;
  FItem.Total := 2.5;
  Should(Eval(P.Total.Round = 3)).BeTrue;
  FItem.Total := 1.25;
  Should(Eval((P.Total * 10).Round = 13)).BeTrue;
  FItem.Total := 1.24;
  Should(Eval(P.Total.Round(1) < 1.21)).BeTrue;
  Should(Eval(P.Total.Round(1) > 1.19)).BeTrue;
end;

procedure TExpressionFunctionsMemoryTests.Concat_And_Replace_Are_Evaluated;
var
  P: TFnItem;
begin
  P := Prototype.Entity<TFnItem>;
  Should(Eval(P.City.Concat('-BR') = 'sp-BR')).BeTrue;
  Should(Eval(P.City.Concat(P.City) = 'spsp')).BeTrue;
  Should(Eval(P.City.Concat('-').Concat(P.City.ToUpper) = 'sp-SP')).BeTrue;
  Should(Eval(P.Name.Trim.Replace('Silva', 'Souza') = 'Maria Souza')).BeTrue;
  Should(Eval(P.Name.Trim.Replace('a', '') = 'Mri Silv')).BeTrue;
  Should(Eval(P.Name.Trim.Replace('x', 'y') = 'Maria Silva')).BeTrue;
end;

procedure TExpressionFunctionsMemoryTests.Mod_And_Div_Are_Evaluated;
var
  P: TFnItem;
begin
  P := Prototype.Entity<TFnItem>;
  Should(Eval(P.Qty mod 2 = 1)).BeTrue;
  Should(Eval(P.Qty mod 2 = 0)).BeFalse;
  Should(Eval(P.Qty div 2 = 3)).BeTrue;
  Should(Eval(P.Qty mod P.Qty = 0)).BeTrue;
  Should(Eval(P.Qty div P.Qty = 1)).BeTrue;
end;

procedure TExpressionFunctionsMemoryTests.Mod_And_Div_Work_On_Plain_Values;
var
  Q, R: IntType;
begin
  // Outside a query the operators compute, like + and -
  Q := 7;
  R := 2;
  Should((Q mod 2).Value).Be(1);
  Should((Q div 2).Value).Be(3);
  Should((Q mod R).Value).Be(1);
  Should((Q div R).Value).Be(3);
end;

procedure TExpressionFunctionsMemoryTests.Coalesce_Replaces_A_Null;
var
  Coalesced: IExpression;
  Zero, Ten: IExpression;
begin
  Zero := TLiteralExpression.Create(TValue.From<Currency>(0));
  Ten := TLiteralExpression.Create(TValue.From<Currency>(10));
  Coalesced := TFunctionExpression.Create(fkCoalesce, Discount, [Zero]);
  // no discount: COALESCE(Discount, 0) = 0
  Should(Eval(TBinaryExpression.Create(Coalesced, Zero, boEqual))).BeTrue;
  Should(Eval(TBinaryExpression.Create(Coalesced, Ten, boEqual))).BeFalse;
  FItem.Discount := 10;
  Should(Eval(TBinaryExpression.Create(Coalesced, Ten, boEqual))).BeTrue;
  Should(Eval(TBinaryExpression.Create(Coalesced, Zero, boEqual))).BeFalse;
end;

procedure TExpressionFunctionsMemoryTests.Nullable_Without_Value_Is_Null;
var
  Ten: IExpression;
begin
  Ten := TLiteralExpression.Create(TValue.From<Currency>(10));
  Should(Eval(TUnaryExpression.Create('Discount', uoIsNull))).BeTrue;
  Should(Eval(TUnaryExpression.Create('Discount', uoIsNotNull))).BeFalse;
  // null compared with a value is not a match, as in SQL
  Should(Eval(TBinaryExpression.Create(Discount, Ten, boEqual))).BeFalse;
  Should(Eval(TBinaryExpression.Create(Discount, Ten, boLessThan))).BeFalse;
  FItem.Discount := 10;
  Should(Eval(TUnaryExpression.Create('Discount', uoIsNull))).BeFalse;
  Should(Eval(TUnaryExpression.Create('Discount', uoIsNotNull))).BeTrue;
  Should(Eval(TBinaryExpression.Create(Discount, Ten, boEqual))).BeTrue;
end;

procedure TExpressionFunctionsMemoryTests.IsNull_Of_A_Prototype_Property_Is_Evaluated;
var
  P: TFnItem;
begin
  P := Prototype.Entity<TFnItem>;
  Should(Eval(P.City.IsNull)).BeFalse;
  Should(Eval(P.City.IsNotNull)).BeTrue;
  // over an expression, not a property name
  Should(Eval(TUnaryExpression.Create(P.City.ToUpper.Expression, uoIsNull))).BeFalse;
  Should(Eval(TUnaryExpression.Create(Discount, uoIsNull))).BeTrue;
end;

procedure TExpressionFunctionsMemoryTests.Aggregate_In_Memory_Says_It_Cannot;
var
  P: TFnItem;
begin
  P := Prototype.Entity<TFnItem>;
  Should(
    procedure
    begin
      Eval(Agg.Sum<Currency>(P.Total) > 10);
    end).Throw<ENotSupportedException>;
end;

procedure TExpressionFunctionsMemoryTests.Order_On_A_Value_Says_So;
var
  P: TFnItem;
begin
  // The order of a query comes from the prototype
  P := Prototype.Entity<TFnItem>;
  Should(P.City.Asc <> nil).BeTrue;
  Should(P.City.Desc <> nil).BeTrue;
  // A value has no column: it says so where the mistake is, not later
  Should(
    procedure
    begin
      FItem.City.Asc;
    end).Throw<ENotSupportedException>;
  Should(
    procedure
    begin
      FItem.City.Desc;
    end).Throw<ENotSupportedException>;
end;

{ TExpressionFunctionsSqlTests }

function TExpressionFunctionsSqlTests.Sql(const ADialect: ISQLDialect;
  const AExpression: IExpression): string;
var
  Gen: TSQLWhereGenerator;
begin
  Gen := TSQLWhereGenerator.Create(ADialect);
  try
    Result := Gen.Generate(AExpression);
  finally
    Gen.Free;
  end;
end;

procedure TExpressionFunctionsSqlTests.Mod_Is_A_Function_Where_There_Is_No_Operator;
var
  P: TFnItem;
begin
  P := Prototype.Entity<TFnItem>;
  Should(Sql(TSQLiteDialect.Create, P.Qty mod 2 = 0)).Contain(' % ');
  Should(Sql(TPostgreSQLDialect.Create, P.Qty mod 2 = 0)).Contain(' % ');
  Should(Sql(TFirebirdDialect.Create, P.Qty mod 2 = 0)).Contain('MOD(');
  Should(Sql(TFirebirdDialect.Create, P.Qty mod 2 = 0)).NotContain('%');
  Should(Sql(TOracleDialect.Create, P.Qty mod 2 = 0)).Contain('MOD(');
end;

procedure TExpressionFunctionsSqlTests.Hour_Per_Dialect;
var
  P: TFnItem;
begin
  P := Prototype.Entity<TFnItem>;
  Should(Sql(TSQLiteDialect.Create, P.When.Hour = 14)).Contain('strftime(''%H''');
  Should(Sql(TPostgreSQLDialect.Create, P.When.Hour = 14)).Contain('EXTRACT(HOUR FROM ');
  // SQL Server has no HOUR() function
  Should(Sql(TSQLServerDialect.Create, P.When.Hour = 14)).Contain('DATEPART(HOUR, ');
  Should(Sql(TMySQLDialect.Create, P.When.Minute = 5)).Contain('MINUTE(');
end;

procedure TExpressionFunctionsSqlTests.AddDays_Per_Dialect;
var
  P: TFnItem;
  D: TDateTime;
begin
  P := Prototype.Entity<TFnItem>;
  D := EncodeDate(2026, 1, 1);
  Should(Sql(TSQLiteDialect.Create, P.When.AddDays(-30) > D)).Contain(', ''-30 days'')');
  Should(Sql(TPostgreSQLDialect.Create, P.When.AddDays(30) > D)).Contain('+ (30) * INTERVAL ''1 day''');
  Should(Sql(TSQLServerDialect.Create, P.When.AddDays(30) > D)).Contain('DATEADD(day, 30, ');
  Should(Sql(TMySQLDialect.Create, P.When.AddDays(30) > D)).Contain('INTERVAL 30 DAY)');
  Should(Sql(TFirebirdDialect.Create, P.When.AddDays(30) > D)).Contain(' + (30))');
end;

procedure TExpressionFunctionsSqlTests.Concat_Per_Dialect;
var
  P: TFnItem;
begin
  P := Prototype.Entity<TFnItem>;
  Should(Sql(TSQLiteDialect.Create, P.City.Concat('x') = 'y')).Contain(' || :p1)');
  Should(Sql(TSQLServerDialect.Create, P.City.Concat('x') = 'y')).Contain('CONCAT(');
  Should(Sql(TMySQLDialect.Create, P.City.Concat('x') = 'y')).Contain('CONCAT(');
end;

procedure TExpressionFunctionsSqlTests.Arguments_Are_Parameters_In_Order;
var
  P: TFnItem;
  Gen: TSQLWhereGenerator;
  Text: string;
begin
  P := Prototype.Entity<TFnItem>;
  Gen := TSQLWhereGenerator.Create(TSQLiteDialect.Create);
  try
    Text := Gen.Generate(P.Name.Replace('a', 'b') = 'c');
    Should(Text).Contain('REPLACE(');
    Should(Text).Contain(', :p1, :p2) = :p3');
    Should(Gen.Params['p1'].AsString).Be('a');
    Should(Gen.Params['p2'].AsString).Be('b');
    Should(Gen.Params['p3'].AsString).Be('c');
  finally
    Gen.Free;
  end;
end;

procedure TExpressionFunctionsSqlTests.Cached_Statement_Gets_The_Same_Parameters;
var
  P: TFnItem;
  Gen: TSqlGenerator<TFnItem>;
  Spec: ISpecification<TFnItem>;
  A1, A2, A3: string;
begin
  // The second generation comes from the SQL cache and its parameters from
  // TSQLParamCollector, which must walk the arguments in the same order.
  P := Prototype.Entity<TFnItem>;
  Spec := TSpecification<TFnItem>.Create(P.Name.Replace('a', 'b') = 'c');
  Gen := TSqlGenerator<TFnItem>.Create(TSQLiteDialect.Create, nil);
  try
    Gen.GenerateSelect(Spec);
    A1 := Gen.Params['p1'].AsString;
    A2 := Gen.Params['p2'].AsString;
    A3 := Gen.Params['p3'].AsString;
    Gen.GenerateSelect(Spec);
    Should(Gen.Params['p1'].AsString).Be(A1);
    Should(Gen.Params['p2'].AsString).Be(A2);
    Should(Gen.Params['p3'].AsString).Be(A3);
  finally
    Gen.Free;
  end;
  Should(A1).Be('a');
  Should(A2).Be('b');
  Should(A3).Be('c');
end;

{ TExpressionFunctionsTPropTests }

function TExpressionFunctionsTPropTests.Info(const AName: string;
  ATypeInfo: Pointer): TPropertyInfo;
begin
  Result := TPropertyInfo.Create(AName, nil, ATypeInfo);
  FInfos := FInfos + [TObject(Result)];
end;

procedure TExpressionFunctionsTPropTests.Setup;
begin
  FItem := TFnItem.Create;
  FItem.Name := '  Maria Silva ';
  FItem.City := 'sp';
  FItem.Total := -12.5;
  FItem.Qty := 7;
  FItem.When := EncodeDateTime(2026, 3, 31, 14, 45, 0, 0);
  FName := Info('Name', TypeInfo(string));
  FCity := Info('City', TypeInfo(string));
  FTotal := Info('Total', TypeInfo(Currency));
  FQty := Info('Qty', TypeInfo(Integer));
  FWhen := Info('When', TypeInfo(TDateTime));
end;

procedure TExpressionFunctionsTPropTests.TearDown;
var
  O: TObject;
begin
  for O in FInfos do
    O.Free;
  FInfos := nil;
  FItem.Free;
end;

function TExpressionFunctionsTPropTests.Eval(const AExpression: IExpression): Boolean;
begin
  Result := TExpressionEvaluator.Evaluate(AExpression, FItem);
end;

procedure TExpressionFunctionsTPropTests.Comparisons_Still_Build_The_Same_Nodes;
begin
  Should(Eval(FCity = 'sp')).BeTrue;
  Should(Eval(FCity <> 'sp')).BeFalse;
  Should(Eval(FQty > 6)).BeTrue;
  Should(Eval(FQty >= 8)).BeFalse;
  Should(Eval(FQty < 8)).BeTrue;
  Should(Eval(FQty <= 6)).BeFalse;
  Should(Eval(FQty.Between(7, 9))).BeTrue;
  Should(Eval(FQty.Between(8, 9))).BeFalse;
  Should(Eval(FQty.In_([1, 7]))).BeTrue;
  Should(Eval(FQty.NotIn([1, 7]))).BeFalse;
  Should(Eval(FCity.StartsWith('s'))).BeTrue;
  Should(Eval(FCity.EndsWith('x'))).BeFalse;
  Should(Eval(FName.Contains('Silva'))).BeTrue;
  Should(Eval(FName.Like('%Maria%'))).BeTrue;
  Should(Eval(FName.NotLike('%Maria%'))).BeFalse;
  Should(Eval(FName.NotLike('%Joao%'))).BeTrue;
  Should(Eval(FCity.IsNull)).BeFalse;
  Should(Eval(FCity.IsNotNull)).BeTrue;
  Should(Eval((FQty > 6) and (FCity = 'rj'))).BeFalse;
  Should(Eval((FQty > 6) or (FCity = 'rj'))).BeTrue;
end;

procedure TExpressionFunctionsTPropTests.Arithmetic_Is_Evaluated;
begin
  Should(Eval(FQty + 3 = 10)).BeTrue;
  Should(Eval(FQty - 3 = 4)).BeTrue;
  Should(Eval(FQty * 2 = 14)).BeTrue;
  Should(Eval(FQty mod 2 = 1)).BeTrue;
  Should(Eval(FQty div 2 = 3)).BeTrue;
  Should(Eval(FQty div 2 = 4)).BeFalse;
  Should(Eval(FQty + FQty = 14)).BeTrue;
  Should(Eval((FQty - 10).Abs = 3)).BeTrue;
  Should(Eval(FTotal.Abs = 12.5)).BeTrue;
  Should(Eval(FTotal.Round = -13)).BeTrue;
end;

procedure TExpressionFunctionsTPropTests.Functions_Are_Evaluated;
begin
  Should(Eval(FCity.ToUpper = 'SP')).BeTrue;
  Should(Eval(FCity.ToUpper = 'RJ')).BeFalse;
  Should(Eval(FName.Trim.ToLower = 'maria silva')).BeTrue;
  Should(Eval(FCity.Len = 2)).BeTrue;
  Should(Eval(FName.Trim.Substring(6, 5) = 'Silva')).BeTrue;
  Should(Eval(FCity.Concat('-').Concat(FCity.ToUpper) = 'sp-SP')).BeTrue;
  Should(Eval(FName.Trim.Replace('Silva', 'Souza') = 'Maria Souza')).BeTrue;
  Should(Eval(FWhen.Year = 2026)).BeTrue;
  Should(Eval(FWhen.Month = 4)).BeFalse;
  Should(Eval(FWhen.Hour = 14)).BeTrue;
  Should(Eval(FWhen.Minute = 45)).BeTrue;
  Should(Eval(FWhen.Date = EncodeDate(2026, 3, 31))).BeTrue;
  Should(Eval(FWhen.AddDays(1).Month = 4)).BeTrue;
  Should(Eval(FCity.Coalesce<string>('??') = 'sp')).BeTrue;
  Should(Eval(FCity.ToUpper.IsNull)).BeFalse;
end;

procedure TExpressionFunctionsTPropTests.Property_Compared_With_Property;
begin
  Should(Eval(FCity = FCity)).BeTrue;
  Should(Eval(FCity = FName)).BeFalse;
  Should(Eval(FQty * 2 > FQty)).BeTrue;
  Should(Eval(FQty < FQty)).BeFalse;
end;

procedure TExpressionFunctionsTPropTests.Sql_Is_The_Same_As_Prop;
var
  P: TFnItem;
  Gen: TSQLWhereGenerator;
  A, B: string;
begin
  P := Prototype.Entity<TFnItem>;
  Gen := TSQLWhereGenerator.Create(TSQLiteDialect.Create);
  try
    Gen.ParamCount := 0;
    A := Gen.Generate((FQty mod 2 = 0) and (FCity.ToUpper = 'SP'));
    Gen.ParamCount := 0;
    B := Gen.Generate((P.Qty mod 2 = 0) and (P.City.ToUpper = 'SP'));
    Should(A).Be(B);
    Gen.ParamCount := 0;
    A := Gen.Generate(FWhen.AddDays(30).Year = 2026);
    Gen.ParamCount := 0;
    B := Gen.Generate(P.When.AddDays(30).Year = 2026);
    Should(A).Be(B);
    Should(A).Contain('30 days');
  finally
    Gen.Free;
  end;
end;

procedure TExpressionFunctionsTPropTests.Uninitialized_Says_So;
var
  Empty: TProp<Integer>;
begin
  Empty := Default(TProp<Integer>);
  Should(
    procedure
    begin
      Eval(Empty > 1);
    end).Throw<EArgumentException>;
end;

procedure TExpressionFunctionsTPropTests.Property_Name_In_Memory_Column_Name_In_Sql;
var
  Item: TFnMapped;
  Gen: TSQLWhereGenerator;
  Sql: string;
begin
  // The node carries the property name. The evaluator reads the property;
  // the column mapper of the entity translates it for the SQL.
  Item := TFnMapped.Create;
  try
    Item.City := 'sp';
    Item.Qty := 7;
    Should(TExpressionEvaluator.Evaluate((FCity.ToUpper = 'SP') and (FQty mod 2 = 1), Item)).BeTrue;
  finally
    Item.Free;
  end;

  Gen := TSQLWhereGenerator.Create(TSQLiteDialect.Create, TSQLColumnMapper<TFnMapped>.Create);
  try
    Sql := Gen.Generate((FCity.ToUpper = 'SP') and (FQty mod 2 = 1));
    Should(Sql).Contain('customer_city');
    Should(Sql).NotContain('City');
    Should(Sql).Contain('Qty');
  finally
    Gen.Free;
  end;
end;

end.
