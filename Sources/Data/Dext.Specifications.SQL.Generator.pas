{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2025 Cesar Romero & Dext Contributors             }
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
{                                                                           }
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2025-12-08                                                      }
{                                                                           }
{***************************************************************************}
unit Dext.Specifications.SQL.Generator;

interface

uses
  System.Character,
  System.Classes,
  System.Rtti,
  System.SysUtils,
  System.TypInfo,
  System.Variants,
  Data.DB,
  Dext.Collections,
  Dext.Collections.Base,
  Dext.Collections.Dict,
  Dext.Entity.Attributes,
  Dext.Entity.Cache,
  Dext.Entity.Core,
  Dext.Entity.Dialects,
  Dext.Entity.Mapping,
  Dext.Entity.Naming,
  Dext.Entity.TypeConverters,
  Dext.MultiTenancy,
  Dext.Specifications.Interfaces,
  Dext.Specifications.Types,
  Dext.Types.Nullable,
  Dext.Types.UUID,
  Dext.Utils,
  Dext.Core.Reflection;

type
  ISQLColumnMapper = interface
    ['{6C3E8F9A-1B2C-4D5E-9F0A-1B2C3D4E5F6A}']
    function MapColumn(const AName: string): string;
  end;

  /// <summary>
  ///   Translates a Expression Tree into a SQL WHERE clause and Parameters.
  /// </summary>
  TSQLWhereGenerator = class
  private
    FSQL: TStringBuilder;
    FParams: IDictionary<string, TValue>;
    FParamCount: Integer;
    FDialect: ISQLDialect;
    FColumnMapper: ISQLColumnMapper;
    FQualifyUnaliasedColumns: Boolean;
    FBaseTableName: string;
    FBaseOwner: string;
    FJoins: TArray<IJoin>;
    FCorrelated: Boolean;

    procedure ProcessSubquery(const C: TSubqueryExpression);
    procedure ProcessFunction(const C: TFunctionExpression);
    procedure ProcessBinary(const C: TBinaryExpression);
    procedure ProcessArithmetic(const C: TArithmeticExpression);
    procedure ProcessLogical(const C: TLogicalExpression);
    procedure ProcessUnary(const C: TUnaryExpression);
    procedure ProcessConstant(const C: TConstantExpression);
    procedure ProcessProperty(const C: TPropertyExpression);
    procedure ProcessAggregate(const C: TAggregateExpression);
    procedure ProcessJsonProperty(const C: TJsonPropertyExpression);
    procedure ProcessLiteral(const C: TLiteralExpression);

    procedure ResolveSQL(const AExpression: IExpression);
    
    function GetNextParamName: string;
    function GetBinaryOpSQL(Op: TBinaryOperator): string;
    function GetArithmeticOpSQL(Op: TArithmeticOperator): string;
    function GetLogicalOpSQL(Op: TLogicalOperator): string;
    function GetUnaryOpSQL(Op: TUnaryOperator): string;

    function MapColumn(const AName: string): string;
    function QuoteColumnOrAlias(const AName: string): string;
    function QualifierOf(const AOwner: string; out AIsBase: Boolean): string;
  public
    constructor Create(ADialect: ISQLDialect; AMapper: ISQLColumnMapper = nil;
      AQualifyUnaliasedColumns: Boolean = False; const ABaseTableName: string = '');
    destructor Destroy; override;
    
    function Generate(const AExpression: IExpression): string;
    
    property Params: IDictionary<string, TValue> read FParams;
    property ParamCount: Integer read FParamCount write FParamCount;
    /// <summary>The joins of the query. With them, a property that knows the
    ///   table of its entity (a prototype property) is qualified with the
    ///   alias of that table.</summary>
    property Joins: TArray<IJoin> read FJoins write FJoins;
    /// <summary>True inside a subquery: a property of another table (the
    ///   outer query) is qualified with the name of that table.</summary>
    property Correlated: Boolean read FCorrelated write FCorrelated;
    /// <summary>The table of the entity the query reads from, as the
    ///   prototype properties name it.</summary>
    property BaseOwner: string read FBaseOwner write FBaseOwner;
  end;

  TSQLColumnMapper<T: class> = class(TInterfacedObject, ISQLColumnMapper)
  private
    FNamingStrategy: INamingStrategy;
  public
    constructor Create(ANamingStrategy: INamingStrategy = nil);
    destructor Destroy; override;
    function MapColumn(const AName: string): string;
    property NamingStrategy: INamingStrategy read FNamingStrategy write FNamingStrategy;
  end;

  /// <summary>A column declared by a class of a TPH hierarchy.</summary>
  TDeclaredColumn = record
    Prop: TRttiProperty;
    ColumnName: string;
  end;

  TSQLGeneratorHelper = class
  public
    /// <summary>Renames the parameters of a statement to p(AFirst+1), p(AFirst+2)...
    ///   keeping their relative order (p1, p2, ... p10), so a subquery can be
    ///   embedded in another statement.</summary>
    class function RenumberParams(const ASQL: string;
      const AParams: IDictionary<string, TValue>; AFirst: Integer;
      out ANewSQL: string): TArray<TSubqueryParam>; static;
    /// <summary>Mapped columns declared by the class of AMap itself (not inherited): used by TPH.</summary>
    class function GetDeclaredColumns(AMap: TEntityMap; ANamingStrategy: INamingStrategy): TArray<TDeclaredColumn>; static;
    class function GetCascadeSQL(AAction: TCascadeAction): string;
    class function GetColumnNameForProperty(ATyp: TRttiType; const APropName: string; ANamingStrategy: INamingStrategy = nil): string;
    class function GetRelatedTableAndPK(AClass: TClass; out ATable, ASchema, APK: string; ANamingStrategy: INamingStrategy = nil): Boolean;
    /// <summary>The dialect of ADialect, recognized from its quoting when
    ///   GetDialect does not say.</summary>
    class function ResolveDialect(const ADialect: ISQLDialect): TDatabaseDialect; static;
  end;

  /// <summary>
  ///   Helper class to generate SQL for Many-to-Many join table operations.
  /// </summary>
  TJoinTableSQLHelper = class
  public
    /// <summary>
    ///   The columns of one side of a join table. A composite key lists its
    ///   columns separated by commas, in the order of the key properties.
    /// </summary>
    class function SplitColumns(const AList: string): TArray<string>;
    class function GenerateInsert(ADialect: ISQLDialect; 
      const AJoinTable, ALeftColumn, ARightColumn: string): string;
    class function GenerateDelete(ADialect: ISQLDialect;
      const AJoinTable, ALeftColumn, ARightColumn: string): string;
    class function GenerateDeleteByLeft(ADialect: ISQLDialect;
      const AJoinTable, ALeftColumn: string): string;
    /// <summary>
    ///   SELECT of the right key columns of the rows of one owner.
    /// </summary>
    class function GenerateSelectRight(ADialect: ISQLDialect;
      const AJoinTable, ALeftColumn, ARightColumn: string): string;
    /// <summary>
    ///   SELECT of the left and right key columns of the rows of AOwnerCount
    ///   owners; the parameters :p1.. follow the owners, column by column.
    /// </summary>
    class function GenerateSelectByLeft(ADialect: ISQLDialect;
      const AJoinTable, ALeftColumn, ARightColumn: string;
      AOwnerCount: Integer): string;
    /// <summary>
    ///   CREATE TABLE of the join table: composite key and one foreign key
    ///   per side. The referenced tables arrive already quoted.
    /// </summary>
    class function GenerateCreateTable(ADialect: ISQLDialect;
      const AJoinTable, ALeftColumn, ALeftType, ARightColumn, ARightType,
      ALeftRefTable, ALeftRefColumn, ARightRefTable,
      ARightRefColumn: string): string; overload;
    /// <summary>
    ///   The same for keys of any number of columns: each side lists its
    ///   columns, their types and the referenced columns, in key order.
    /// </summary>
    class function GenerateCreateTable(ADialect: ISQLDialect;
      const AJoinTable: string;
      const ALeftColumns, ALeftTypes, ARightColumns,
      ARightTypes: TArray<string>; const ALeftRefTable: string;
      const ALeftRefColumns: TArray<string>; const ARightRefTable: string;
      const ARightRefColumns: TArray<string>): string; overload;
  end;

  /// <summary>
  ///   Generates SQL for CRUD operations (Insert, Update, Delete).
  /// </summary>
  TSQLGenerator<T: class> = class
  private
    FDialect: ISQLDialect;
    FParams: IDictionary<string, TValue>;
    FParamTypes: IDictionary<string, TFieldType>;  // Explicit types from [DbType] attribute
    FParamCount: Integer;
    FMap: TEntityMap;
    FNamingStrategy: INamingStrategy;
    // Properties to control filtering
    FIgnoreQueryFilters: Boolean;
    FIgnoredFilterNames: TArray<string>;
    FOnlyDeleted: Boolean;
    FCorrelated: Boolean;
    FSchema: string;
    FContext: IDbContext;
    FTenantProvider: ITenantProvider;

    procedure Initialize(ADialect: ISQLDialect; AMap: TEntityMap; ATenantProvider: ITenantProvider);
  protected
    function GetNextParamName: string;
    function GetTableName: string;
    function GetSoftDeleteFilter: string;
    function GetDiscriminatorFilter: string;
    function GetDiscriminatorValueSQL: string;
    // Table-per-hierarchy support
    function IsHierarchyMember: Boolean;
    function IsRootMap(AMap: TEntityMap): Boolean;
    function GetHierarchyRoot: TEntityMap;
    function GetSubtypeMaps(ARoot: TEntityMap): TArray<TEntityMap>;
    function GetHierarchyColumns: TArray<string>;
    function FilterNameIsIgnored(const AName: string): Boolean;
    
    function GetDialectEnum: TDatabaseDialect;
    function GetJoinTypeSQL(AType: TJoinType): string;
    function GenerateJoins(const AJoins: TArray<IJoin>): string;
    /// <summary>The qualifier (table or alias) of the columns of the entity whose
    ///   table is AOwner, in a query with joins; '' when AOwner is unknown.</summary>
    function QualifierForOwner(const AOwner, ABaseTableName: string;
      const AJoins: TArray<IJoin>; out AIsBase: Boolean): string;
    function GenerateGroupBy(const AGroupBy: TArray<string>;
      const ABaseTableName: string; const AJoins: TArray<IJoin>): string;
    function QuoteColumnOrAlias(const AName: string): string;
    function QualifyBaseColumn(const AColumnName, ABaseTableName: string; AHasJoins: Boolean): string;
    function TryUnwrapSmartValue(var AValue: TValue): Boolean;
    function IsTenantAwareEntity: Boolean;
    procedure AppendTenantWhereParams(SBWhere: TStringBuilder; var AFirstWhere: Boolean);
    procedure AppendTenantWhereTemplate(SBWhere: TStringBuilder; var AFirstWhere: Boolean;
      AWhereProps: IList<TPair<TRttiProperty, string>>);
  public
    constructor Create(ADialect: ISQLDialect; AMap: TEntityMap = nil; ATenantProvider: ITenantProvider = nil); overload;
    constructor Create(AContext: IDbContext; AMap: TEntityMap = nil; ATenantProvider: ITenantProvider = nil); overload;
    destructor Destroy; override;
    
    property IgnoreQueryFilters: Boolean read FIgnoreQueryFilters write FIgnoreQueryFilters;
    property IgnoredFilterNames: TArray<string> read FIgnoredFilterNames write FIgnoredFilterNames;
    /// <summary>SQL fragment for active (non-ignored) global query filters.</summary>
    function GetQueryFiltersSQL: string;
    property OnlyDeleted: Boolean read FOnlyDeleted write FOnlyDeleted;
    /// <summary>True when the SELECT is a subquery of another statement: the
    ///   columns are qualified with their table.</summary>
    property Correlated: Boolean read FCorrelated write FCorrelated;
    property Schema: string read FSchema write FSchema;
    property NamingStrategy: INamingStrategy read FNamingStrategy write FNamingStrategy;
    
    function GenerateInsertTemplate(out AProps: IList<TPair<TRttiProperty, string>>): string;
    function GenerateUpdateTemplate(out ASetProps, AWhereProps: IList<TPair<TRttiProperty, string>>): string;
    function GenerateDeleteTemplate(out AWhereProps: IList<TPair<TRttiProperty, string>>): string;
    /// <summary>Generates a parameterized INSERT statement for the entity.</summary>
    function GenerateInsert(const AEntity: T): string;
    /// <summary>Generates a parameterized UPDATE statement for the entity using its Primary Key.</summary>
    function GenerateUpdate(const AEntity: T): string;
    /// <summary>Generates a parameterized DELETE statement for the entity using its Primary Key.</summary>
    function GenerateDelete(const AEntity: T): string;
    
    function GenerateSelect(const ASpec: ISpecification<T>): string; overload;
    function GenerateSelect: string; overload;
    function GenerateCount(const ASpec: ISpecification<T>): string; overload;
    function GenerateCount: string; overload;
    function GenerateCreateTable(const ATableName: string): string;
    
    property Params: IDictionary<string, TValue> read FParams;
    property ParamTypes: IDictionary<string, TFieldType> read FParamTypes;
  end;

  TSQLParamCollector = class
  private
    FParams: IDictionary<string, TValue>;
    FParamCount: Integer;
    FDialect: TDatabaseDialect;

    function GetNextParamName: string;
    procedure Resolve(const Ex: IExpression);
    procedure ProcessBinary(const C: TBinaryExpression);
    procedure ProcessArithmetic(const C: TArithmeticExpression);
    procedure ProcessLogical(const C: TLogicalExpression);
    procedure ProcessUnary(const C: TUnaryExpression);
    procedure ProcessLiteral(const C: TLiteralExpression);
    procedure ProcessSubquery(const C: TSubqueryExpression);
    procedure ProcessFunction(const C: TFunctionExpression);
  public
    /// <param name="ADialect">The dialect the cached statement was generated
    ///   for: StartsWith / EndsWith / Contains escape their value per dialect.</param>
    constructor Create(AParams: IDictionary<string, TValue>;
      ADialect: TDatabaseDialect = ddUnknown);
    procedure Collect(const AExpression: IExpression);
  end;

implementation

uses
  Dext.Entity.Context,
  Dext.Entity.Tenancy;

// The escape character for StartsWith / EndsWith / Contains. Not a backslash:
// in MySQL string literals the backslash is itself an escape character.
const
  LikeEscapeChar = '!';

/// <summary>The dialect of AD, recognized from its quoting when GetDialect
///   does not say. The where generator and the parameter collector use the
///   same function, so that a cached statement gets the same parameters.</summary>
function ResolveDialect(const AD: ISQLDialect): TDatabaseDialect;
var
  Quoted: string;
begin
  Result := ddUnknown;
  if AD = nil then
    Exit;
  Result := AD.GetDialect;
  if Result = ddUnknown then
  begin
    Quoted := AD.QuoteIdentifier('t');
    if Quoted.StartsWith('[') then Result := ddSQLServer
    else if Quoted.StartsWith('`') then Result := ddMySQL
    else if Quoted.StartsWith('"') then
    begin
       if SameText(AD.BooleanToSQL(True), 'TRUE') then Result := ddPostgreSQL
       else Result := ddSQLite;
    end;
  end;
end;

/// <summary>The LIKE pattern for StartsWith / EndsWith / Contains: the value
///   with every character LIKE treats as special escaped by LikeEscapeChar,
///   plus the wildcards of the operator. SQL Server also reads [ as the start
///   of a character class.</summary>
function LiteralLikePattern(const AValue: string; AOperator: TBinaryOperator;
  ADialect: TDatabaseDialect): string;
var
  SB: TStringBuilder;
  C: Char;
begin
  SB := TStringBuilder.Create(Length(AValue) + 8);
  try
    if AOperator in [boEndsWith, boContains] then
      SB.Append('%');
    for C in AValue do
    begin
      if (C = LikeEscapeChar) or (C = '%') or (C = '_') or
        ((C = '[') and (ADialect = ddSQLServer)) then
        SB.Append(LikeEscapeChar);
      SB.Append(C);
    end;
    if AOperator in [boStartsWith, boContains] then
      SB.Append('%');
    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

/// <summary>True when StartsWith is written as STARTING WITH :p instead of a
///   LIKE. On Firebird a LIKE with a parameter never uses an index (PLAN
///   NATURAL: every row is read), while STARTING WITH :p does, and it has no
///   wildcards, so the value goes as it is. Measured on Firebird 5, one
///   million rows, a VARCHAR parameter: LIKE :p ESCAPE '!' 640 ms with
///   1,000,009 natural reads, STARTING WITH :p 1-8 ms with indexed reads
///   only; the same rows in every case tried.</summary>
function UsesStartingWith(AOperator: TBinaryOperator;
  ADialect: TDatabaseDialect): Boolean;
begin
  Result := (AOperator = boStartsWith) and (ADialect = ddFirebird);
end;

/// <summary>The parameter value for StartsWith / EndsWith / Contains: the
///   value itself for STARTING WITH, the escaped LIKE pattern otherwise.
///   TSQLWhereGenerator and TSQLParamCollector both use it.</summary>
function LiteralMatchValue(const AValue: string; AOperator: TBinaryOperator;
  ADialect: TDatabaseDialect): string;
begin
  if UsesStartingWith(AOperator, ADialect) then
    Result := AValue
  else
    Result := LiteralLikePattern(AValue, AOperator, ADialect);
end;

{ TSQLParamCollector }

constructor TSQLParamCollector.Create(AParams: IDictionary<string, TValue>;
  ADialect: TDatabaseDialect);
begin
  FDialect := ADialect;
  FParams := AParams;
  FParamCount := 0; 
end;

function TSQLParamCollector.GetNextParamName: string;
begin
  Inc(FParamCount);
  Result := 'p' + IntToStr(FParamCount);
end;

procedure TSQLParamCollector.Collect(const AExpression: IExpression);
begin
  if AExpression <> nil then
    Resolve(AExpression);
end;

procedure TSQLParamCollector.Resolve(const Ex: IExpression);
begin
  if Ex is TBinaryExpression then
    ProcessBinary(TBinaryExpression(Ex))
  else if Ex is TLogicalExpression then
    ProcessLogical(TLogicalExpression(Ex))
  else if Ex is TUnaryExpression then
    ProcessUnary(TUnaryExpression(Ex))
  else if Ex is TArithmeticExpression then
    ProcessArithmetic(TArithmeticExpression(Ex))
  else if Ex is TConstantExpression then
    // No params
  else if Ex is TPropertyExpression then
    // No params
  else if Ex is TAggregateExpression then
    // No params
  else if Ex is TSubqueryExpression then
    ProcessSubquery(TSubqueryExpression(Ex))
  else if Ex is TFunctionExpression then
    ProcessFunction(TFunctionExpression(Ex))
  else if Ex is TJsonPropertyExpression then
    // No params
  else if Ex is TLiteralExpression then
    ProcessLiteral(TLiteralExpression(Ex))
  else
    raise Exception.Create('Unknown expression type in ParamCollector: ' + Ex.ToString);
end;

procedure TSQLParamCollector.ProcessSubquery(const C: TSubqueryExpression);
var
  SubSQL: string;
  Items: TArray<TSubqueryParam>;
  Item: TSubqueryParam;
begin
  if C.Operand <> nil then
    Resolve(C.Operand);
  Items := C.Subquery.Build(FParamCount, SubSQL);
  for Item in Items do
    FParams.Add(Item.Name, Item.Value);
  Inc(FParamCount, Length(Items));
end;

procedure TSQLParamCollector.ProcessBinary(const C: TBinaryExpression);
var
  I: Integer;
  ArrayValue: TValue;
  PName: string;
  PVal: TValue;
begin
  // Standard traversal order must match TSQLWhereGenerator exactly:
  // 1. IN/NOT IN with Array -> Loop elements
  // 2. Others -> Resolve Left -> Resolve Right (or Literal)
  
  if (C.BinaryOperator = boIn) or (C.BinaryOperator = boNotIn) then
  begin
    if (C.Right is TLiteralExpression) and TLiteralExpression(C.Right).Value.IsArray then
    begin
       ArrayValue := TLiteralExpression(C.Right).Value;
       for I := 0 to ArrayValue.GetArrayLength - 1 do
       begin
         PName := GetNextParamName;
         PVal := ArrayValue.GetArrayElement(I);
         FParams.Add(PName, PVal);
       end;
       
       // Important: Must resolve Left side as it might contain parameters too!
       Resolve(C.Left);
       Exit;
    end;
  end;
  
  Resolve(C.Left);
  
  if C.Right is TLiteralExpression then
  begin
    // Same parameter value as TSQLWhereGenerator.ProcessBinary.
    if C.BinaryOperator in [boStartsWith, boEndsWith, boContains] then
      FParams.Add(GetNextParamName, TValue.From<string>(LiteralMatchValue(
        TLiteralExpression(C.Right).Value.ToString, C.BinaryOperator, FDialect)))
    else
      FParams.Add(GetNextParamName, TLiteralExpression(C.Right).Value);
  end
  else
    Resolve(C.Right);
end;

procedure TSQLParamCollector.ProcessArithmetic(const C: TArithmeticExpression);
begin
  Resolve(C.Left);
  Resolve(C.Right);
end;

procedure TSQLParamCollector.ProcessLogical(const C: TLogicalExpression);
begin
  Resolve(C.Left);
  Resolve(C.Right);
end;

procedure TSQLParamCollector.ProcessUnary(const C: TUnaryExpression);
begin
  if C.UnaryOperator = uoNot then
    Resolve(C.Expression)
  else if C.Expression <> nil then
    // IsNull/IsNotNull over an expression: a function in it can have
    // parameters (Coalesce, Concat, Replace)
    Resolve(C.Expression);
end;

procedure TSQLParamCollector.ProcessFunction(const C: TFunctionExpression);
var
  Arg: IExpression;
begin
  // Same order as TSQLWhereGenerator.ProcessFunction: operand, then arguments
  Resolve(C.Operand);
  for Arg in C.Args do
    Resolve(Arg);
end;

procedure TSQLParamCollector.ProcessLiteral(const C: TLiteralExpression);
begin
  FParams.Add(GetNextParamName, C.Value);
end;

{ TSQLGeneratorHelper }

class function TSQLGeneratorHelper.RenumberParams(const ASQL: string;
  const AParams: IDictionary<string, TValue>; AFirst: Integer;
  out ANewSQL: string): TArray<TSubqueryParam>;
var
  Names: TArray<string>;
  Pair: TPair<string, TValue>;
  Map: IDictionary<string, string>;
  SB: TStringBuilder;
  I, J, N: Integer;
  Tmp, Name, NewName: string;
  C: Char;

  function Before(const A, B: string): Boolean;
  begin
    // p2 before p10: shorter first, then alphabetical
    if Length(A) <> Length(B) then
      Result := Length(A) < Length(B)
    else
      Result := A < B;
  end;

begin
  SetLength(Names, 0);
  for Pair in AParams do
  begin
    SetLength(Names, Length(Names) + 1);
    Names[High(Names)] := Pair.Key;
  end;
  for I := 1 to High(Names) do
  begin
    Tmp := Names[I];
    J := I - 1;
    while (J >= 0) and Before(Tmp, Names[J]) do
    begin
      Names[J + 1] := Names[J];
      Dec(J);
    end;
    Names[J + 1] := Tmp;
  end;

  Map := TCollections.CreateDictionary<string, string>;
  SetLength(Result, Length(Names));
  for I := 0 to High(Names) do
  begin
    NewName := 'p' + IntToStr(AFirst + I + 1);
    Map.Add(Names[I], NewName);
    Result[I].Name := NewName;
    Result[I].Value := AParams[Names[I]];
  end;

  SB := TStringBuilder.Create;
  try
    I := 1;
    N := Length(ASQL);
    while I <= N do
    begin
      C := ASQL[I];
      if (C = ':') and (I < N) and CharInSet(ASQL[I + 1], ['A'..'Z', 'a'..'z', '_']) and
         ((I = 1) or (ASQL[I - 1] <> ':')) then
      begin
        J := I + 1;
        while (J <= N) and CharInSet(ASQL[J], ['A'..'Z', 'a'..'z', '0'..'9', '_']) do
          Inc(J);
        Name := Copy(ASQL, I + 1, J - I - 1);
        if Map.TryGetValue(Name, NewName) then
          SB.Append(':').Append(NewName)
        else
          SB.Append(Copy(ASQL, I, J - I));
        I := J;
      end
      else
      begin
        SB.Append(C);
        Inc(I);
      end;
    end;
    ANewSQL := SB.ToString;
  finally
    SB.Free;
  end;
end;

class function TSQLGeneratorHelper.ResolveDialect(const ADialect: ISQLDialect): TDatabaseDialect;
begin
  Result := Dext.Specifications.SQL.Generator.ResolveDialect(ADialect);
end;

class function TSQLGeneratorHelper.GetCascadeSQL(AAction: TCascadeAction): string;
begin
  case AAction of
    caCascade: Result := 'CASCADE';
    caSetNull: Result := 'SET NULL';
    caRestrict: Result := 'RESTRICT';
    else Result := 'NO ACTION';
  end;
end;

class function TSQLGeneratorHelper.GetColumnNameForProperty(ATyp: TRttiType; const APropName: string; ANamingStrategy: INamingStrategy): string;
var
  P: TRttiProperty;
  A: TCustomAttribute;
begin
  Result := APropName; // Default
  P := ATyp.GetProperty(APropName);
  if P <> nil then
  begin
    for A in P.GetAttributes do
    begin
      if A is ColumnAttribute then Exit(ColumnAttribute(A).Name);
    end;
    
    if (Result = APropName) and (ANamingStrategy <> nil) then
      Result := ANamingStrategy.GetColumnName(P);
  end;
end;

class function TSQLGeneratorHelper.GetRelatedTableAndPK(AClass: TClass; out ATable, ASchema, APK: string; ANamingStrategy: INamingStrategy): Boolean;
var
  RTyp: TRttiType;
  RProp: TRttiProperty;
  RAttr, SubAttr: TCustomAttribute;
  HasTableAttr: Boolean;
  HasColAttr: Boolean;
begin
  Result := False;
  ASchema := '';
  RTyp := TReflection.GetMetadata(AClass.ClassInfo).RttiType;
  if RTyp = nil then Exit;
  
  // Table Name
  ATable := RTyp.Name;
  HasTableAttr := False;
  for RAttr in RTyp.GetAttributes do
    if RAttr is TableAttribute then
    begin
      ATable := TableAttribute(RAttr).Name;
      ASchema := TableAttribute(RAttr).Schema;
      HasTableAttr := True;
    end;
      
  if (not HasTableAttr) and (ANamingStrategy <> nil) then
    ATable := ANamingStrategy.GetTableName(AClass);

  // PK
  for RProp in RTyp.GetProperties do
  begin
    for RAttr in RProp.GetAttributes do
    begin
      if RAttr is PrimaryKeyAttribute then
      begin
        APK := RProp.Name;
        HasColAttr := False;
        // Check for Column Attribute on PK
        for SubAttr in RProp.GetAttributes do
          if SubAttr is ColumnAttribute then
          begin
            APK := ColumnAttribute(SubAttr).Name;
            HasColAttr := True;
          end;
          
        if (not HasColAttr) and (ANamingStrategy <> nil) then
          APK := ANamingStrategy.GetColumnName(RProp);
          
        Exit(True);
      end;
    end;
  end;
  
  // Fallback to 'Id'
  RProp := RTyp.GetProperty('Id');
  if RProp <> nil then
  begin
    APK := 'Id';
    HasColAttr := False;
    for RAttr in RProp.GetAttributes do
      if RAttr is ColumnAttribute then
      begin
        APK := ColumnAttribute(RAttr).Name;
        HasColAttr := True;
      end;
      
    if (not HasColAttr) and (ANamingStrategy <> nil) then
       APK := ANamingStrategy.GetColumnName(RProp);
       
    Exit(True);
  end;
end;

{ TJoinTableSQLHelper }

class function TJoinTableSQLHelper.SplitColumns(const AList: string): TArray<string>;
var
  Parts: TArray<string>;
  i: Integer;
begin
  Parts := AList.Split([',']);
  SetLength(Result, Length(Parts));
  for i := 0 to High(Parts) do
    Result[i] := Parts[i].Trim;
end;

// "a", "b"
function QuoteJoinColumns(ADialect: ISQLDialect; const AColumns: TArray<string>): string;
var
  i: Integer;
begin
  Result := '';
  for i := 0 to High(AColumns) do
  begin
    if i > 0 then Result := Result + ', ';
    Result := Result + ADialect.QuoteIdentifier(AColumns[i]);
  end;
end;

// "a" = :p1 AND "b" = :p2, numbering the parameters from AFirst
function JoinColumnsCondition(ADialect: ISQLDialect;
  const AColumns: TArray<string>; AFirst: Integer): string;
var
  i: Integer;
begin
  Result := '';
  for i := 0 to High(AColumns) do
  begin
    if i > 0 then Result := Result + ' AND ';
    Result := Result + Format('%s = :p%d',
      [ADialect.QuoteIdentifier(AColumns[i]), AFirst + i]);
  end;
end;

class function TJoinTableSQLHelper.GenerateInsert(ADialect: ISQLDialect;
  const AJoinTable, ALeftColumn, ARightColumn: string): string;
var
  Columns: TArray<string>;
  Params: string;
  i: Integer;
begin
  // INSERT INTO "JoinTable" ("left_col", "right_col") VALUES (:p1, :p2)
  Columns := SplitColumns(ALeftColumn + ',' + ARightColumn);
  Params := '';
  for i := 0 to High(Columns) do
  begin
    if i > 0 then Params := Params + ', ';
    Params := Params + ':p' + IntToStr(i + 1);
  end;
  Result := Format('INSERT INTO %s (%s) VALUES (%s)',
    [ADialect.QuoteIdentifier(AJoinTable),
     QuoteJoinColumns(ADialect, Columns), Params]);
end;

class function TJoinTableSQLHelper.GenerateDelete(ADialect: ISQLDialect;
  const AJoinTable, ALeftColumn, ARightColumn: string): string;
begin
  // DELETE FROM "JoinTable" WHERE "left_col" = :p1 AND "right_col" = :p2
  Result := Format('DELETE FROM %s WHERE %s',
    [ADialect.QuoteIdentifier(AJoinTable),
     JoinColumnsCondition(ADialect,
       SplitColumns(ALeftColumn + ',' + ARightColumn), 1)]);
end;

class function TJoinTableSQLHelper.GenerateDeleteByLeft(ADialect: ISQLDialect;
  const AJoinTable, ALeftColumn: string): string;
begin
  // DELETE FROM "JoinTable" WHERE "left_col" = :p1
  Result := Format('DELETE FROM %s WHERE %s',
    [ADialect.QuoteIdentifier(AJoinTable),
     JoinColumnsCondition(ADialect, SplitColumns(ALeftColumn), 1)]);
end;

class function TJoinTableSQLHelper.GenerateSelectRight(ADialect: ISQLDialect;
  const AJoinTable, ALeftColumn, ARightColumn: string): string;
begin
  // SELECT "right_col" FROM "JoinTable" WHERE "left_col" = :p1
  Result := Format('SELECT %s FROM %s WHERE %s',
    [QuoteJoinColumns(ADialect, SplitColumns(ARightColumn)),
     ADialect.QuoteIdentifier(AJoinTable),
     JoinColumnsCondition(ADialect, SplitColumns(ALeftColumn), 1)]);
end;

class function TJoinTableSQLHelper.GenerateSelectByLeft(ADialect: ISQLDialect;
  const AJoinTable, ALeftColumn, ARightColumn: string;
  AOwnerCount: Integer): string;
var
  Left: TArray<string>;
  Where: string;
  i: Integer;
begin
  Left := SplitColumns(ALeftColumn);
  Where := '';
  if Length(Left) = 1 then
  begin
    // "left_col" IN (:p1, :p2)
    for i := 1 to AOwnerCount do
    begin
      if i > 1 then Where := Where + ', ';
      Where := Where + ':p' + IntToStr(i);
    end;
    Where := ADialect.QuoteIdentifier(Left[0]) + ' IN (' + Where + ')';
  end
  else
    // ("a" = :p1 AND "b" = :p2) OR ("a" = :p3 AND "b" = :p4)
    for i := 0 to AOwnerCount - 1 do
    begin
      if i > 0 then Where := Where + ' OR ';
      Where := Where + '(' +
        JoinColumnsCondition(ADialect, Left, i * Length(Left) + 1) + ')';
    end;
  Result := Format('SELECT %s, %s FROM %s WHERE %s',
    [QuoteJoinColumns(ADialect, Left),
     QuoteJoinColumns(ADialect, SplitColumns(ARightColumn)),
     ADialect.QuoteIdentifier(AJoinTable), Where]);
end;

class function TJoinTableSQLHelper.GenerateCreateTable(ADialect: ISQLDialect;
  const AJoinTable, ALeftColumn, ALeftType, ARightColumn, ARightType,
  ALeftRefTable, ALeftRefColumn, ARightRefTable,
  ARightRefColumn: string): string;
begin
  Result := GenerateCreateTable(ADialect, AJoinTable,
    SplitColumns(ALeftColumn), TArray<string>.Create(ALeftType),
    SplitColumns(ARightColumn), TArray<string>.Create(ARightType),
    ALeftRefTable, SplitColumns(ALeftRefColumn),
    ARightRefTable, SplitColumns(ARightRefColumn));
end;

class function TJoinTableSQLHelper.GenerateCreateTable(ADialect: ISQLDialect;
  const AJoinTable: string;
  const ALeftColumns, ALeftTypes, ARightColumns,
  ARightTypes: TArray<string>; const ALeftRefTable: string;
  const ALeftRefColumns: TArray<string>; const ARightRefTable: string;
  const ARightRefColumns: TArray<string>): string;
var
  Body: string;
  i: Integer;
begin
  if (Length(ALeftColumns) <> Length(ALeftTypes)) or
     (Length(ALeftColumns) <> Length(ALeftRefColumns)) or
     (Length(ARightColumns) <> Length(ARightTypes)) or
     (Length(ARightColumns) <> Length(ARightRefColumns)) then
    raise Exception.CreateFmt('Join table %s: the columns, their types and ' +
      'the referenced columns must have the same count on each side',
      [AJoinTable]);

  Body := '';
  for i := 0 to High(ALeftColumns) do
    Body := Body + Format('%s %s NOT NULL, ',
      [ADialect.QuoteIdentifier(ALeftColumns[i]), ALeftTypes[i]]);
  for i := 0 to High(ARightColumns) do
    Body := Body + Format('%s %s NOT NULL, ',
      [ADialect.QuoteIdentifier(ARightColumns[i]), ARightTypes[i]]);

  Body := Body + Format('PRIMARY KEY (%s, %s), ' +
    'FOREIGN KEY (%s) REFERENCES %s (%s) ON DELETE CASCADE, ' +
    'FOREIGN KEY (%s) REFERENCES %s (%s) ON DELETE CASCADE',
    [QuoteJoinColumns(ADialect, ALeftColumns),
     QuoteJoinColumns(ADialect, ARightColumns),
     QuoteJoinColumns(ADialect, ALeftColumns), ALeftRefTable,
     QuoteJoinColumns(ADialect, ALeftRefColumns),
     QuoteJoinColumns(ADialect, ARightColumns), ARightRefTable,
     QuoteJoinColumns(ADialect, ARightRefColumns)]);
  Result := ADialect.GetCreateTableSQL(ADialect.QuoteIdentifier(AJoinTable), Body);
end;

{ TSQLWhereGenerator }

constructor TSQLWhereGenerator.Create(ADialect: ISQLDialect; AMapper: ISQLColumnMapper;
  AQualifyUnaliasedColumns: Boolean; const ABaseTableName: string);
begin
  FSQL := TStringBuilder.Create;
  FParams := TCollections.CreateDictionary<string, TValue>;
  FParamCount := 0;
  FDialect := ADialect;
  FColumnMapper := AMapper;
  FQualifyUnaliasedColumns := AQualifyUnaliasedColumns;
  FBaseTableName := ABaseTableName;
end;

destructor TSQLWhereGenerator.Destroy;
begin
  FSQL.Free;
  FParams := nil;
  inherited;
end;

function TSQLWhereGenerator.MapColumn(const AName: string): string;
begin
  if FColumnMapper <> nil then
    Result := FColumnMapper.MapColumn(AName)
  else
    Result := AName;
end;

function TSQLWhereGenerator.QuoteColumnOrAlias(const AName: string): string;
var
  Parts: TArray<string>;
  i: Integer;
begin
  if AName.Contains('.') then
  begin
    Parts := AName.Split(['.']);
    Result := '';
    for i := 0 to High(Parts) do
    begin
      if i > 0 then Result := Result + '.';
      Result := Result + FDialect.QuoteIdentifier(Parts[i]);
    end;
  end
  else
  begin
    if FQualifyUnaliasedColumns and (FBaseTableName <> '') then
      Result := FBaseTableName + '.' + FDialect.QuoteIdentifier(AName)
    else
      Result := FDialect.QuoteIdentifier(AName);
  end;
end;

function TSQLWhereGenerator.Generate(const AExpression: IExpression): string;
begin
  FSQL.Clear;
  FParams.Clear;
  
  if AExpression = nil then
    Exit('');
    
  ResolveSQL(AExpression);
  Result := FSQL.ToString;
end;

function TSQLWhereGenerator.GetNextParamName: string;
begin
  Inc(FParamCount);
  Result := 'p' + IntToStr(FParamCount);
end;

procedure TSQLWhereGenerator.ResolveSQL(const AExpression: IExpression);
begin
  if AExpression is TBinaryExpression then
    ProcessBinary(TBinaryExpression(AExpression))
  else if AExpression is TArithmeticExpression then
    ProcessArithmetic(TArithmeticExpression(AExpression))
  else if AExpression is TLogicalExpression then
    ProcessLogical(TLogicalExpression(AExpression))
  else if AExpression is TUnaryExpression then
    ProcessUnary(TUnaryExpression(AExpression))
  else if AExpression is TConstantExpression then
    ProcessConstant(TConstantExpression(AExpression))
  else if AExpression is TPropertyExpression then
    ProcessProperty(TPropertyExpression(AExpression))
  else if AExpression is TAggregateExpression then
    ProcessAggregate(TAggregateExpression(AExpression))
  else if AExpression is TSubqueryExpression then
    ProcessSubquery(TSubqueryExpression(AExpression))
  else if AExpression is TFunctionExpression then
    ProcessFunction(TFunctionExpression(AExpression))
  else if AExpression is TJsonPropertyExpression then
    ProcessJsonProperty(TJsonPropertyExpression(AExpression))
  else if AExpression is TLiteralExpression then
    ProcessLiteral(TLiteralExpression(AExpression))
  else
    raise Exception.Create('Unknown expression type: ' + AExpression.ToString);
end;

procedure TSQLWhereGenerator.ProcessBinary(const C: TBinaryExpression);
var
  ParamName: string;
  ArrayValue: TValue;
  I: Integer;
  ParamNames: TStringBuilder;
  SQLCast: string;
  Converter: ITypeConverter;
  DialectEnum: TDatabaseDialect;
  PVal: TValue;
  URType: TRttiType;
  UFValue: TRttiField;
  Lit: TLiteralExpression;
begin
  // Special handling for IN and NOT IN operators
  if (C.BinaryOperator = boIn) or (C.BinaryOperator = boNotIn) then
  begin
    if (C.Right is TLiteralExpression) and TLiteralExpression(C.Right).Value.IsArray then
    begin
      ArrayValue := TLiteralExpression(C.Right).Value;
      ParamNames := TStringBuilder.Create;
      try
        for I := 0 to ArrayValue.GetArrayLength - 1 do
        begin
          ParamName := GetNextParamName;
          PVal := ArrayValue.GetArrayElement(I);
          // Inline unwrap for Smart Types (same logic as TSQLGenerator.TryUnwrapSmartValue)
          if PVal.Kind = tkRecord then
          begin
            URType := TReflection.Context.GetType(PVal.TypeInfo);
            if URType <> nil then
            begin
              UFValue := URType.GetField('FValue');
              if (UFValue <> nil) and
                 (URType.Name.Contains('Prop<') or URType.Name.Contains('TProp') or
                  (URType.Name.EndsWith('Type') and (URType.TypeKind = tkRecord))) then
                PVal := UFValue.GetValue(PVal.GetReferenceToRawData);
            end;
          end;

          if PVal.IsEmpty then
             FParams.Add(ParamName, TValue.Empty)
          else
             FParams.Add(ParamName, PVal);
             
          if I > 0 then ParamNames.Append(', ');
          ParamNames.Append(':').Append(ParamName);
        end;
        
        FSQL.Append('(');
        ResolveSQL(C.Left);
        FSQL.Append(' ')
            .Append(GetBinaryOpSQL(C.BinaryOperator))
            .Append(' (')
            .Append(ParamNames.ToString)
            .Append('))');
      finally
        ParamNames.Free;
      end;
      Exit;
    end;
  end;

  DialectEnum := ResolveDialect(FDialect);

  FSQL.Append('(');
  ResolveSQL(C.Left);
  FSQL.Append(' ');
  if (C.Right is TLiteralExpression) and
    UsesStartingWith(C.BinaryOperator, DialectEnum) then
    FSQL.Append('STARTING WITH')
  else
    FSQL.Append(GetBinaryOpSQL(C.BinaryOperator));
  FSQL.Append(' ');

  if C.Right is TLiteralExpression then
  begin
    Lit := TLiteralExpression(C.Right);
    ParamName := GetNextParamName;

    // StartsWith / EndsWith / Contains: the value is matched literally, so
    // its % and _ are escaped and the LIKE says which escape character it
    // uses; STARTING WITH has no wildcards. The parameter is always a plain
    // string (no uuid/text cast).
    if C.BinaryOperator in [boStartsWith, boEndsWith, boContains] then
    begin
      FParams.Add(ParamName, TValue.From<string>(LiteralMatchValue(
        Lit.Value.ToString, C.BinaryOperator, DialectEnum)));
      FSQL.Append(':').Append(ParamName);
      if not UsesStartingWith(C.BinaryOperator, DialectEnum) then
        FSQL.Append(' ESCAPE ''').Append(LikeEscapeChar).Append('''');
      FSQL.Append(')');
      Exit;
    end;

    FParams.Add(ParamName, Lit.Value);
    
    // Type converter support for SQL casting in WHERE clause
    Converter := TTypeConverterRegistry.Instance.GetConverter(Lit.Value.TypeInfo);
    
    // When comparing JSON property extraction result (returns TEXT) with non-string values,
    // we need to cast the parameter to TEXT for PostgreSQL
    if (DialectEnum = ddPostgreSQL) and (C.Left is TJsonPropertyExpression) and
       (Lit.Value.Kind in [tkInteger, tkInt64, tkFloat]) then
    begin
      SQLCast := ':' + ParamName + '::text';
    end
    else if (DialectEnum = ddPostgreSQL) and 
       ((Lit.Value.TypeInfo = TypeInfo(TGUID)) or 
        (Lit.Value.TypeInfo = TypeInfo(TUUID)) or
        ((Lit.Value.Kind in [tkString, tkUString, tkWString]) and
         ((Length(Lit.Value.AsString) = 36) or (Length(Lit.Value.AsString) = 38)) and
         (Lit.Value.AsString.IndexOf('-') > 0))) then
    begin
       SQLCast := ':' + ParamName + '::uuid';
    end
    else if Converter <> nil then
    begin
      SQLCast := Converter.GetSQLCast(':' + ParamName, DialectEnum);
    end
    else
      SQLCast := ':' + ParamName;

    FSQL.Append(SQLCast);
  end
  else
    ResolveSQL(C.Right);

  FSQL.Append(')');
end;

procedure TSQLWhereGenerator.ProcessArithmetic(const C: TArithmeticExpression);
begin
  // Firebird, InterBase and Oracle have no % operator: MOD(a, b)
  if (C.ArithmeticOperator = aoModulus) and
    (ResolveDialect(FDialect) in [ddFirebird, ddInterbase, ddOracle]) then
  begin
    FSQL.Append('MOD(');
    ResolveSQL(C.Left);
    FSQL.Append(', ');
    ResolveSQL(C.Right);
    FSQL.Append(')');
    Exit;
  end;
  FSQL.Append('(');
  ResolveSQL(C.Left);
  FSQL.Append(' ')
      .Append(GetArithmeticOpSQL(C.ArithmeticOperator))
      .Append(' ');
  ResolveSQL(C.Right);
  FSQL.Append(')');
end;

procedure TSQLWhereGenerator.ProcessLogical(const C: TLogicalExpression);
begin
  FSQL.Append('(');
  ResolveSQL(C.Left);
  FSQL.Append(' ')
      .Append(GetLogicalOpSQL(C.LogicalOperator))
      .Append(' ');
  ResolveSQL(C.Right);
  FSQL.Append(')');
end;

procedure TSQLWhereGenerator.ProcessUnary(const C: TUnaryExpression);
begin
  if C.UnaryOperator = uoNot then
  begin
    FSQL.Append('(NOT ');
    ResolveSQL(C.Expression);
    FSQL.Append(')');
  end
  else
  begin
    // IsNull / IsNotNull
    FSQL.Append('(');
    if C.Expression <> nil then
      ResolveSQL(C.Expression)
    else
      FSQL.Append(QuoteColumnOrAlias(MapColumn(C.PropertyName)));
    
    FSQL.Append(' ')
        .Append(GetUnaryOpSQL(C.UnaryOperator))
        .Append(')');
  end;
end;

function TSQLWhereGenerator.QualifierOf(const AOwner: string; out AIsBase: Boolean): string;
var
  J: IJoin;
begin
  Result := '';
  AIsBase := False;
  if (AOwner = '') or ((Length(FJoins) = 0) and not FCorrelated) then
    Exit;
  // The base table wins when a join reads the same table
  if (FBaseOwner <> '') and (FBaseTableName <> '') and SameText(AOwner, FBaseOwner) then
  begin
    AIsBase := True;
    Exit(FBaseTableName);
  end;
  for J in FJoins do
    if SameText(J.GetTableName, AOwner) then
    begin
      if J.GetAlias <> '' then
        Exit(FDialect.QuoteIdentifier(J.GetAlias));
      Exit(FDialect.QuoteIdentifier(J.GetTableName));
    end;
  // Inside a subquery, any other table is the one of the outer query
  if FCorrelated then
    Result := FDialect.QuoteIdentifier(AOwner);
end;

procedure TSQLWhereGenerator.ProcessFunction(const C: TFunctionExpression);
var
  Start: Integer;
  X: string;
  D: TDatabaseDialect;

  function DatePart(const APart: string; const AStrftime: string;
    const AShort: string): string;
  begin
    case D of
      ddSQLite: Result := 'CAST(strftime(''' + AStrftime + ''', ' + X + ') AS INTEGER)';
      ddMySQL, ddMariaDB, ddSQLServer: Result := AShort + '(' + X + ')';
    else
      Result := 'EXTRACT(' + APart + ' FROM ' + X + ')';
    end;
  end;

  function Captured(const AExpression: IExpression): string;
  var
    From: Integer;
  begin
    From := FSQL.Length;
    ResolveSQL(AExpression);
    Result := FSQL.ToString(From, FSQL.Length - From);
    FSQL.Length := From;
  end;

  function TimePart(const APart, AStrftime: string): string;
  begin
    case D of
      ddSQLite: Result := 'CAST(strftime(''' + AStrftime + ''', ' + X + ') AS INTEGER)';
      ddMySQL, ddMariaDB: Result := APart + '(' + X + ')';
      // SQL Server has YEAR/MONTH/DAY but no HOUR/MINUTE function
      ddSQLServer: Result := 'DATEPART(' + APart + ', ' + X + ')';
    else
      Result := 'EXTRACT(' + APart + ' FROM ' + X + ')';
    end;
  end;

var
  A: TArray<string>;
  I: Integer;
begin
  D := ResolveDialect(FDialect);
  // The operand is written first, then wrapped by the function
  Start := FSQL.Length;
  ResolveSQL(C.Operand);
  X := FSQL.ToString(Start, FSQL.Length - Start);
  FSQL.Length := Start;
  // The arguments next, in order: their parameters are numbered after
  // those of the operand (TSQLParamCollector does the same)
  SetLength(A, Length(C.Args));
  for I := 0 to High(A) do
    A[I] := Captured(C.Args[I]);

  case C.Kind of
    fkAbs: FSQL.Append('ABS(').Append(X).Append(')');
    fkRound: FSQL.Append('ROUND(').Append(X).Append(', ').Append(C.Arg1).Append(')');
    fkCoalesce:
      begin
        FSQL.Append('COALESCE(').Append(X);
        for I := 0 to High(A) do
          FSQL.Append(', ').Append(A[I]);
        FSQL.Append(')');
      end;
    fkHour: FSQL.Append(TimePart('HOUR', '%H'));
    fkMinute: FSQL.Append(TimePart('MINUTE', '%M'));
    fkDate:
      case D of
        ddSQLite, ddMySQL, ddMariaDB: FSQL.Append('DATE(').Append(X).Append(')');
        ddOracle: FSQL.Append('TRUNC(').Append(X).Append(')');
      else
        FSQL.Append('CAST(').Append(X).Append(' AS DATE)');
      end;
    fkConcat:
      if D in [ddMySQL, ddMariaDB, ddSQLServer] then
      begin
        FSQL.Append('CONCAT(').Append(X);
        for I := 0 to High(A) do
          FSQL.Append(', ').Append(A[I]);
        FSQL.Append(')');
      end
      else
      begin
        FSQL.Append('(').Append(X);
        for I := 0 to High(A) do
          FSQL.Append(' || ').Append(A[I]);
        FSQL.Append(')');
      end;
    fkReplace:
      FSQL.Append('REPLACE(').Append(X).Append(', ').Append(A[0])
        .Append(', ').Append(A[1]).Append(')');
    fkAddDays:
      case D of
        ddSQLite:
          FSQL.Append('datetime(').Append(X).Append(', ''')
            .Append(C.Arg1).Append(' days'')');
        ddPostgreSQL:
          FSQL.Append('(').Append(X).Append(' + (').Append(C.Arg1)
            .Append(') * INTERVAL ''1 day'')');
        ddMySQL, ddMariaDB:
          FSQL.Append('DATE_ADD(').Append(X).Append(', INTERVAL ')
            .Append(C.Arg1).Append(' DAY)');
        ddSQLServer:
          FSQL.Append('DATEADD(day, ').Append(C.Arg1).Append(', ')
            .Append(X).Append(')');
      else
        // Firebird, InterBase, Oracle: a date plus a number of days
        FSQL.Append('(').Append(X).Append(' + (').Append(C.Arg1).Append('))');
      end;
    fkUpper: FSQL.Append('UPPER(').Append(X).Append(')');
    fkLower: FSQL.Append('LOWER(').Append(X).Append(')');
    fkLength:
      case D of
        ddSQLServer: FSQL.Append('LEN(').Append(X).Append(')');
        ddFirebird, ddInterbase: FSQL.Append('CHAR_LENGTH(').Append(X).Append(')');
      else
        FSQL.Append('LENGTH(').Append(X).Append(')');
      end;
    fkTrim:
      if D = ddSQLServer then
        FSQL.Append('LTRIM(RTRIM(').Append(X).Append('))')
      else
        FSQL.Append('TRIM(').Append(X).Append(')');
    fkSubstring:
      // The DSL index is zero-based (LINQ); SQL counts from 1
      case D of
        ddFirebird, ddInterbase:
          FSQL.Append('SUBSTRING(').Append(X).Append(' FROM ')
            .Append(C.Arg1 + 1).Append(' FOR ').Append(C.Arg2).Append(')');
        ddPostgreSQL, ddMySQL, ddMariaDB, ddSQLServer:
          FSQL.Append('SUBSTRING(').Append(X).Append(', ')
            .Append(C.Arg1 + 1).Append(', ').Append(C.Arg2).Append(')');
      else
        FSQL.Append('SUBSTR(').Append(X).Append(', ')
          .Append(C.Arg1 + 1).Append(', ').Append(C.Arg2).Append(')');
      end;
    fkYear: FSQL.Append(DatePart('YEAR', '%Y', 'YEAR'));
    fkMonth: FSQL.Append(DatePart('MONTH', '%m', 'MONTH'));
    fkDay: FSQL.Append(DatePart('DAY', '%d', 'DAY'));
  end;
end;

procedure TSQLWhereGenerator.ProcessSubquery(const C: TSubqueryExpression);
var
  SubSQL: string;
  Items: TArray<TSubqueryParam>;
  Item: TSubqueryParam;
begin
  case C.Kind of
    sqIn, sqNotIn:
      begin
        FSQL.Append('(');
        ResolveSQL(C.Operand);
        if C.Kind = sqIn then
          FSQL.Append(' IN (')
        else
          FSQL.Append(' NOT IN (');
      end;
    sqExists: FSQL.Append('EXISTS (');
    sqNotExists: FSQL.Append('NOT EXISTS (');
  end;
  Items := C.Subquery.Build(FParamCount, SubSQL);
  FSQL.Append(SubSQL).Append(')');
  if C.Kind in [sqIn, sqNotIn] then
    FSQL.Append(')');
  for Item in Items do
    FParams.Add(Item.Name, Item.Value);
  Inc(FParamCount, Length(Items));
end;

procedure TSQLWhereGenerator.ProcessProperty(const C: TPropertyExpression);
var
  Qualifier: string;
  IsBase: Boolean;
begin
  Qualifier := QualifierOf(C.Owner, IsBase);
  if Qualifier = '' then
    FSQL.Append(QuoteColumnOrAlias(MapColumn(C.PropertyName)))
  else if IsBase then
    FSQL.Append(Qualifier).Append('.').Append(FDialect.QuoteIdentifier(MapColumn(C.PropertyName)))
  else
    // A joined table: the name is already the column of that entity, which the
    // mapper of the base entity must not translate
    FSQL.Append(Qualifier).Append('.').Append(FDialect.QuoteIdentifier(C.PropertyName));
end;

procedure TSQLWhereGenerator.ProcessAggregate(const C: TAggregateExpression);
const
  Funcs: array[TAggregateKind] of string =
    ('COUNT', 'COUNT', 'SUM', 'AVG', 'MIN', 'MAX');
var
  Operand: IExpression;
begin
  FSQL.Append(Funcs[C.Kind]).Append('(');
  if C.PropertyName = '' then
    FSQL.Append('*')
  else
  begin
    if C.Kind = akCountDistinct then
      FSQL.Append('DISTINCT ');
    Operand := TPropertyExpression.Create(C.PropertyName, C.Owner);
    ResolveSQL(Operand);
  end;
  FSQL.Append(')');
end;

procedure TSQLWhereGenerator.ProcessJsonProperty(const C: TJsonPropertyExpression);
var
  Mapped: string;
begin
  Mapped := MapColumn(C.PropertyName);
  FSQL.Append(FDialect.GetJsonValueSQL(QuoteColumnOrAlias(Mapped), C.JsonPath));
end;

procedure TSQLWhereGenerator.ProcessLiteral(const C: TLiteralExpression);
var
  ParamName: string;
begin
  ParamName := GetNextParamName;
  FParams.Add(ParamName, C.Value);
  FSQL.Append(':').Append(ParamName);
end;

procedure TSQLWhereGenerator.ProcessConstant(const C: TConstantExpression);
begin
  if C.Value then
    FSQL.Append('(1=1)')
  else
    FSQL.Append('(1=0)');
end;

function TSQLWhereGenerator.GetBinaryOpSQL(Op: TBinaryOperator): string;
begin
  case Op of
    boEqual: Result := '=';
    boNotEqual: Result := '<>';
    boGreaterThan: Result := '>';
    boGreaterThanOrEqual: Result := '>=';
    boLessThan: Result := '<';
    boLessThanOrEqual: Result := '<=';
    boLike: Result := 'LIKE';
    boNotLike: Result := 'NOT LIKE';
    boIn: Result := 'IN';
    boNotIn: Result := 'NOT IN';
    boStartsWith, boEndsWith, boContains: Result := 'LIKE';
    boBitwiseAnd: Result := '&';
    boBitwiseOr: Result := '|';
    boBitwiseXor: Result := '#';
  else
    Result := '=';
  end;
end;

function TSQLWhereGenerator.GetArithmeticOpSQL(Op: TArithmeticOperator): string;
begin
  case Op of
    aoAdd: Result := '+';
    aoSubtract: Result := '-';
    aoMultiply: Result := '*';
    aoDivide: Result := '/';
    aoModulus: Result := '%';
    aoIntDivide: Result := '/';
  else
    Result := '+';
  end;
end;

function TSQLWhereGenerator.GetLogicalOpSQL(Op: TLogicalOperator): string;
begin
  case Op of
    loAnd: Result := 'AND';
    loOr: Result := 'OR';
  else
    Result := 'AND';
  end;
end;

function TSQLWhereGenerator.GetUnaryOpSQL(Op: TUnaryOperator): string;
begin
  case Op of
    uoIsNull: Result := 'IS NULL';
    uoIsNotNull: Result := 'IS NOT NULL';
  else
    Result := '';
  end;
end;

{ TSQLColumnMapper<T> }

constructor TSQLColumnMapper<T>.Create(ANamingStrategy: INamingStrategy);
begin
  inherited Create;
  FNamingStrategy := ANamingStrategy;
end;

destructor TSQLColumnMapper<T>.Destroy;
begin
  inherited;
end;

function TSQLColumnMapper<T>.MapColumn(const AName: string): string;
var
  Typ: TRttiType;
  Prop: TRttiProperty;
  Attr: TCustomAttribute;
  PropMap: TPropertyMap;
begin
  Result := AName;
  Typ := TReflection.GetMetadata(TypeInfo(T)).RttiType;
  Prop := Typ.GetProperty(AName);
  if Prop <> nil then
  begin
    PropMap := nil;
    if TModelBuilder.Instance.HasMap(TypeInfo(T)) then
      TModelBuilder.Instance.GetMap(TypeInfo(T)).Properties.TryGetValue(Prop.Name, PropMap);

    if (PropMap <> nil) and (PropMap.ColumnName <> '') then
      Exit(PropMap.ColumnName);

    for Attr in Prop.GetAttributes do
    begin
      if Attr is ColumnAttribute then Exit(ColumnAttribute(Attr).Name);
      if Attr is ForeignKeyAttribute then Exit(ForeignKeyAttribute(Attr).ColumnName);
    end;

    if (Result = Prop.Name) and (FNamingStrategy <> nil) then
      Result := FNamingStrategy.GetColumnName(Prop);
  end;
end;

{ TSQLGenerator<T> }

constructor TSQLGenerator<T>.Create(AContext: IDbContext; AMap: TEntityMap; ATenantProvider: ITenantProvider);
begin
  Initialize(AContext.Dialect, AMap, ATenantProvider);
  FContext := AContext;
  if FContext <> nil then
    FNamingStrategy := FContext.NamingStrategy;
end;

constructor TSQLGenerator<T>.Create(ADialect: ISQLDialect; AMap: TEntityMap; ATenantProvider: ITenantProvider);
begin
  Initialize(ADialect, AMap, ATenantProvider);
end;

procedure TSQLGenerator<T>.Initialize(ADialect: ISQLDialect; AMap: TEntityMap; ATenantProvider: ITenantProvider);
begin
  FDialect := ADialect;
  FMap := AMap;
  if FMap = nil then
    FMap := TModelBuilder.Instance.GetMap(TypeInfo(T));
    
  if FMap <> nil then
    FSchema := FMap.Schema;
    
  if (FNamingStrategy = nil) then
    FNamingStrategy := TDefaultNamingStrategy.Create;

  FTenantProvider := ATenantProvider;
  FParams := TCollections.CreateDictionary<string, TValue>;
  FParamTypes := TCollections.CreateDictionary<string, TFieldType>;
  FParamCount := 0;
end;

destructor TSQLGenerator<T>.Destroy;
begin
  FParams := nil;
  FParamTypes := nil;
  inherited;
end;

function TSQLGenerator<T>.GetNextParamName: string;
begin
  Inc(FParamCount);
  Result := 'p' + IntToStr(FParamCount);
end;

function TSQLGenerator<T>.IsTenantAwareEntity: Boolean;
begin
  Result := (PTypeInfo(TypeInfo(T)).Kind = tkClass) and
    (GetTypeData(TypeInfo(T))^.ClassType.GetInterfaceEntry(ITenantAware) <> nil);
end;

procedure TSQLGenerator<T>.AppendTenantWhereParams(SBWhere: TStringBuilder;
  var AFirstWhere: Boolean);
var
  ParamName: string;
begin
  if FIgnoreQueryFilters then
    Exit;
  if not IsTenantAwareEntity then
    Exit;
  if (FTenantProvider = nil) or (FTenantProvider.Tenant = nil) then
    Exit;

  ParamName := GetNextParamName;
  FParams.Add(ParamName, FTenantProvider.Tenant.Id);
  if not AFirstWhere then
    SBWhere.Append(' AND ');
  AFirstWhere := False;
  SBWhere.Append(FDialect.QuoteIdentifier('TenantId')).Append(' = :').Append(ParamName);
end;

procedure TSQLGenerator<T>.AppendTenantWhereTemplate(SBWhere: TStringBuilder;
  var AFirstWhere: Boolean; AWhereProps: IList<TPair<TRttiProperty, string>>);
var
  Typ: TRttiType;
  Prop: TRttiProperty;
  TenantProp: TRttiProperty;
begin
  if FIgnoreQueryFilters then
    Exit;
  if not IsTenantAwareEntity then
    Exit;
  if (FTenantProvider = nil) or (FTenantProvider.Tenant = nil) then
    Exit;
  if AWhereProps = nil then
    Exit;

  TenantProp := nil;
  Typ := TReflection.Context.GetType(TypeInfo(T));
  for Prop in Typ.GetProperties do
    if SameText(Prop.Name, 'TenantId') then
    begin
      TenantProp := Prop;
      Break;
    end;
  if TenantProp = nil then
    Exit;

  if not AFirstWhere then
    SBWhere.Append(' AND ');
  AFirstWhere := False;
  SBWhere.Append(FDialect.QuoteIdentifier('TenantId')).Append(' = :TenantId');
  AWhereProps.Add(TPair<TRttiProperty, string>.Create(TenantProp, 'TenantId'));
end;

function TSQLGenerator<T>.GetTableName: string;
var
  Typ: TRttiType;
  Attr: TCustomAttribute;
  LSortedSchema: string;
  LDotPos: Integer;
  LRawTable: string;
begin
  if (FMap <> nil) and (FMap.TableName <> '') then
    LRawTable := FMap.TableName
  else
  begin
    LRawTable := '';
    Typ := TReflection.Context.GetType(T);
    
    // Check TableAttribute
    for Attr in Typ.GetAttributes do
      if Attr is TableAttribute then
        if TableAttribute(Attr).Name <> '' then
          LRawTable := TableAttribute(Attr).Name;
    
    // Fallback to NamingStrategy or class name
    if LRawTable = '' then
    begin
      if FNamingStrategy <> nil then
        LRawTable := FNamingStrategy.GetTableName(T)
      else
      begin
        // Ultimate fallback: remove T prefix from class name
        LRawTable := Typ.Name;
        if (Length(LRawTable) > 1) and (LRawTable[1] = 'T') and CharInSet(LRawTable[2], ['A'..'Z']) then
          LRawTable := Copy(LRawTable, 2, MaxInt);
      end;
    end;
  end;

  // Resolve active schema: Tenant (Dynamic) > Entity Map (Static)
  LSortedSchema := FSchema;
  if (FTenantProvider <> nil) and (FTenantProvider.Tenant <> nil) and (FTenantProvider.Tenant.Schema <> '') then
    LSortedSchema := FTenantProvider.Tenant.Schema;

  // Split schema if provided in table name (e.g. 'schema.table')
  LDotPos := LRawTable.IndexOf('.');
  if LDotPos >= 0 then
  begin
    if LSortedSchema = '' then
      LSortedSchema := LRawTable.Substring(0, LDotPos);
    LRawTable := LRawTable.Substring(LDotPos + 1);
  end;

  // Final Quote
  Result := FDialect.QuoteIdentifier(LRawTable);
  
  if (LSortedSchema <> '') and FDialect.UseSchemaPrefix then
    Result := FDialect.QuoteIdentifier(LSortedSchema) + '.' + Result;
end;

function TSQLGenerator<T>.TryUnwrapSmartValue(var AValue: TValue): Boolean;
begin
  Result := TReflection.TryUnwrapProp(AValue, AValue);
end;

function TSQLGenerator<T>.QualifyBaseColumn(const AColumnName, ABaseTableName: string;
  AHasJoins: Boolean): string;
begin
  if AColumnName.Contains('.') then
    Exit(QuoteColumnOrAlias(AColumnName));

  if AHasJoins then
    Exit(ABaseTableName + '.' + FDialect.QuoteIdentifier(AColumnName));

  Result := FDialect.QuoteIdentifier(AColumnName);
end;

function TSQLGenerator<T>.GetSoftDeleteFilter: string;
var
  Attr: TCustomAttribute;
  IsSoftDelete: Boolean;
  DeletedVal, NotDeletedVal: Variant;
  Prop: TRttiProperty;
  PropMap: TPropertyMap;
  ColumnName: string;
  PropName: string;
  SoftDeleteAttr: SoftDeleteAttribute;
  TargetPropType: PTypeInfo;
  Typ: TRttiType;
  LiteralVal: string;
  IsTargetBool: Boolean;
  BoolVal: Boolean;
  PropColumnName: string;
begin
  Result := '';
  IsSoftDelete := False;
  PropName := '';
  DeletedVal := True;
  NotDeletedVal := False;
  TargetPropType := nil;
  
  Typ := TReflection.Context.GetType(T);
  if Typ = nil then Exit;
  
  if (FMap <> nil) and FMap.IsSoftDelete then
  begin
    IsSoftDelete := True;
    PropName := FMap.SoftDeleteProp;
    DeletedVal := FMap.SoftDeleteDeletedValue;
    NotDeletedVal := FMap.SoftDeleteNotDeletedValue;
  end
  else
  begin
    for Attr in Typ.GetAttributes do
    begin
      if Attr is SoftDeleteAttribute then
      begin
        SoftDeleteAttr := SoftDeleteAttribute(Attr);
        IsSoftDelete := True;
        PropName := SoftDeleteAttr.ColumnName;
        DeletedVal := SoftDeleteAttr.DeletedValue;
        NotDeletedVal := SoftDeleteAttr.NotDeletedValue;
        Break;
      end;
    end;
  end;

  if not IsSoftDelete then Exit;

  ColumnName := PropName;

  for Prop in Typ.GetProperties do
  begin
    PropColumnName := Prop.Name;

    if (FMap <> nil) and FMap.Properties.TryGetValue(Prop.Name, PropMap) then
    begin
       if PropMap.ColumnName <> '' then PropColumnName := PropMap.ColumnName;
    end
    else
    begin
      for Attr in Prop.GetAttributes do
      begin
        if Attr is ColumnAttribute then
        begin
          PropColumnName := ColumnAttribute(Attr).Name;
          Break;
        end;
      end;
    end;

    if SameText(Prop.Name, PropName) or SameText(PropColumnName, PropName) then
    begin
      if (PropColumnName = Prop.Name) and (FNamingStrategy <> nil) then
        PropColumnName := FNamingStrategy.GetColumnName(Prop);

      ColumnName := PropColumnName;
      TargetPropType := Prop.PropertyType.Handle;
      
      // Check if it's a Timestamp-based soft delete
      if (PropMap <> nil) and PropMap.IsDeletedAt then
      begin
        if FIgnoreQueryFilters then Exit('');
        
        if FOnlyDeleted then
          Result := Format('%s IS NOT NULL', [FDialect.QuoteIdentifier(ColumnName)])
        else
          Result := Format('%s IS NULL', [FDialect.QuoteIdentifier(ColumnName)]);
        Exit;
      end;
      
      Break;
    end;
  end;

  if FIgnoreQueryFilters then Exit;

  if FOnlyDeleted then
  begin
     IsTargetBool := (TargetPropType <> nil) and
       ((TargetPropType = TypeInfo(Boolean)) or (SameText(string(TargetPropType.Name), 'Boolean')));

     if IsTargetBool then
     begin
       if VarIsType(DeletedVal, varBoolean) then
         BoolVal := DeletedVal
       else if VarIsNumeric(DeletedVal) then
         BoolVal := (Integer(DeletedVal) <> 0)
       else
         BoolVal := StrToBoolDef(VarToStr(DeletedVal), True);
       
       LiteralVal := FDialect.BooleanToSQL(BoolVal);
     end
     else if VarIsType(DeletedVal, varBoolean) then
     begin
        LiteralVal := FDialect.BooleanToSQL(DeletedVal);
     end
     else if VarIsNull(DeletedVal) then
     begin
        LiteralVal := 'NULL';
     end
     else
     begin
       LiteralVal := VarToStr(DeletedVal);
       if VarIsType(DeletedVal, varString) or VarIsType(DeletedVal, varUString) then
         LiteralVal := QuotedStr(LiteralVal);
     end;

     if LiteralVal = 'NULL' then
       Result := Format('%s IS NULL', [FDialect.QuoteIdentifier(ColumnName)])
     else
       Result := Format('%s = %s', [FDialect.QuoteIdentifier(ColumnName), LiteralVal]);
  end
  else
  begin
     IsTargetBool := (TargetPropType <> nil) and
       ((TargetPropType = TypeInfo(Boolean)) or (SameText(string(TargetPropType.Name), 'Boolean')));

     if IsTargetBool then
     begin
       if VarIsType(NotDeletedVal, varBoolean) then
         BoolVal := NotDeletedVal
       else if VarIsNumeric(NotDeletedVal) then
         BoolVal := (Integer(NotDeletedVal) <> 0)
       else
         BoolVal := StrToBoolDef(VarToStr(NotDeletedVal), False);
       
       LiteralVal := FDialect.BooleanToSQL(BoolVal);
     end
     else if VarIsType(NotDeletedVal, varBoolean) then
     begin
       LiteralVal := FDialect.BooleanToSQL(NotDeletedVal);
     end
     else if VarIsNull(NotDeletedVal) then
     begin
        LiteralVal := 'NULL';
     end
     else
     begin
       LiteralVal := VarToStr(NotDeletedVal);
       if VarIsType(NotDeletedVal, varString) or VarIsType(NotDeletedVal, varUString) then
         LiteralVal := QuotedStr(LiteralVal);
     end;
   
     if LiteralVal = 'NULL' then
        Result := Format('%s IS NULL', [FDialect.QuoteIdentifier(ColumnName)])
     else
        Result := Format('COALESCE(%s, %s) = %s',
          [FDialect.QuoteIdentifier(ColumnName), LiteralVal, LiteralVal]);
  end;
end;

function TSQLGenerator<T>.GetDiscriminatorValueSQL: string;
begin
  if (FMap <> nil) and (FMap.DiscriminatorValue <> Null) then
  begin
    if VarIsType(FMap.DiscriminatorValue, varString) or VarIsType(FMap.DiscriminatorValue, varUString) then
      Result := QuotedStr(VarToStr(FMap.DiscriminatorValue))
    else
      Result := VarToStr(FMap.DiscriminatorValue);
  end
  else
    Result := 'NULL';
end;

function TSQLGenerator<T>.GetDiscriminatorFilter: string;
begin
  Result := '';
  if (FMap <> nil) and (FMap.InheritanceStrategy = TInheritanceStrategy.TablePerHierarchy) and 
     (FMap.DiscriminatorColumn <> '') and (GetDiscriminatorValueSQL <> 'NULL') then
  begin
    Result := FDialect.QuoteIdentifier(FMap.DiscriminatorColumn) + ' = ' + GetDiscriminatorValueSQL;
    // Note: DiscriminatorColumn should be quoted if needed, but FMap usually has raw name. 
    // Ideally use FDialect.QuoteIdentifier(FMap.DiscriminatorColumn).
    // Let's fix that below.
  end;
end;

function TSQLGenerator<T>.IsHierarchyMember: Boolean;
begin
  Result := (FMap <> nil) and (FContext <> nil) and (FContext.ModelBuilder <> nil) and
    (FMap.InheritanceStrategy = TInheritanceStrategy.TablePerHierarchy) and
    (FMap.DiscriminatorColumn <> '');
end;

function TSQLGenerator<T>.IsRootMap(AMap: TEntityMap): Boolean;
begin
  Result := VarIsNull(AMap.DiscriminatorValue) or VarIsEmpty(AMap.DiscriminatorValue);
end;

// The topmost mapped class of the hierarchy, or nil when T is not in one.
function TSQLGenerator<T>.GetHierarchyRoot: TEntityMap;
var
  Cls: TClass;
  Info: PTypeInfo;
begin
  Result := nil;
  if not IsHierarchyMember then Exit;
  Result := FMap;
  if IsRootMap(FMap) then Exit;
  Cls := GetTypeData(FMap.EntityType)^.ClassType.ClassParent;
  while Cls <> nil do
  begin
    Info := Cls.ClassInfo;
    if (Info <> nil) and FContext.ModelBuilder.HasMap(Info) and
       (FContext.ModelBuilder.GetMap(Info).InheritanceStrategy =
        TInheritanceStrategy.TablePerHierarchy) then
      Result := FContext.ModelBuilder.GetMap(Info);
    Cls := Cls.ClassParent;
  end;
end;

function TSQLGenerator<T>.GetSubtypeMaps(ARoot: TEntityMap): TArray<TEntityMap>;
var
  Map: TEntityMap;
  RootClass, MapClass: TClass;
  List: IList<TEntityMap>;
begin
  List := TCollections.CreateList<TEntityMap>;
  RootClass := GetTypeData(ARoot.EntityType)^.ClassType;
  for Map in FContext.ModelBuilder.GetMaps do
  begin
    if Map = ARoot then Continue;
    if Map.InheritanceStrategy <> TInheritanceStrategy.TablePerHierarchy then Continue;
    MapClass := GetTypeData(Map.EntityType)^.ClassType;
    if MapClass.InheritsFrom(RootClass) then
      List.Add(Map);
  end;
  Result := List.ToArray;
end;

// For the root set: the discriminator and the columns of every subclass, so a
// query on the root can build the right subclass and fill its properties.
function TSQLGenerator<T>.GetHierarchyColumns: TArray<string>;
var
  List: IList<string>;
  Map: TEntityMap;
  Col: TDeclaredColumn;
begin
  SetLength(Result, 0);
  if (not IsHierarchyMember) or (not IsRootMap(FMap)) then Exit;
  List := TCollections.CreateList<string>;
  List.Add(FMap.DiscriminatorColumn);
  for Map in GetSubtypeMaps(FMap) do
    for Col in TSQLGeneratorHelper.GetDeclaredColumns(Map, FNamingStrategy) do
      if not List.Contains(Col.ColumnName) then
        List.Add(Col.ColumnName);
  Result := List.ToArray;
end;

class function TSQLGeneratorHelper.GetDeclaredColumns(AMap: TEntityMap;
  ANamingStrategy: INamingStrategy): TArray<TDeclaredColumn>;
var
  Typ: TRttiType;
  Prop: TRttiProperty;
  PropMap: TPropertyMap;
  Attr: TCustomAttribute;
  ColName: string;
  IsMapped: Boolean;
  LKind: TTypeKind;
  List: IList<TDeclaredColumn>;
  Item: TDeclaredColumn;
begin
  List := TCollections.CreateList<TDeclaredColumn>;
  Typ := TReflection.Context.GetType(AMap.EntityType);
  if Typ <> nil then
    for Prop in Typ.GetProperties do
    begin
      if Prop.Parent.Handle <> Typ.Handle then Continue;
      ColName := Prop.Name;
      IsMapped := True;
      PropMap := nil;
      AMap.Properties.TryGetValue(Prop.Name, PropMap);
      if PropMap <> nil then
      begin
        if PropMap.IsIgnored or PropMap.IsNavigation or PropMap.IsLazy then IsMapped := False;
        if PropMap.ColumnName <> '' then ColName := PropMap.ColumnName;
      end;
      for Attr in Prop.GetAttributes do
      begin
        if Attr is NotMappedAttribute then IsMapped := False;
        if ((PropMap = nil) or (PropMap.ColumnName = '')) and (Attr is ColumnAttribute) then
          ColName := ColumnAttribute(Attr).Name;
      end;
      LKind := Prop.PropertyType.TypeKind;
      if (LKind in [tkClass, tkInterface]) and ((PropMap = nil) or (not PropMap.IsJsonColumn)) then
        IsMapped := False;
      if (LKind = tkRecord) and Prop.PropertyType.Name.StartsWith('Lazy<') then
        IsMapped := False;
      if not IsMapped then Continue;
      if (ColName = Prop.Name) and (ANamingStrategy <> nil) then
        ColName := ANamingStrategy.GetColumnName(Prop);
      Item.Prop := Prop;
      Item.ColumnName := ColName;
      List.Add(Item);
    end;
  Result := List.ToArray;
end;

function TSQLGenerator<T>.GetDialectEnum: TDatabaseDialect;
begin
  if FDialect <> nil then
    Result := FDialect.GetDialect
  else
    Result := ddUnknown;
end;

function TSQLGenerator<T>.FilterNameIsIgnored(const AName: string): Boolean;
var
  N: string;
begin
  Result := False;
  if AName = '' then
    Exit;
  for N in FIgnoredFilterNames do
    if SameText(N, AName) then
      Exit(True);
end;

function TSQLGenerator<T>.GetQueryFiltersSQL: string;
var
  Filter: IExpression;
  WhereGen: TSQLWhereGenerator;
  SB: TStringBuilder;
  Pair: TPair<string, TValue>;
  Named: TPair<string, IExpression>;
  HasUnnamed, HasNamed: Boolean;
begin
  Result := '';
  if FIgnoreQueryFilters then Exit;
  if FMap = nil then Exit;
  HasUnnamed := FMap.QueryFilters.Count > 0;
  HasNamed := (FMap.NamedQueryFilters <> nil) and (FMap.NamedQueryFilters.Count > 0);
  if (not HasUnnamed) and (not HasNamed) then Exit;

  SB := TStringBuilder.Create;
  try
    WhereGen := TSQLWhereGenerator.Create(FDialect, TSQLColumnMapper<T>.Create(FNamingStrategy));
    try
      WhereGen.ParamCount := FParamCount;

      for Filter in FMap.QueryFilters do
      begin
        if Filter = nil then
          Continue;
        if SB.Length > 0 then
          SB.Append(' AND ');
        SB.Append(WhereGen.Generate(Filter));
        for Pair in WhereGen.Params do
          FParams.AddOrSetValue(Pair.Key, Pair.Value);
        FParamCount := WhereGen.ParamCount;
      end;

      if HasNamed then
        for Named in FMap.NamedQueryFilters do
          if (not FilterNameIsIgnored(Named.Key)) and (Named.Value <> nil) then
          begin
            if SB.Length > 0 then
              SB.Append(' AND ');
            SB.Append(WhereGen.Generate(Named.Value));
            for Pair in WhereGen.Params do
              FParams.AddOrSetValue(Pair.Key, Pair.Value);
            FParamCount := WhereGen.ParamCount;
          end;

      Result := SB.ToString;
    finally
      WhereGen.Free;
    end;
  finally
    SB.Free;
  end;

end;

function TSQLGenerator<T>.GenerateInsert(const AEntity: T): string;
var
  ColName, ParamName: string;
  SBCols, SBVals: TStringBuilder;
  IsAutoInc, IsMapped, First: Boolean;
  Val: TValue;
  Converter: ITypeConverter;
  PropMap: TPropertyMap;
  Meta: TTypeMetadata;
  Handler: IPropertyHandler;
begin
  FParams.Clear;
  FParamTypes.Clear;
  FParamCount := 0;
  SBCols := TStringBuilder.Create;
  SBVals := TStringBuilder.Create;
  try
    First := True;
    
    Meta := TReflection.GetMetadata(TypeInfo(T));
    for Handler in Meta.GetPropertyHandlers() do
    begin
      IsMapped := True;
      IsAutoInc := Handler.GetIsAutoInc();
      ColName := Handler.GetColumnName();
      
      PropMap := nil;
      if FMap <> nil then
        FMap.Properties.TryGetValue(Handler.GetName(), PropMap);
        
      if PropMap <> nil then
      begin
        if PropMap.IsIgnored then IsMapped := False;
        if PropMap.IsNavigation and not PropMap.IsJsonColumn then IsMapped := False;
        if PropMap.IsAutoInc then IsAutoInc := True;
        // A sequenced key takes its id from a generator, so the INSERT carries it
        if PropMap.IsSequenced then IsAutoInc := False;
        if PropMap.ColumnName <> '' then ColName := PropMap.ColumnName;
      end;

      if IsMapped and (PropMap = nil) and (Handler.GetMember() is TRttiProperty) and 
         (TRttiProperty(Handler.GetMember()).PropertyType.TypeKind in [tkClass, tkInterface]) then
        IsMapped := False;

      if IsMapped and Handler.GetMember().HasAttribute(NotMappedAttribute) then IsMapped := False;
      
      if IsMapped and ((Handler.GetMember().HasAttribute(HasManyAttribute)) or (Handler.GetMember().HasAttribute(BelongsToAttribute)) or 
         (Handler.GetMember().HasAttribute(HasOneAttribute)) or (Handler.GetMember().HasAttribute(ManyToManyAttribute))) then
        IsMapped := False;

      if Handler.GetMember().HasAttribute(JsonColumnAttribute) then IsMapped := True;
      
      if (ColName = Handler.GetName()) and (FNamingStrategy <> nil) and (Handler.GetMember() is TRttiProperty) then
         ColName := FNamingStrategy.GetColumnName(TRttiProperty(Handler.GetMember()));
      
      if not IsMapped or IsAutoInc then Continue;
      
      if not First then
      begin
        SBCols.Append(', ');
        SBVals.Append(', ');
      end;
      First := False;
      
      SBCols.Append(FDialect.QuoteIdentifier(ColName));
      
      Val := Handler.GetValue(Pointer(AEntity));

      // Unwrap Nullable<T> and Prop<T> (Smart Type)
      TryUnwrapSmartValue(Val);



      // DateTime Range Guard: out-of-range (< 1900-01-01) -> NULL
      if (Val.Kind = tkFloat) and (Val.AsExtended < 2.0) and
         (((PropMap <> nil) and
           (PropMap.DataType in [ftDateTime, ftDate, ftTime])) or
          (Val.TypeInfo = TypeInfo(TDateTime)) or
          (Val.TypeInfo = TypeInfo(TDate)) or
          (Val.TypeInfo = TypeInfo(TTime))) then
      begin
        SBVals.Append('NULL');
        Continue;
      end;

      // After unwrapping, check if the value is Null or Empty
      if Val.IsEmpty then
      begin
        SBVals.Append('NULL');
        Continue; 
      end;

      ParamName := GetNextParamName;
      
      // Look up converter: PropMap -> Registry -> [JsonColumn] auto-detect
      Converter := nil;
      if PropMap <> nil then
        Converter := PropMap.Converter;
        
      if Converter = nil then
        Converter := TTypeConverterRegistry.Instance.GetConverter(Val.TypeInfo);
      
      if (Converter = nil) and (PropMap <> nil) and PropMap.IsJsonColumn then
        Converter := TJsonConverter.Create(PropMap.UseJsonB);
        
      if (GetDialectEnum <> ddSQLite) and (Converter <> nil) then
        SBVals.Append(Converter.GetSQLCast(':' + ParamName, GetDialectEnum))
      else
        SBVals.Append(':').Append(ParamName);
        
      if Converter <> nil then
        Val := Converter.ToDatabase(Val, GetDialectEnum);
        
      FParams.Add(ParamName, Val);
      
      // Store explicit type if defined via [DbType] attribute
      if (PropMap <> nil) and (PropMap.DataType <> ftUnknown) then
        FParamTypes.Add(ParamName, PropMap.DataType);
    end;
    
    // Add SHADOW PROPERTIES
    if (FMap <> nil) and (FContext <> nil) then
    begin
      for PropMap in FMap.Properties.Values do
      begin
        if PropMap.IsShadow and not PropMap.IsIgnored then
        begin
          ColName := PropMap.ColumnName;
          if ColName = '' then ColName := PropMap.PropertyName;
          
          if not First then
          begin
            SBCols.Append(', ');
            SBVals.Append(', ');
          end;
          First := False;
          
          SBCols.Append(FDialect.QuoteIdentifier(ColName));
          
          Val := FContext.Entry(AEntity).Member(PropMap.PropertyName).CurrentValue;
          TryUnwrapSmartValue(Val);
          
          if Val.IsEmpty then
          begin
            SBVals.Append('NULL');
            Continue;
          end;
          
          ParamName := GetNextParamName;
          
          Converter := PropMap.Converter;
          if (Converter = nil) and PropMap.IsJsonColumn then
            Converter := TJsonConverter.Create(PropMap.UseJsonB);

          if (Converter = nil) then
             Converter := TTypeConverterRegistry.Instance.GetConverter(Val.TypeInfo);
            
          if (GetDialectEnum <> ddSQLite) and (Converter <> nil) then
            SBVals.Append(Converter.GetSQLCast(':' + ParamName, GetDialectEnum))
          else
            SBVals.Append(':').Append(ParamName);
            
          if Converter <> nil then
            Val := Converter.ToDatabase(Val, GetDialectEnum);
            
          FParams.Add(ParamName, Val);
          if PropMap.DataType <> ftUnknown then
            FParamTypes.Add(ParamName, PropMap.DataType);
        end;
      end;
    end;

    // Add Discriminator
    if (FMap <> nil) and (FMap.InheritanceStrategy = TInheritanceStrategy.TablePerHierarchy) and 
       (FMap.DiscriminatorColumn <> '') then
    begin
       // Check if already added? (Optimization: explicit loop check or just trust map setup usually implies shadow)
       // For now, simpler: assume shadow property if configured via HasDiscriminator
       // If a property maps to it, IsMapped would be true.
       // We can check if SBCols contains the column name... but string search is flaky.
       // Let's rely on standard practice: If users map it properly, they shouldn't use HasDiscriminator with const value?
       // Actually HasDiscriminator SETS the value.
       
       // Safe Add:
       if not SBCols.ToString.Contains(FDialect.QuoteIdentifier(FMap.DiscriminatorColumn)) then
       begin
         if SBCols.Length > 0 then
         begin
           SBCols.Append(', ');
           SBVals.Append(', ');
         end;
         SBCols.Append(FDialect.QuoteIdentifier(FMap.DiscriminatorColumn));
         SBVals.Append(GetDiscriminatorValueSQL);
       end;
    end;

    if SBCols.Length = 0 then
      // Nothing to write (only the auto-increment key is mapped).
      Result := FDialect.GetInsertDefaultValuesSQL(GetTableName)
    else
      Result := Format('INSERT INTO %s (%s) VALUES (%s)', 
        [GetTableName, SBCols.ToString, SBVals.ToString]);
      
  finally
    SBCols.Free;
    SBVals.Free;
  end;
end;

function TSQLGenerator<T>.GenerateInsertTemplate(out AProps: IList<TPair<TRttiProperty, string>>): string;
var
  ColName: string;
  SBCols, SBVals: TStringBuilder;
  IsAutoInc, IsMapped, First: Boolean;
  PropMap: TPropertyMap;
  Meta: TTypeMetadata;
  Handler: IPropertyHandler;
  Converter: ITypeConverter;
  ValueSQL: string;
begin
  SBCols := TStringBuilder.Create;
  SBVals := TStringBuilder.Create;
  AProps := TCollections.CreateList<TPair<TRttiProperty, string>>;
  First := True;
  
  try
    Meta := TReflection.GetMetadata(TypeInfo(T));
    for Handler in Meta.GetPropertyHandlers() do
    begin
      IsMapped := True;
      IsAutoInc := Handler.GetIsAutoInc();
      ColName := Handler.GetColumnName();
      
      PropMap := nil;
      if FMap <> nil then
        FMap.Properties.TryGetValue(Handler.GetName(), PropMap);
        
      if PropMap <> nil then
      begin
        if PropMap.IsIgnored then IsMapped := False;
        if PropMap.IsNavigation then IsMapped := False;
        if PropMap.IsAutoInc then IsAutoInc := True;
        if PropMap.IsSequenced then IsAutoInc := False;
        if PropMap.ColumnName <> '' then ColName := PropMap.ColumnName;
      end;

      if IsMapped and Handler.GetMember().HasAttribute(NotMappedAttribute) then IsMapped := False;
      
      if (ColName = Handler.GetName()) and (FNamingStrategy <> nil) and (Handler.GetMember() is TRttiProperty) then
         ColName := FNamingStrategy.GetColumnName(TRttiProperty(Handler.GetMember()));
      
      if not IsMapped or IsAutoInc then Continue;
      
      // The bind name is the column name with a prefix: a column called Number,
      // Date or Level is a reserved word on Oracle and cannot be a bind name
      // (ORA-01745). The pair holds the bind name, which the array uses.
      AProps.Add(TPair<TRttiProperty, string>.Create(TRttiProperty(Handler.GetMember()), 'p_' + ColName));
      
      if not First then
      begin
        SBCols.Append(', ');
        SBVals.Append(', ');
      end;
      First := False;
      
      SBCols.Append(FDialect.QuoteIdentifier(ColName));
      // Use the prefixed column name as Parameter Name for Array DML. A column whose converter
      // needs a cast (jsonb, uuid on PostgreSQL) gets it, as in the single-row INSERT.
      ValueSQL := ':p_' + ColName;
      Converter := nil;
      if PropMap <> nil then Converter := PropMap.Converter;
      if (Converter = nil) and (Handler.GetMember() is TRttiProperty) then
        Converter := TTypeConverterRegistry.Instance.GetConverter(
          TRttiProperty(Handler.GetMember()).PropertyType.Handle);
      if (Converter = nil) and (PropMap <> nil) and PropMap.IsJsonColumn then
        Converter := TJsonConverter.Create(PropMap.UseJsonB);
      if Converter <> nil then
        ValueSQL := Converter.GetSQLCast(ValueSQL, GetDialectEnum);
      SBVals.Append(ValueSQL);
    end;
    
    if SBCols.Length = 0 then
      // Nothing to write (only the auto-increment key is mapped).
      Result := FDialect.GetInsertDefaultValuesSQL(GetTableName)
    else
      Result := Format('INSERT INTO %s (%s) VALUES (%s)', 
        [GetTableName, SBCols.ToString, SBVals.ToString]);
      
  finally
    SBCols.Free;
    SBVals.Free;
    // AProps is returned, caller must free
  end;
end;

function TSQLGenerator<T>.GenerateUpdateTemplate(out ASetProps, AWhereProps: IList<TPair<TRttiProperty, string>>): string;
var
  ColName: string;
  SBSet, SBWhere: TStringBuilder;
  IsPK, IsMapped, FirstSet, FirstWhere: Boolean;
  PropMap: TPropertyMap;
  Meta: TTypeMetadata;
  Handler: IPropertyHandler;
begin
  SBSet := TStringBuilder.Create;
  SBWhere := TStringBuilder.Create;
  ASetProps := TCollections.CreateList<TPair<TRttiProperty, string>>;
  AWhereProps := TCollections.CreateList<TPair<TRttiProperty, string>>;
  
  try
    FirstSet := True;
    FirstWhere := True;
    
    Meta := TReflection.GetMetadata(TypeInfo(T));
    for Handler in Meta.GetPropertyHandlers() do
    begin
      IsMapped := True;
      IsPK := Handler.GetIsPK();
      ColName := Handler.GetColumnName();
      
      PropMap := nil;
      if FMap <> nil then
        FMap.Properties.TryGetValue(Handler.GetName(), PropMap);
        
      if PropMap <> nil then
      begin
        if PropMap.IsIgnored then IsMapped := False;
        if PropMap.IsNavigation and not PropMap.IsJsonColumn then IsMapped := False;
        if PropMap.IsPK then IsPK := True;
        if PropMap.ColumnName <> '' then ColName := PropMap.ColumnName;
      end;

      if IsMapped and (PropMap = nil) and (Handler.GetMember() is TRttiProperty) and 
         (TRttiProperty(Handler.GetMember()).PropertyType.TypeKind in [tkClass, tkInterface]) then
        IsMapped := False;

      if IsMapped and Handler.GetMember().HasAttribute(NotMappedAttribute) then IsMapped := False;

      if IsMapped and ((Handler.GetMember().HasAttribute(HasManyAttribute)) or (Handler.GetMember().HasAttribute(BelongsToAttribute)) or 
         (Handler.GetMember().HasAttribute(HasOneAttribute)) or (Handler.GetMember().HasAttribute(ManyToManyAttribute))) then
        IsMapped := False;

      if Handler.GetMember().HasAttribute(JsonColumnAttribute) then IsMapped := True;
      
      if (ColName = Handler.GetName()) and (FNamingStrategy <> nil) and (Handler.GetMember() is TRttiProperty) then
         ColName := FNamingStrategy.GetColumnName(TRttiProperty(Handler.GetMember()));
      
      if not IsMapped then Continue;
      
      if IsPK then
      begin
        AWhereProps.Add(TPair<TRttiProperty, string>.Create(TRttiProperty(Handler.GetMember()), ColName));
        if not FirstWhere then SBWhere.Append(' AND ');
        FirstWhere := False;
        SBWhere.Append(FDialect.QuoteIdentifier(ColName)).Append(' = :').Append(ColName);
      end
      else
      begin
        ASetProps.Add(TPair<TRttiProperty, string>.Create(TRttiProperty(Handler.GetMember()), ColName));
        if not FirstSet then SBSet.Append(', ');
        FirstSet := False;
        SBSet.Append(FDialect.QuoteIdentifier(ColName)).Append(' = :').Append(ColName);
      end;
    end;
    
    if SBWhere.Length = 0 then
      raise Exception.Create('Cannot generate UPDATE template: No Primary Key defined.');

    AppendTenantWhereTemplate(SBWhere, FirstWhere, AWhereProps);
      
    Result := Format('UPDATE %s SET %s WHERE %s', 
      [GetTableName, SBSet.ToString, SBWhere.ToString]);
  finally
    SBSet.Free;
    SBWhere.Free;
  end;
end;

function TSQLGenerator<T>.GenerateDeleteTemplate(out AWhereProps: IList<TPair<TRttiProperty, string>>): string;
var
  ColName: string;
  SBWhere: TStringBuilder;
  IsPK, FirstWhere: Boolean;
  PropMap: TPropertyMap;
  Meta: TTypeMetadata;
  Handler: IPropertyHandler;
begin
  SBWhere := TStringBuilder.Create;
  AWhereProps := TCollections.CreateList<TPair<TRttiProperty, string>>;
  
  try
    FirstWhere := True;
    
    Meta := TReflection.GetMetadata(TypeInfo(T));
    for Handler in Meta.GetPropertyHandlers() do
    begin
      IsPK := Handler.GetIsPK();
      ColName := Handler.GetColumnName();
      
      PropMap := nil;
      if FMap <> nil then
        FMap.Properties.TryGetValue(Handler.GetName(), PropMap);
        
      if PropMap <> nil then
      begin
        if PropMap.IsPK then IsPK := True;
        if PropMap.ColumnName <> '' then ColName := PropMap.ColumnName;
      end;

      if (ColName = Handler.GetName()) and (FNamingStrategy <> nil) and (Handler.GetMember() is TRttiProperty) then
         ColName := FNamingStrategy.GetColumnName(TRttiProperty(Handler.GetMember()));
      
      if not IsPK then Continue;
      
      AWhereProps.Add(TPair<TRttiProperty, string>.Create(TRttiProperty(Handler.GetMember()), ColName));
      if not FirstWhere then SBWhere.Append(' AND ');
      FirstWhere := False;
      SBWhere.Append(FDialect.QuoteIdentifier(ColName)).Append(' = :').Append(ColName);
    end;
    
    if SBWhere.Length = 0 then
      raise Exception.Create('Cannot generate DELETE template: No Primary Key defined.');

    AppendTenantWhereTemplate(SBWhere, FirstWhere, AWhereProps);
      
    Result := Format('DELETE FROM %s WHERE %s', 
      [GetTableName, SBWhere.ToString]);
  finally
    SBWhere.Free;
  end;
end;

function TSQLGenerator<T>.GenerateUpdate(const AEntity: T): string;
var
  ColName, ParamName, ParamNameNew: string;
  SBSet, SBWhere: TStringBuilder;
  IsPK, IsMapped, IsVersion: Boolean;
  Val: TValue;
  NewVersionVal: Integer;
  FirstSet, FirstWhere: Boolean;
  PropMap: TPropertyMap;
  SQLCastStr: string;
  Converter: ITypeConverter;
  NullableHelper: TNullableHelper;
  Meta: TTypeMetadata;
  Handler: IPropertyHandler;
  Shadow: TEntityShadowState;
  HasModifiedFilter: Boolean;
  VersionMap: TPropertyMap;
begin
  FParams.Clear;
  FParamTypes.Clear;
  FParamCount := 0;
  
  SBSet := TStringBuilder.Create;
  SBWhere := TStringBuilder.Create;
  try
    FirstSet := True;
    FirstWhere := True;
    
    Shadow := nil;
    HasModifiedFilter := False;
    if (FContext <> nil) and (FContext.ChangeTracker <> nil) then
    begin
      if TObject(FContext.ChangeTracker) is TChangeTracker then
      begin
        Shadow := TChangeTracker(FContext.ChangeTracker)
          .GetShadowState(Pointer(AEntity));
        if (Shadow <> nil) and
           (Shadow.ModifiedProperties.Count > 0) then
          HasModifiedFilter := True;
      end;
    end;
    
    Meta := TReflection.GetMetadata(TypeInfo(T));
    for Handler in Meta.GetPropertyHandlers() do
    begin
      IsMapped := True;
      IsPK := Handler.GetIsPK();
      // The version column comes from [Version] or from the fluent IsVersion
      IsVersion := Handler.GetMember().HasAttribute(VersionAttribute) or
        ((FMap <> nil) and
         FMap.Properties.TryGetValue(Handler.GetName(), VersionMap) and
         VersionMap.IsVersion);
      ColName := Handler.GetColumnName();
      
      PropMap := nil;
      if FMap <> nil then
        FMap.Properties.TryGetValue(Handler.GetName(), PropMap);
        
      if PropMap <> nil then
      begin
        if PropMap.IsIgnored then IsMapped := False;
        if PropMap.IsNavigation and not PropMap.IsJsonColumn then IsMapped := False;
        if PropMap.IsPK then IsPK := True;
        if PropMap.ColumnName <> '' then ColName := PropMap.ColumnName;
      end;

      if IsMapped and (PropMap = nil) and (Handler.GetMember() is TRttiProperty) and 
         (TRttiProperty(Handler.GetMember()).PropertyType.TypeKind in [tkClass, tkInterface]) then
        IsMapped := False;

      if IsMapped and Handler.GetMember().HasAttribute(NotMappedAttribute) then IsMapped := False;

      if IsMapped and ((Handler.GetMember().HasAttribute(HasManyAttribute)) or (Handler.GetMember().HasAttribute(BelongsToAttribute)) or 
         (Handler.GetMember().HasAttribute(HasOneAttribute)) or (Handler.GetMember().HasAttribute(ManyToManyAttribute))) then
        IsMapped := False;

      if Handler.GetMember().HasAttribute(JsonColumnAttribute) then IsMapped := True;
      
      if (ColName = Handler.GetName()) and (FNamingStrategy <> nil) and (Handler.GetMember() is TRttiProperty) then
         ColName := FNamingStrategy.GetColumnName(TRttiProperty(Handler.GetMember()));
      
      if not IsMapped then Continue;

      if HasModifiedFilter and not IsPK and not IsVersion then
      begin
        if not Shadow.ModifiedProperties.ContainsKey(Handler.GetName()) then
          Continue;
      end;
      
      Val := Handler.GetValue(Pointer(AEntity));
      
      if IsVersion then
      begin
        // Optimistic Concurrency Logic
        if IsNullable(Val.TypeInfo) then
        begin
          NullableHelper := TNullableHelper.Create(Val.TypeInfo);
          if NullableHelper.HasValue(Val.GetReferenceToRawData) then
            Val := NullableHelper.GetValue(Val.GetReferenceToRawData);
        end;
        TryUnwrapSmartValue(Val);

        // 1. Add to WHERE clause: Version = :OldVersion
        ParamName := GetNextParamName;
        FParams.Add(ParamName, Val);
        
        if not FirstWhere then SBWhere.Append(' AND ');
        FirstWhere := False;
        SBWhere.Append(FDialect.QuoteIdentifier(ColName)).Append(' = :').Append(ParamName);
        
        // 2. Add to SET clause: Version = :NewVersion (OldVersion + 1)
        ParamNameNew := GetNextParamName;
        if Val.IsEmpty then NewVersionVal := 1 else NewVersionVal := Val.AsInteger + 1;
        FParams.Add(ParamNameNew, NewVersionVal);
        
        if not FirstSet then SBSet.Append(', ');
        FirstSet := False;
        
        if (GetDialectEnum <> ddSQLite) and (Converter <> nil) then
           SQLCastStr := Converter.GetSQLCast(':' + ParamNameNew, GetDialectEnum)
        else
           SQLCastStr := ':' + ParamNameNew;

        SBSet.Append(FDialect.QuoteIdentifier(ColName)).Append(' = ').Append(SQLCastStr);
      end
      else if IsPK then
      begin
        // Primary Key -> WHERE clause (unwrap Nullable<T> and Prop<T> before binding)
        if IsNullable(Val.TypeInfo) then
        begin
          NullableHelper := TNullableHelper.Create(Val.TypeInfo);
          if NullableHelper.HasValue(Val.GetReferenceToRawData) then
            Val := NullableHelper.GetValue(Val.GetReferenceToRawData);
        end;
        TryUnwrapSmartValue(Val);

        ParamName := GetNextParamName;
        FParams.Add(ParamName, Val);
        
        if not FirstWhere then SBWhere.Append(' AND ');
        FirstWhere := False;
        
        // Apply ::uuid cast for PostgreSQL if value is GUID/UUID or GUID-like string
        SQLCastStr := ':' + ParamName;
        if (GetDialectEnum = ddPostgreSQL) and
           ((Val.TypeInfo = TypeInfo(TGUID)) or 
            (Val.TypeInfo = TypeInfo(TUUID)) or
            ((Val.Kind in [tkString, tkUString, tkWString]) and
             ((Length(Val.AsString) = 36) or (Length(Val.AsString) = 38)) and
             (Val.AsString.IndexOf('-') > 0))) then
          SQLCastStr := ':' + ParamName + '::uuid';
        
        SBWhere.Append(FDialect.QuoteIdentifier(ColName)).Append(' = ').Append(SQLCastStr);
        
        if (PropMap <> nil) and (PropMap.DataType <> ftUnknown) then
          FParamTypes.Add(ParamName, PropMap.DataType);
      end
      else
      begin
        // Standard Column -> SET clause
        
        // Check for Nullable<T>
        if IsNullable(Val.TypeInfo) then
        begin
          NullableHelper := TNullableHelper.Create(Val.TypeInfo);
          if not NullableHelper.HasValue(Val.GetReferenceToRawData) then
          begin
            if not FirstSet then SBSet.Append(', ');
            FirstSet := False;
            SBSet.Append(FDialect.QuoteIdentifier(ColName)).Append(' = NULL');
            Continue;
          end
          else
            Val := NullableHelper.GetValue(Val.GetReferenceToRawData);
        end;

        TryUnwrapSmartValue(Val);
        // DateTime Range Guard: out-of-range (< 1900-01-01) -> NULL
        if (Val.Kind = tkFloat) and (Val.AsExtended < 2.0) and
           (((PropMap <> nil) and
             (PropMap.DataType in [ftDateTime, ftDate, ftTime])) or
            (Val.TypeInfo = TypeInfo(TDateTime)) or
            (Val.TypeInfo = TypeInfo(TDate)) or
            (Val.TypeInfo = TypeInfo(TTime))) then
        begin
          if not FirstSet then SBSet.Append(', ');
          FirstSet := False;
          SBSet.Append(FDialect.QuoteIdentifier(ColName)).Append(' = NULL');
          Continue;
        end;

        ParamName := GetNextParamName;
        
        // Look up converter: PropMap -> Registry -> [JsonColumn] auto-detect
        Converter := nil;
        if PropMap <> nil then
          Converter := PropMap.Converter;
          
        if Converter = nil then
          Converter := TTypeConverterRegistry.Instance.GetConverter(Val.TypeInfo);

        if (Converter = nil) and (PropMap <> nil) and PropMap.IsJsonColumn then
          Converter := TJsonConverter.Create(PropMap.UseJsonB);

        if (GetDialectEnum <> ddSQLite) and (Converter <> nil) then
           SQLCastStr := Converter.GetSQLCast(':' + ParamName, GetDialectEnum)
        else
           SQLCastStr := ':' + ParamName;

        if Converter <> nil then
          Val := Converter.ToDatabase(Val, GetDialectEnum);

        FParams.Add(ParamName, Val);
        
        // Store explicit type if defined via [DbType] attribute
        if (PropMap <> nil) and (PropMap.DataType <> ftUnknown) then
          FParamTypes.Add(ParamName, PropMap.DataType);
        
        if not FirstSet then SBSet.Append(', ');
        FirstSet := False;

        SBSet.Append(FDialect.QuoteIdentifier(ColName)).Append(' = ').Append(SQLCastStr);
      end;
    end; // End of property loop
    
    if SBWhere.Length = 0 then
      raise Exception.Create('Cannot generate UPDATE: No Primary Key defined.');
      
    // ADD SHADOW PROPERTIES TO UPDATE
    if (FMap <> nil) and (FContext <> nil) then
    begin
      for PropMap in FMap.Properties.Values do
      begin
        if PropMap.IsShadow and not PropMap.IsIgnored and not PropMap.IsPK then
        begin
          if HasModifiedFilter and
             not Shadow.ModifiedProperties.ContainsKey(
               PropMap.PropertyName) then
            Continue;

          ColName := PropMap.ColumnName;
          if ColName = '' then ColName := PropMap.PropertyName;
          
          if SBSet.Length > 0 then SBSet.Append(', ');
          
          Val := FContext.Entry(AEntity).Member(PropMap.PropertyName).CurrentValue;
          TryUnwrapSmartValue(Val);

          // DateTime Range Guard: out-of-range (< 1900-01-01) -> NULL
          if (Val.Kind = tkFloat) and (Val.AsExtended < 2.0) and
             (((PropMap <> nil) and
               (PropMap.DataType in [ftDateTime, ftDate, ftTime])) or
              (Val.TypeInfo = TypeInfo(TDateTime)) or
              (Val.TypeInfo = TypeInfo(TDate)) or
              (Val.TypeInfo = TypeInfo(TTime))) then
          begin
             SBSet.Append(Format('%s = NULL', [FDialect.QuoteIdentifier(ColName)]));
             Continue;
          end;
          
          if Val.IsEmpty then
          begin
             SBSet.Append(Format('%s = NULL', [FDialect.QuoteIdentifier(ColName)]));
             Continue;
          end;
          
          ParamNameNew := GetNextParamName;
          
          Converter := PropMap.Converter;
          if (Converter = nil) and PropMap.IsJsonColumn then
            Converter := TJsonConverter.Create(PropMap.UseJsonB);
            
          if Converter = nil then
            Converter := TTypeConverterRegistry.Instance.GetConverter(Val.TypeInfo);

          if (GetDialectEnum <> ddSQLite) and (Converter <> nil) then
            SBSet.Append(FDialect.QuoteIdentifier(ColName)).Append(' = ').Append(Converter.GetSQLCast(':' + ParamNameNew, GetDialectEnum))
          else
            SBSet.Append(FDialect.QuoteIdentifier(ColName)).Append(' = :').Append(ParamNameNew);
            
          if Converter <> nil then
            Val := Converter.ToDatabase(Val, GetDialectEnum);
            
          FParams.Add(ParamNameNew, Val);
          if PropMap.DataType <> ftUnknown then
            FParamTypes.Add(ParamNameNew, PropMap.DataType);
        end;
      end;
    end;

    AppendTenantWhereParams(SBWhere, FirstWhere);

    Result := Format('UPDATE %s SET %s WHERE %s', 
      [GetTableName, SBSet.ToString, SBWhere.ToString]);
      
  finally
    SBSet.Free;
    SBWhere.Free;
  end;
end;

function TSQLGenerator<T>.GenerateDelete(const AEntity: T): string;
var
  IsVer, HasVer: Boolean;
  VerCol: string;
  VerVal: TValue;
  Typ: TRttiType;
  Prop: TRttiProperty;
  Attr: TCustomAttribute;
  ColName, ParamName: string;
  SBWhere: TStringBuilder;
  IsPK, FirstWhere: Boolean;
  Val: TValue;
  PropMap: TPropertyMap;
  NullableHlp: TNullableHelper;
  SQLCastStr: string;
begin
  FParams.Clear;
  FParamCount := 0;

  Typ := TReflection.Context.GetType(T);
  
  SBWhere := TStringBuilder.Create;
  try
    FirstWhere := True;
    HasVer := False;
    
    for Prop in Typ.GetProperties do
    begin
      IsPK := False;
      ColName := Prop.Name;
      
      PropMap := nil;
      if FMap <> nil then
        FMap.Properties.TryGetValue(Prop.Name, PropMap);
        
      if PropMap <> nil then
      begin
        if PropMap.IsPK then IsPK := True;
        if PropMap.ColumnName <> '' then ColName := PropMap.ColumnName;
      end;

      for Attr in Prop.GetAttributes do
      begin
        if (PropMap = nil) or not PropMap.IsPK then
          if Attr is PrimaryKeyAttribute then IsPK := True;
          
        if (PropMap = nil) or (PropMap.ColumnName = '') then
          if Attr is ColumnAttribute then ColName := ColumnAttribute(Attr).Name;
      end;
      
      if (ColName = Prop.Name) and (FNamingStrategy <> nil) then
         ColName := FNamingStrategy.GetColumnName(Prop);
      
      // The version column joins the WHERE: a stale row is not deleted
      IsVer := Prop.HasAttribute<VersionAttribute> or
        ((PropMap <> nil) and PropMap.IsVersion);
      if IsVer and (not IsPK) then
      begin
        VerVal := Prop.GetValue(Pointer(AEntity));
        if IsNullable(VerVal.TypeInfo) then
        begin
          NullableHlp := TNullableHelper.Create(VerVal.TypeInfo);
          if NullableHlp.HasValue(VerVal.GetReferenceToRawData) then
            VerVal := NullableHlp.GetValue(VerVal.GetReferenceToRawData);
        end;
        TryUnwrapSmartValue(VerVal);
        VerCol := ColName;
        HasVer := True;
        Continue;
      end;

      if not IsPK then Continue;
      
      Val := Prop.GetValue(Pointer(AEntity));

      // Check for Nullable<PK>? (Unlikely but for consistency)
      if IsNullable(Val.TypeInfo) then
      begin
         NullableHlp := TNullableHelper.Create(Val.TypeInfo);
         if NullableHlp.HasValue(Val.GetReferenceToRawData) then
           Val := NullableHlp.GetValue(Val.GetReferenceToRawData);
      end;
      
      // Check for Smart Type
      TryUnwrapSmartValue(Val);

      ParamName := GetNextParamName;
      FParams.Add(ParamName, Val);
      
      if not FirstWhere then SBWhere.Append(' AND ');
      FirstWhere := False;
      
      // Apply ::uuid cast for PostgreSQL if value is GUID/UUID or GUID-like string
      SQLCastStr := ':' + ParamName;
      if (GetDialectEnum = ddPostgreSQL) and
         ((Val.TypeInfo = TypeInfo(TGUID)) or 
          (Val.TypeInfo = TypeInfo(TUUID)) or
          ((Val.Kind in [tkString, tkUString, tkWString]) and
           ((Length(Val.AsString) = 36) or (Length(Val.AsString) = 38)) and
           (Val.AsString.IndexOf('-') > 0))) then
        SQLCastStr := ':' + ParamName + '::uuid';
      
      SBWhere.Append(FDialect.QuoteIdentifier(ColName)).Append(' = ').Append(SQLCastStr);
    end;
    
    if SBWhere.Length = 0 then
      raise Exception.Create('Cannot generate DELETE: No Primary Key defined.');

    if HasVer then
    begin
      ParamName := GetNextParamName;
      FParams.Add(ParamName, VerVal);
      SBWhere.Append(' AND ').Append(FDialect.QuoteIdentifier(VerCol))
        .Append(' = :').Append(ParamName);
    end;

    AppendTenantWhereParams(SBWhere, FirstWhere);
      
    Result := Format('DELETE FROM %s WHERE %s', 
      [GetTableName, SBWhere.ToString]);
      
  finally
    SBWhere.Free;
  end;
end;

function TSQLGenerator<T>.GenerateSelect(const ASpec: ISpecification<T>): string;
var
  WhereGen: TSQLWhereGenerator;
  WhereSQL: string;
  SB: TStringBuilder;
  Prop: TRttiProperty;
  ColName: string;
  Attr: TCustomAttribute;
  Typ: TRttiType;
  First: Boolean;
  SelectedCols: TArray<string>;
  OrderBy: TArray<IOrderBy>;
  Skip, Take, i: Integer;
  Pair: TPair<string, TValue>;
  IsMapped: Boolean;
  PropMap: TPropertyMap;
  SoftDeleteFilter, DiscriminatorFilter: string;
  OwnerQualifier: string;
  OwnerIsBase: Boolean;
  SortCol: string;
  P: TRttiProperty;
  Sig: string;
  CachedSQL: string;
  Collector: TSQLParamCollector;
  TenantId: string;
  LKind: TTypeKind;
  HasJoins: Boolean;
  BaseTableName: string;
  HavingGen: TSQLWhereGenerator;
  HavingSQL: string;
  SelectItems: TArray<TSelectItem>;
  ItemGen: TSQLWhereGenerator;
begin
  FParams.Clear;
  FParamCount := 0;
  HasJoins := (Length(ASpec.GetJoins) > 0) or FCorrelated;
  BaseTableName := GetTableName;
  
  // 1. Check Cache
  if TSQLCache.Instance.Enabled then
  begin
    TenantId := '';
    if Assigned(FTenantProvider) and Assigned(FTenantProvider.Tenant) then
      TenantId := FTenantProvider.Tenant.Id;

    Sig := Format('%s:%s:%s:Ign:%d:Del:%d:Ten:%s:Cor:%d', 
      [(FDialect as TObject).ClassName, GetTableName, ASpec.GetSignature, 
       Ord(FIgnoreQueryFilters), Ord(FOnlyDeleted), TenantId, Ord(FCorrelated)]);
    // Types of one hierarchy share the table: the SQL differs by type
    if FMap <> nil then
      Sig := Sig + ':Type:' + string(FMap.EntityType.Name) + ':Disc:' +
        VarToStr(FMap.DiscriminatorValue);
    if TSQLCache.Instance.TryGetSQL(Sig, CachedSQL) then
    begin
      // Re-hydrate parameters using Collector (fast traversal)
      Collector := TSQLParamCollector.Create(FParams, TSQLGeneratorHelper.ResolveDialect(FDialect));
      try
        Collector.Collect(ASpec.GetExpression);
        // Same order as the generation below: WHERE, then HAVING
        Collector.Collect(ASpec.GetHaving);
      finally
        Collector.Free;
      end;
      Result := CachedSQL;
      Exit;
  end;
  end;
  
  WhereGen := TSQLWhereGenerator.Create(
    FDialect,
    TSQLColumnMapper<T>.Create(FNamingStrategy),
    HasJoins,
    BaseTableName
  );
  try
    WhereGen.Joins := ASpec.GetJoins;
    if FMap <> nil then
      WhereGen.BaseOwner := FMap.TableName;
    WhereGen.Correlated := FCorrelated;
    WhereSQL := WhereGen.Generate(ASpec.GetExpression);
    FParamCount := WhereGen.ParamCount;
    
    // Copy params
    for Pair in WhereGen.Params do
    begin
      FParams.AddOrSetValue(Pair.Key, Pair.Value);
    end;
  finally
    WhereGen.Free;
  end;

  // HAVING: its parameters continue the numbering of the WHERE
  HavingSQL := '';
  if ASpec.GetHaving <> nil then
  begin
    HavingGen := TSQLWhereGenerator.Create(
      FDialect,
      TSQLColumnMapper<T>.Create(FNamingStrategy),
      HasJoins,
      BaseTableName
    );
    try
      HavingGen.Joins := ASpec.GetJoins;
      if FMap <> nil then
        HavingGen.BaseOwner := FMap.TableName;
      HavingGen.Correlated := FCorrelated;
      HavingGen.ParamCount := FParamCount;
      HavingSQL := HavingGen.Generate(ASpec.GetHaving);
      FParamCount := HavingGen.ParamCount;
      for Pair in HavingGen.Params do
        FParams.AddOrSetValue(Pair.Key, Pair.Value);
    finally
      HavingGen.Free;
    end;
  end;

  SB := TStringBuilder.Create;
  try
    SB.Append('SELECT ');
    
    SelectedCols := ASpec.GetSelectedColumns;
    SelectItems := ASpec.GetSelectItems;
    if Length(SelectItems) > 0 then
    begin
      // Projection with expressions: columns and aggregates, each one named
      ItemGen := TSQLWhereGenerator.Create(
        FDialect,
        TSQLColumnMapper<T>.Create(FNamingStrategy),
        HasJoins,
        BaseTableName
      );
      try
        ItemGen.Joins := ASpec.GetJoins;
        if FMap <> nil then
          ItemGen.BaseOwner := FMap.TableName;
        ItemGen.Correlated := FCorrelated;
        for i := 0 to High(SelectItems) do
        begin
          if i > 0 then SB.Append(', ');
          SB.Append(ItemGen.Generate(SelectItems[i].Expression));
          if SelectItems[i].Alias <> '' then
            SB.Append(' AS ').Append(FDialect.QuoteIdentifier(SelectItems[i].Alias));
        end;
      finally
        ItemGen.Free;
      end;
    end
    else if Length(SelectedCols) > 0 then
    begin
      // Custom projection - translate property names to column names
      Typ := TReflection.Context.GetType(T);
      
      for i := 0 to High(SelectedCols) do
      begin
        if i > 0 then SB.Append(', ');
        
        ColName := SelectedCols[i]; // Default to property name
        
        // Try to find the property and get its mapped column name
        Prop := Typ.GetProperty(SelectedCols[i]);
        if Prop <> nil then
        begin
          // Check Fluent mapping first
          PropMap := nil;
          if FMap <> nil then
            FMap.Properties.TryGetValue(Prop.Name, PropMap);
            
          if (PropMap <> nil) and (PropMap.ColumnName <> '') then
            ColName := PropMap.ColumnName
          else
          begin
            // Check attributes
            for Attr in Prop.GetAttributes do
            begin
              if Attr is ColumnAttribute then
              begin
                ColName := ColumnAttribute(Attr).Name;
                Break;
              end;
            end;
          end;
        end;
        
        if (Prop <> nil) and (ColName = Prop.Name) and (FNamingStrategy <> nil) then
           ColName := FNamingStrategy.GetColumnName(Prop);
        
        SB.Append(QualifyBaseColumn(ColName, BaseTableName, HasJoins));
      end;
    end
    else
    begin
      // Select all mapped columns
      Typ := TReflection.Context.GetType(T);
      First := True;
      
      for Prop in Typ.GetProperties do
      begin
        ColName := Prop.Name;
        IsMapped := True;
        
        PropMap := nil;
        if FMap <> nil then
          FMap.Properties.TryGetValue(Prop.Name, PropMap);
          
        if PropMap <> nil then
        begin
          if PropMap.IsIgnored then IsMapped := False;
          if PropMap.ColumnName <> '' then ColName := PropMap.ColumnName;
        end;

        for Attr in Prop.GetAttributes do
        begin
          if Attr is NotMappedAttribute then IsMapped := False;
          
          if (PropMap = nil) or (PropMap.ColumnName = '') then
          begin
            if Attr is ColumnAttribute then ColName := ColumnAttribute(Attr).Name;
            if Attr is ForeignKeyAttribute then ColName := ForeignKeyAttribute(Attr).ColumnName;
          end;
        end;
        
        if (ColName = Prop.Name) and (FNamingStrategy <> nil) then
           ColName := FNamingStrategy.GetColumnName(Prop);
        
        if not IsMapped then Continue;
        
        // Skip navigation properties and lazy properties from default SELECT
        if (PropMap <> nil) and (PropMap.IsLazy or PropMap.IsNavigation) then Continue;

        // TypeKind safety net for navigation properties not explicitly marked
        LKind := Prop.PropertyType.TypeKind;
        
        if (LKind in [tkClass, tkInterface]) then
        begin
           // Allow class/interface ONLY if marked as JsonColumn
           if (PropMap = nil) or (not PropMap.IsJsonColumn) then
             Continue;
        end;

        if (LKind = tkRecord) and Prop.PropertyType.Name.StartsWith('Lazy<') then Continue;
        
        if not First then SB.Append(', ');
        First := False;
        
        SB.Append(QualifyBaseColumn(ColName, BaseTableName, HasJoins));
      end;

      // TPH root: the discriminator and the columns of the subclasses
      for ColName in GetHierarchyColumns do
      begin
        if not First then SB.Append(', ');
        First := False;
        SB.Append(QualifyBaseColumn(ColName, BaseTableName, HasJoins));
      end;
    end;

    SB.Append(' FROM ').Append(GetTableName);
    
    // Apply SQL Server Locking Hints if needed
    if (GetDialectEnum = ddSQLServer) and (ASpec <> nil) and (ASpec.GetLockMode <> lmNone) then
    begin
      SB.Append(' ').Append(FDialect.GetLockingSQL(ASpec.GetLockMode));
    end;
    
    // Add soft delete filter
    SoftDeleteFilter := GetSoftDeleteFilter;
    DiscriminatorFilter := GetDiscriminatorFilter;
    
    // Append Joins
    SB.Append(GenerateJoins(ASpec.GetJoins));
    
    // Combine filters
    if DiscriminatorFilter <> '' then
    begin
       if SoftDeleteFilter <> '' then
         SoftDeleteFilter := SoftDeleteFilter + ' AND ' + DiscriminatorFilter
       else
         SoftDeleteFilter := DiscriminatorFilter;
    end;
    
    if WhereSQL <> '' then
    begin
      SB.Append(' WHERE ').Append(WhereSQL);
      if SoftDeleteFilter <> '' then
        SB.Append(' AND ').Append(SoftDeleteFilter);
    end
    else if SoftDeleteFilter <> '' then
      SB.Append(' WHERE ').Append(SoftDeleteFilter);
      
    // Group By
    SB.Append(GenerateGroupBy(ASpec.GetGroupBy, BaseTableName, ASpec.GetJoins));
    if HavingSQL <> '' then
      SB.Append(' HAVING ').Append(HavingSQL);

    // Order By
    OrderBy := ASpec.GetOrderBy;
    if Length(OrderBy) > 0 then
    begin
      SB.Append(' ORDER BY ');
      for i := 0 to High(OrderBy) do
      begin
        if i > 0 then SB.Append(', ');
        
        SortCol := OrderBy[i].GetPropertyName;
        OwnerQualifier := QualifierForOwner(OrderBy[i].GetOwner, BaseTableName,
          ASpec.GetJoins, OwnerIsBase);
        // Lookup column name (simplified)
        Typ := TReflection.Context.GetType(T);
        P := Typ.GetProperty(SortCol);
        // The column of a joined table is not a property of T
        if (P <> nil) and ((OwnerQualifier = '') or OwnerIsBase) then
        begin
           for Attr in P.GetAttributes do
           begin
             if Attr is ColumnAttribute then SortCol := ColumnAttribute(Attr).Name;
             if Attr is ForeignKeyAttribute then SortCol := ForeignKeyAttribute(Attr).ColumnName;
           end;
        end;
        
        if OwnerQualifier <> '' then
          SB.Append(OwnerQualifier).Append('.').Append(FDialect.QuoteIdentifier(SortCol))
        else if SortCol.Contains('.') then
          SB.Append(QuoteColumnOrAlias(SortCol))
        else if HasJoins then
          SB.Append(BaseTableName).Append('.').Append(FDialect.QuoteIdentifier(SortCol))
        else
          SB.Append(FDialect.QuoteIdentifier(SortCol));
        
        if not OrderBy[i].GetAscending then
          SB.Append(' DESC');
      end;
    end;
    
    // Paging
    if ASpec.IsPagingEnabled then
    begin
      // SQL Server requires ORDER BY when using OFFSET/FETCH
      // If no ORDER BY was specified, add a default one ONLY if dialect requires it
      if (Length(OrderBy) = 0) and FDialect.RequiresOrderByForPaging then
      begin
        SB.Append(' ORDER BY ');
        // Use first column or (SELECT NULL) as fallback
        if Length(SelectedCols) > 0 then
          SB.Append(FDialect.QuoteIdentifier(SelectedCols[0]))
        else
          SB.Append('(SELECT NULL)');
      end
      else if (Length(OrderBy) > 0) and FDialect.RequiresOrderByForPaging then
      begin
         // OrderBy already appended? NO! It was appended before GroupBy in previous logic?
         // Let's check logic flow.
         // Order By was appended at line 1324.
         // Group By must come BEFORE Order By.
      end;
      
      Skip := ASpec.GetSkip;
      Take := ASpec.GetTake;
      
      // Paging syntax generation
      Result := FDialect.GeneratePaging(SB.ToString, Skip, Take);
    end
    else
    begin
      Result := SB.ToString;
    end;
    
    // Add to cache
    if (ASpec <> nil) and (Result <> '') then
    begin
      // Add Locking Clause for non-MSSQL at the very end
      if (GetDialectEnum <> ddSQLServer) and (ASpec.GetLockMode <> lmNone) then
      begin
        Result := Result + ' ' + FDialect.GetLockingSQL(ASpec.GetLockMode);
      end;
      
      TSQLCache.Instance.AddSQL(Sig, Result);
    end;
      
  finally
    SB.Free;
  end;
end;

function TSQLGenerator<T>.GenerateSelect: string;
var
  SB: TStringBuilder;
  Prop: TRttiProperty;
  ColName: string;
  Attr: TCustomAttribute;
  Typ: TRttiType;
  First, IsMapped: Boolean;
  PropMap: TPropertyMap;
  SoftDeleteFilter, DiscriminatorFilter, GlobalFilters, QFilters: string;
  LKind: TTypeKind;
begin
  FParams.Clear;
  FParamCount := 0;

  SB := TStringBuilder.Create;
  try
    SB.Append('SELECT ');

    // Select all mapped columns
    Typ := TReflection.Context.GetType(T);
    First := True;

    for Prop in Typ.GetProperties do
    begin
      ColName := Prop.Name;
      IsMapped := True;

      PropMap := nil;
      if FMap <> nil then
        FMap.Properties.TryGetValue(Prop.Name, PropMap);

      if PropMap <> nil then
      begin
        if PropMap.IsIgnored then IsMapped := False;
        if PropMap.ColumnName <> '' then ColName := PropMap.ColumnName;
      end;

      for Attr in Prop.GetAttributes do
      begin
        if Attr is NotMappedAttribute then IsMapped := False;

        if (PropMap = nil) or (PropMap.ColumnName = '') then
        begin
          if Attr is ColumnAttribute then ColName := ColumnAttribute(Attr).Name;
          if Attr is ForeignKeyAttribute then ColName := ForeignKeyAttribute(Attr).ColumnName;
        end;
      end;
      
      if (ColName = Prop.Name) and (FNamingStrategy <> nil) then
         ColName := FNamingStrategy.GetColumnName(Prop);

      if not IsMapped then Continue;

      // Skip navigation properties and lazy properties from default SELECT
      if (PropMap <> nil) and (PropMap.IsLazy or PropMap.IsNavigation) then Continue;

      // TypeKind safety net for navigation properties not explicitly marked
      LKind := Prop.PropertyType.TypeKind;

      if (LKind in [tkClass, tkInterface]) then
      begin
         // Allow class/interface ONLY if marked as JsonColumn
         if (PropMap = nil) or (not PropMap.IsJsonColumn) then
           Continue;
      end;

      if (LKind = tkRecord) and Prop.PropertyType.Name.StartsWith('Lazy<') then Continue;

      if not First then SB.Append(', ');
      First := False;

      SB.Append(FDialect.QuoteIdentifier(ColName));
    end;

    // TPH root: the discriminator and the columns of the subclasses
    for ColName in GetHierarchyColumns do
    begin
      if not First then SB.Append(', ');
      First := False;
      SB.Append(FDialect.QuoteIdentifier(ColName));
    end;

    SB.Append(' FROM ').Append(GetTableName);

    // Add global filters
    SoftDeleteFilter := GetSoftDeleteFilter;
    DiscriminatorFilter := GetDiscriminatorFilter;
    GlobalFilters := SoftDeleteFilter;
    
    if DiscriminatorFilter <> '' then
    begin
      if GlobalFilters <> '' then GlobalFilters := GlobalFilters + ' AND ';
      GlobalFilters := GlobalFilters + DiscriminatorFilter;
    end;
    
    QFilters := GetQueryFiltersSQL;
    if QFilters <> '' then
    begin
      if GlobalFilters <> '' then GlobalFilters := GlobalFilters + ' AND ';
      GlobalFilters := GlobalFilters + QFilters;
    end;
    
    if GlobalFilters <> '' then
      SB.Append(' WHERE ').Append(GlobalFilters);

    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

function TSQLGenerator<T>.GenerateCount(const ASpec: ISpecification<T>): string;
var
  WhereGen: TSQLWhereGenerator;
  WhereSQL: string;
  SB: TStringBuilder;
  SoftDeleteFilter, DiscriminatorFilter, GlobalFilters, QFilters: string;
  Pair: TPair<string, TValue>;
  HasJoins: Boolean;
  BaseTableName: string;
begin
  FParams.Clear;
  FParamCount := 0;
  HasJoins := Length(ASpec.GetJoins) > 0;
  BaseTableName := GetTableName;
  
  WhereGen := TSQLWhereGenerator.Create(
    FDialect,
    TSQLColumnMapper<T>.Create(FNamingStrategy),
    HasJoins,
    BaseTableName
  );
  try
    WhereGen.Joins := ASpec.GetJoins;
    if FMap <> nil then
      WhereGen.BaseOwner := FMap.TableName;
    WhereGen.Correlated := FCorrelated;
    WhereSQL := WhereGen.Generate(ASpec.GetExpression);
    FParamCount := WhereGen.ParamCount;
    
    // Copy params
    for Pair in WhereGen.Params do
      FParams.AddOrSetValue(Pair.Key, Pair.Value);
  finally
    WhereGen.Free;
  end;
  
  SB := TStringBuilder.Create;
  try
    SB.Append('SELECT COUNT(*) FROM ').Append(GetTableName);
    
    // Global filters
    SoftDeleteFilter := GetSoftDeleteFilter;
    DiscriminatorFilter := GetDiscriminatorFilter;
    GlobalFilters := SoftDeleteFilter;
    
    if DiscriminatorFilter <> '' then
    begin
      if GlobalFilters <> '' then GlobalFilters := GlobalFilters + ' AND ';
      GlobalFilters := GlobalFilters + DiscriminatorFilter;
    end;
    
    QFilters := GetQueryFiltersSQL;
    if QFilters <> '' then
    begin
      if GlobalFilters <> '' then GlobalFilters := GlobalFilters + ' AND ';
      GlobalFilters := GlobalFilters + QFilters;
    end;

    // Append Joins
    SB.Append(GenerateJoins(ASpec.GetJoins));

    if WhereSQL <> '' then
    begin
      SB.Append(' WHERE ').Append(WhereSQL);
      if GlobalFilters <> '' then
        SB.Append(' AND ').Append(GlobalFilters);
    end
    else if GlobalFilters <> '' then
      SB.Append(' WHERE ').Append(GlobalFilters);
      
    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

function TSQLGenerator<T>.GenerateCount: string;
var
  SoftDeleteFilter, DiscriminatorFilter: string;
begin
  FParams.Clear;
  FParamCount := 0;
  
  Result := 'SELECT COUNT(*) FROM ' + GetTableName;
  
  // Add soft delete filter
  SoftDeleteFilter := GetSoftDeleteFilter;
  DiscriminatorFilter := GetDiscriminatorFilter;
  
  if DiscriminatorFilter <> '' then
  begin
     if SoftDeleteFilter <> '' then
       Result := Result + ' WHERE ' + SoftDeleteFilter + ' AND ' + DiscriminatorFilter
     else
       Result := Result + ' WHERE ' + DiscriminatorFilter;
  end
  else if SoftDeleteFilter <> '' then
    Result := Result + ' WHERE ' + SoftDeleteFilter;
end;

function TSQLGenerator<T>.GenerateCreateTable(const ATableName: string): string;
var
  Typ: TRttiType;
  Prop: TRttiProperty;
  Attr: TCustomAttribute;
  ColName, ColType, Body: string;
  SB: TStringBuilder;
  First, IsPK, IsAutoInc, IsMapped, HasAutoInc: Boolean;
  PKCols: IList<string>;
  FKConstraints: IList<string>;
  Constraint: string;
  TypeAttr: TCustomAttribute;
  PropMap: TPropertyMap;
  i: Integer;
  FK: ForeignKeyAttribute;
  RelatedTable, RelatedPK: string;
  LConstraint: string;
  PropTypeHandle: PTypeInfo;
  LenTypeHandle: PTypeInfo;
  Underlying: PTypeInfo;
  IsSoftDeleteColumn: Boolean;
  IsRequired : Boolean;
  SoftDeleteDefaultValue: Variant;
  SoftDelAttr: SoftDeleteAttribute;
  LKind: TTypeKind;
  LTypeName, LLocalCol, LFKPropName: string;
  LRelatedTargetType: TRttiType;
  LIsNavProp: Boolean;
  LMeta: TTypeMetadata;
  NavProp: TRttiProperty;
  RelatedSchema, LFullRelatedTable: string;
  FieldFValue: TRttiField;
  MaxLen: Integer;
  PrecisionVal, ScaleVal: Integer;
  HierTypes: IList<TRttiType>;
  HierMaps: IList<TEntityMap>;
  Emitted: IList<string>;
  HIdx: Integer;
  CurMap, RootMap, SubMap: TEntityMap;
  DiscValue: Variant;
  FKCols: IList<string>;
  NavMap, FKMap, OtherNav, TgtPropMap: TPropertyMap;
  TgtMap, OtherMap: TEntityMap;
  FKRtti, NavRtti: TRttiProperty;
  TgtClass: TClass;
  FKCol, TgtTable, TgtSchema, TgtPK, TgtPKProp, TgtFull: string;
  OnDeleteAction: TCascadeAction;
begin
  SB := TStringBuilder.Create;
  PKCols := TCollections.CreateList<string>;
  FKConstraints := TCollections.CreateList<string>;
  FKCols := TCollections.CreateList<string>;
  HierTypes := TCollections.CreateList<TRttiType>;
  HierMaps := TCollections.CreateList<TEntityMap>;
  Emitted := TCollections.CreateList<string>;
  try
    Typ := TReflection.Context.GetType(T);
    First := True;
    HasAutoInc := False;

    // Table per hierarchy: the one table has the columns of every class of it
    RootMap := GetHierarchyRoot;
    if RootMap <> nil then
    begin
      HierTypes.Add(TReflection.Context.GetType(RootMap.EntityType));
      HierMaps.Add(RootMap);
      for SubMap in GetSubtypeMaps(RootMap) do
      begin
        HierTypes.Add(TReflection.Context.GetType(SubMap.EntityType));
        HierMaps.Add(SubMap);
      end;
    end
    else
    begin
      HierTypes.Add(Typ);
      HierMaps.Add(FMap);
    end;

    for HIdx := 0 to HierTypes.Count - 1 do
    begin
    Typ := HierTypes[HIdx];
    CurMap := HierMaps[HIdx];

    for Prop in Typ.GetProperties do
    begin
      if (HIdx > 0) and (Prop.Parent.Handle <> Typ.Handle) then Continue;
      IsMapped := True;
      IsPK := False;
      IsAutoInc := False;
      IsRequired := False;
      ColName := Prop.Name;
      
      PropMap := nil;
      if CurMap <> nil then
        CurMap.Properties.TryGetValue(Prop.Name, PropMap);
        
      // Precedence: 
      // 1. Explicit Fluent Mapping (PropMap.ColumnName)
      // 2. Attributes ([Column], [ForeignKey])
      // 3. Naming Strategy
      
      if PropMap <> nil then
      begin
        if PropMap.IsIgnored then IsMapped := False;  
        if PropMap.IsNavigation then IsMapped := False; // Navigation properties are NOT columns
        if PropMap.IsPK then IsPK := True;
        if PropMap.IsAutoInc then IsAutoInc := True;
        if PropMap.ColumnName <> '' then ColName := PropMap.ColumnName;
        if PropMap.IsRequired then IsRequired := True;
      end;

      // Naming Strategy fallback (apply early so ForeignKey logic uses normalized names)
      if (ColName = Prop.Name) and (FNamingStrategy <> nil) then
         ColName := FNamingStrategy.GetColumnName(Prop);

      // Class/Interface detection as a safety net (unless explicitly mapped via attributes/mapping)
      if IsMapped then
      begin
        LKind := Prop.PropertyType.TypeKind;
        if LKind in [tkClass, tkInterface] then
        begin
          // Classes/Interfaces are only mapped if they have a converter (already handled in PropMap.IsNavigation)
          if (PropMap = nil) or PropMap.IsNavigation then
            IsMapped := False;
        end
        else if LKind = tkRecord then
        begin
          LTypeName := Prop.PropertyType.Name;
          if LTypeName.StartsWith('Lazy<') then
             IsMapped := False;
        end;
      end;

      for Attr in Prop.GetAttributes do
      begin
        if Attr is NotMappedAttribute then IsMapped := False;
        if Attr is PrimaryKeyAttribute then IsPK := True;
        if Attr is AutoIncAttribute then IsAutoInc := True;
        if Attr is RequiredAttribute then IsRequired := True;
        if Attr is JsonColumnAttribute then IsMapped := True; // Force mapping for JSON columns

        if Attr is ForeignKeyAttribute then
        begin
             FK := ForeignKeyAttribute(Attr);
          
             LLocalCol := ColName;
             LRelatedTargetType := nil;
             LFKPropName := FK.ColumnName;

             LIsNavProp := (Prop.PropertyType.TypeKind = tkClass);
             if (not LIsNavProp) and (Prop.PropertyType.TypeKind = tkRecord) and Prop.PropertyType.Name.StartsWith('Lazy<') then
               LIsNavProp := True;

             if LIsNavProp then
             begin
                // Pattern A: [ForeignKey('RequesterId')] property Requester: TUser (or Lazy<TUser>)
                LLocalCol := TSQLGeneratorHelper.GetColumnNameForProperty(Typ, LFKPropName, FNamingStrategy);
                if Prop.PropertyType.TypeKind = tkRecord then
                begin
                   LMeta := TReflection.GetMetadata(Prop.PropertyType.Handle);
                   if LMeta.InnerType <> nil then
                     LRelatedTargetType := TReflection.Context.GetType(LMeta.InnerType);
                end
                else
                  LRelatedTargetType := Prop.PropertyType;
             end
             else
             begin
                // Pattern B: [ForeignKey('Requester')] property RequesterId: Integer
                NavProp := Typ.GetProperty(LFKPropName);
                if NavProp <> nil then
                begin
                   if NavProp.PropertyType.TypeKind = tkClass then
                     LRelatedTargetType := NavProp.PropertyType
                   else if (NavProp.PropertyType.TypeKind = tkRecord) and NavProp.PropertyType.Name.StartsWith('Lazy<') then
                   begin
                     LMeta := TReflection.GetMetadata(NavProp.PropertyType.Handle);
                     if LMeta.InnerType <> nil then
                       LRelatedTargetType := TReflection.Context.GetType(LMeta.InnerType);
                   end;
                end;
             end;

             RelatedSchema := '';
             if (LRelatedTargetType <> nil) and 
                TSQLGeneratorHelper.GetRelatedTableAndPK(LRelatedTargetType.AsInstance.MetaclassType, RelatedTable, RelatedSchema, RelatedPK, FNamingStrategy) then
             begin
                 LFullRelatedTable := RelatedTable;
                 if RelatedSchema <> '' then
                   LFullRelatedTable := RelatedSchema + '.' + RelatedTable;

                 LConstraint := Format('FOREIGN KEY (%s) REFERENCES %s (%s)', 
                   [FDialect.QuoteIdentifier(LLocalCol), 
                    FDialect.QuoteIdentifier(LFullRelatedTable), 
                    FDialect.QuoteIdentifier(RelatedPK)]);
                    
                 // The action of [ForeignKey] itself wins; without one, the
                 // [DeleteBehavior] of the navigation property applies
                 OnDeleteAction := FK.OnDelete;
                 if (OnDeleteAction = caNoAction) and (PropMap <> nil) then
                   OnDeleteAction := PropMap.DeleteBehavior;
                 if OnDeleteAction <> caNoAction then
                   LConstraint := LConstraint + ' ON DELETE ' + TSQLGeneratorHelper.GetCascadeSQL(OnDeleteAction);
                   
                 if FK.OnUpdate <> caNoAction then
                   LConstraint := LConstraint + ' ON UPDATE ' + TSQLGeneratorHelper.GetCascadeSQL(FK.OnUpdate);
                   
                 FKConstraints.Add(LConstraint);
                 FKCols.Add(LLocalCol);
             end;
        end;
        
        if Attr is ColumnAttribute then
        begin
          if (PropMap = nil) or (PropMap.ColumnName = '') then
            ColName := ColumnAttribute(Attr).Name;
        end;
      end;

      
      // A sequenced key takes its id from a generator, not from an identity
      // column (the insert path already lets IsSequenced win over IsAutoInc)
      if (PropMap <> nil) and PropMap.IsSequenced then
        IsAutoInc := False;

      if not IsMapped then Continue;

      // A column already emitted by another class of the hierarchy
      if Emitted.Contains(LowerCase(ColName)) then Continue;
      Emitted.Add(LowerCase(ColName));
      // Columns of subclasses are nullable: other subclasses never fill them
      if HIdx > 0 then
      begin
        IsPK := False;
        IsAutoInc := False;
        IsRequired := False;
      end;

      if not First then SB.Append(', ');
      First := False;
      
      SB.Append(FDialect.QuoteIdentifier(ColName));
      SB.Append(' ');
      
      PropTypeHandle := Prop.PropertyType.Handle;
      
      // Extract Precision and Scale from PropMap or PrecisionAttribute
      PrecisionVal := 0;
      ScaleVal := 0;
      if PropMap <> nil then
      begin
        PrecisionVal := PropMap.Precision;
        ScaleVal := PropMap.Scale;
      end;
      if PrecisionVal = 0 then
      begin
        for Attr in Prop.GetAttributes do
        begin
          if Attr is PrecisionAttribute then
          begin
            PrecisionVal := PrecisionAttribute(Attr).Precision;
            ScaleVal := PrecisionAttribute(Attr).Scale;
            Break;
          end;
        end;
      end;

      // Handle Explicit DbType (Attributes or Fluent).
      // Skip GetColumnTypeForField when AutoInc is True: DiscoverAttributes always fills
      // PropMap.DataType from the property type (e.g. ftInteger), so we must NOT fall into
      // GetColumnTypeForField for AutoInc columns - TBaseDialect returns plain 'INTEGER'
      // from that path, losing the dialect-specific identity syntax (e.g. 'INTEGER GENERATED
      // BY DEFAULT AS IDENTITY' for Firebird, 'SERIAL' for PostgreSQL).
      if (PropMap <> nil) and (PropMap.DataType <> ftUnknown) and (not IsAutoInc) then
      begin
        ColType := FDialect.GetColumnTypeForField(PropMap.DataType, IsAutoInc, PrecisionVal, ScaleVal);
      end
      else
      begin
        // Handle Nullable<T>
        if IsNullable(Prop.PropertyType.Handle) then
        begin
          IsRequired := false;  // can't be nullable<T> and required
          Underlying := GetUnderlyingType(Prop.PropertyType.Handle);
          if Underlying <> nil then
            PropTypeHandle := Underlying;
        end
        // Handle Prop<T> (Smart Types)
        else if (Prop.PropertyType.TypeKind = tkRecord) then
        begin
           FieldFValue := Prop.PropertyType.GetField('FValue');
           if (FieldFValue <> nil) and 
              (Prop.PropertyType.Name.Contains('Prop<') or (Prop.PropertyType.GetProperty('Value') <> nil)) then
           begin
              PropTypeHandle := FieldFValue.FieldType.Handle;
           end;
        end;
        
        ColType := FDialect.GetColumnType(PropTypeHandle, IsAutoInc, PrecisionVal, ScaleVal);
      end;
      
      // Apply MaxLength for string columns - check from PropMap or Attribute
      MaxLen := 0;
      if (PropMap <> nil) and (PropMap.MaxLength > 0) then
        MaxLen := PropMap.MaxLength
      else
      begin
        // Check for MaxLengthAttribute
        for Attr in Prop.GetAttributes do
        begin
          if Attr is MaxLengthAttribute then
          begin
            MaxLen := MaxLengthAttribute(Attr).Length;
            Break;
          end;
        end;
      end;
      
      // For string types with MaxLength, replace generic types with sized VARCHAR.
      // A Smart Property (Prop<T>) is a record: the length rule uses the wrapped type.
      LenTypeHandle := PropTypeHandle;
      if (LenTypeHandle <> nil) and (LenTypeHandle.Kind = tkRecord) then
      begin
        FieldFValue := Prop.PropertyType.GetField('FValue');
        if FieldFValue <> nil then
          LenTypeHandle := FieldFValue.FieldType.Handle;
      end;

      if (MaxLen > 0) and (LenTypeHandle.Kind in [tkString, tkUString, tkWString, tkChar, tkWChar]) then
      begin
        if GetDialectEnum = ddSQLServer then
          ColType := Format('NVARCHAR(%d)', [MaxLen])
        else if GetDialectEnum = ddOracle then
          ColType := Format('VARCHAR2(%d)', [MaxLen])
        else
          ColType := Format('VARCHAR(%d)', [MaxLen]);
      end;

      // [EnumAsString]: the column holds the enum name, so it is text
      for Attr in Prop.GetAttributes do
        if Attr is EnumAsStringAttribute then
        begin
          if MaxLen <= 0 then
            MaxLen := 50;
          if GetDialectEnum = ddSQLServer then
            ColType := Format('NVARCHAR(%d)', [MaxLen])
          else if GetDialectEnum = ddOracle then
            ColType := Format('VARCHAR2(%d)', [MaxLen])
          else
            ColType := Format('VARCHAR(%d)', [MaxLen]);
          Break;
        end;

      // [ColumnType('...')]: the declared type wins over the derived one
      for Attr in Prop.GetAttributes do
        if Attr is ColumnTypeAttribute then
        begin
          ColType := ColumnTypeAttribute(Attr).TypeName;
          Break;
        end;

      SB.Append(ColType);
      
      // Check if this is a soft delete column and add DEFAULT
      IsSoftDeleteColumn := False;
      for TypeAttr in Typ.GetAttributes do
      begin
        if TypeAttr is SoftDeleteAttribute then
        begin
          SoftDelAttr := SoftDeleteAttribute(TypeAttr);
          if SameText(ColName, SoftDelAttr.ColumnName) then
          begin
            IsSoftDeleteColumn := True;
            SoftDeleteDefaultValue := SoftDelAttr.NotDeletedValue;
            Break;
          end;
        end;
      end;
      
      if IsPK then
      begin
        PKCols.Add(FDialect.QuoteIdentifier(ColName));
        if IsAutoInc then
        begin
            SB.Append(' PRIMARY KEY');
            HasAutoInc := True;
        end
        else
          IsRequired := true;
      end;

      if IsRequired then
        SB.Append(' NOT NULL');

      if (not IsPk) and IsSoftDeleteColumn then
      begin
        // A Boolean column takes the dialect's literal: PostgreSQL rejects
        // DEFAULT 0 on a BOOLEAN column.
        if (Prop.PropertyType.Handle = TypeInfo(Boolean)) or
           (PropTypeHandle = TypeInfo(Boolean)) then
          SB.Append(' DEFAULT ').Append(FDialect.BooleanToSQL(
            Boolean(SoftDeleteDefaultValue)))
        else
          SB.Append(' DEFAULT ').Append(VarToStr(SoftDeleteDefaultValue));
      end;
    end; // End of Properties Loop
    end; // End of hierarchy loop

    // Discriminator column of the hierarchy
    if (RootMap <> nil) and (not Emitted.Contains(LowerCase(RootMap.DiscriminatorColumn))) then
    begin
      DiscValue := Null;
      for SubMap in GetSubtypeMaps(RootMap) do
        if not VarIsNull(SubMap.DiscriminatorValue) then
        begin
          DiscValue := SubMap.DiscriminatorValue;
          Break;
        end;
      if not First then SB.Append(', ');
      First := False;
      SB.Append(FDialect.QuoteIdentifier(RootMap.DiscriminatorColumn)).Append(' ');
      if VarIsNumeric(DiscValue) then
        SB.Append(FDialect.GetColumnType(TypeInfo(Integer), False, 0, 0))
      else
        SB.Append(FDialect.GetColumnType(TypeInfo(string), False, 0, 0));
    end;

    // Add Composite PK constraint or Single PK constraint (if not AutoInc)
    if (PKCols.Count > 0) and not HasAutoInc then
    begin
      SB.Append(', PRIMARY KEY (');
      for i := 0 to PKCols.Count - 1 do
      begin
        if i > 0 then SB.Append(', ');
        SB.Append(PKCols[i]);
      end;
      SB.Append(')');
    end;
    
    // Foreign keys declared in the fluent model: BelongsTo / HasOne with
    // HasForeignKey, when the key column is on this entity.
    if (FMap <> nil) and (RootMap = nil) then
    begin
      Typ := TReflection.Context.GetType(T);
      for NavMap in FMap.Properties.Values do
      begin
        if (not NavMap.IsNavigation) or (NavMap.ForeignKeyColumn = '') then Continue;
        if not (NavMap.Relationship in [rtManyToOne, rtOneToOne]) then Continue;
        FKRtti := Typ.GetProperty(NavMap.ForeignKeyColumn);
        NavRtti := Typ.GetProperty(NavMap.PropertyName);
        if (FKRtti = nil) or (NavRtti = nil) then Continue;
        if NavRtti.PropertyType.TypeKind <> tkClass then Continue;

        FKCol := FKRtti.Name;
        if FMap.Properties.TryGetValue(FKRtti.Name, FKMap) and (FKMap.ColumnName <> '') then
          FKCol := FKMap.ColumnName;
        if (FKCol = FKRtti.Name) and (FNamingStrategy <> nil) then
          FKCol := FNamingStrategy.GetColumnName(FKRtti);
        if FKCols.Contains(FKCol) then Continue;

        // The referenced table and key: from the model, else from attributes
        TgtClass := NavRtti.PropertyType.AsInstance.MetaclassType;
        TgtTable := '';
        TgtSchema := '';
        TgtPK := '';
        TgtMap := nil;
        if TModelBuilder.Instance.HasMap(TgtClass.ClassInfo) then
          TgtMap := TModelBuilder.Instance.GetMap(TgtClass.ClassInfo);
        if (TgtMap <> nil) and (TgtMap.TableName <> '') then
        begin
          TgtTable := TgtMap.TableName;
          TgtSchema := TgtMap.Schema;
        end;
        if TgtMap <> nil then
        begin
          TgtPKProp := NavMap.PrincipalKey;
          if TgtPKProp = '' then
            for TgtPropMap in TgtMap.Properties.Values do
              if TgtPropMap.IsPK then
              begin
                TgtPKProp := TgtPropMap.PropertyName;
                Break;
              end;
          if (TgtPKProp <> '') and TgtMap.Properties.TryGetValue(TgtPKProp, TgtPropMap) then
          begin
            TgtPK := TgtPropMap.ColumnName;
            if (TgtPK = '') or ((TgtPK = TgtPKProp) and (FNamingStrategy <> nil)) then
              TgtPK := FNamingStrategy.GetColumnName(
                TReflection.Context.GetType(TgtClass).GetProperty(TgtPKProp));
          end;
        end;
        if (TgtTable = '') or (TgtPK = '') then
        begin
          if not TSQLGeneratorHelper.GetRelatedTableAndPK(TgtClass, RelatedTable,
            RelatedSchema, RelatedPK, FNamingStrategy) then Continue;
          if TgtTable = '' then
          begin
            TgtTable := RelatedTable;
            TgtSchema := RelatedSchema;
          end;
          if TgtPK = '' then TgtPK := RelatedPK;
        end;

        TgtFull := TgtTable;
        if TgtSchema <> '' then TgtFull := TgtSchema + '.' + TgtTable;
        LConstraint := Format('FOREIGN KEY (%s) REFERENCES %s (%s)',
          [FDialect.QuoteIdentifier(FKCol), FDialect.QuoteIdentifier(TgtFull),
           FDialect.QuoteIdentifier(TgtPK)]);

        // ON DELETE: declared on this side, or on the collection of the other
        OnDeleteAction := NavMap.DeleteBehavior;
        if (OnDeleteAction = caNoAction) and (TgtMap <> nil) then
          for OtherMap in TModelBuilder.Instance.GetMaps do
            if OtherMap = TgtMap then
              for OtherNav in OtherMap.Properties.Values do
                if OtherNav.IsNavigation and (OtherNav.Relationship = rtOneToMany) and
                   SameText(OtherNav.ForeignKeyColumn, FKRtti.Name) and
                   (OtherNav.DeleteBehavior <> caNoAction) and
                   ((OtherNav.InverseProperty = '') or
                    SameText(OtherNav.InverseProperty, NavMap.PropertyName)) then
                  OnDeleteAction := OtherNav.DeleteBehavior;
        if OnDeleteAction <> caNoAction then
          LConstraint := LConstraint + ' ON DELETE ' + TSQLGeneratorHelper.GetCascadeSQL(OnDeleteAction);

        FKConstraints.Add(LConstraint);
        FKCols.Add(FKCol);
      end;
    end;

    // Add FK Constraints
    for Constraint in FKConstraints do
    begin
      SB.Append(', ').Append(Constraint);
    end;
    
    Body := SB.ToString;
    Result := FDialect.GetCreateTableSQL(ATableName, Body);
  finally
    FKConstraints := nil;
    FKCols := nil;
    PKCols := nil;
    SB.Free;
  end;
end;




function TSQLGenerator<T>.GetJoinTypeSQL(AType: TJoinType): string;
begin
  case AType of
    jtInner: Result := 'INNER JOIN';
    jtLeft: Result := 'LEFT JOIN';
    jtRight: Result := 'RIGHT JOIN';
    jtFull:
      begin
        // MySQL and MariaDB have no FULL JOIN: they read "FULL" as a table
        // alias and fail later, on the ON clause, with a misleading message.
        if TSQLGeneratorHelper.ResolveDialect(FDialect) in [ddMySQL, ddMariaDB] then
          raise ENotSupportedException.Create(
            'FULL JOIN is not supported by MySQL/MariaDB. Combine JoinLeft and JoinRight instead.');
        Result := 'FULL JOIN';
      end;
    jtCross: Result := 'CROSS JOIN';
  else
    Result := 'INNER JOIN';
  end;
end;

function TSQLGenerator<T>.GenerateJoins(const AJoins: TArray<IJoin>): string;
var
  SB: TStringBuilder;
  JoinObj: IJoin;
  WhereGen: TSQLWhereGenerator;
  Pair: TPair<string, TValue>;
begin
  if Length(AJoins) = 0 then Exit('');
  
  SB := TStringBuilder.Create;
  try
    for JoinObj in AJoins do
    begin
       SB.Append(' ')
         .Append(GetJoinTypeSQL(JoinObj.GetJoinType))
         .Append(' ')
         .Append(FDialect.QuoteIdentifier(JoinObj.GetTableName));
         
       if JoinObj.GetAlias <> '' then
         SB.Append(' ').Append(FDialect.QuoteIdentifier(JoinObj.GetAlias));
         
       if JoinObj.GetJoinType <> jtCross then
       begin
         WhereGen := TSQLWhereGenerator.Create(FDialect, nil, False, GetTableName);
         try
           WhereGen.Joins := AJoins;
           if FMap <> nil then
             WhereGen.BaseOwner := FMap.TableName;
    WhereGen.Correlated := FCorrelated;
           SB.Append(' ON ')
             .Append(WhereGen.Generate(JoinObj.GetCondition));
             
           // Merge Params
           for Pair in WhereGen.Params do
             FParams.AddOrSetValue(Pair.Key, Pair.Value);
             
         finally
           WhereGen.Free;
         end;
       end;
    end;
    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

function TSQLGenerator<T>.QualifierForOwner(const AOwner, ABaseTableName: string;
  const AJoins: TArray<IJoin>; out AIsBase: Boolean): string;
var
  J: IJoin;
begin
  Result := '';
  AIsBase := False;
  if (AOwner = '') or (Length(AJoins) = 0) then
    Exit;
  if (FMap <> nil) and SameText(AOwner, FMap.TableName) then
  begin
    AIsBase := True;
    Exit(ABaseTableName);
  end;
  for J in AJoins do
    if SameText(J.GetTableName, AOwner) then
    begin
      if J.GetAlias <> '' then
        Exit(FDialect.QuoteIdentifier(J.GetAlias));
      Exit(FDialect.QuoteIdentifier(J.GetTableName));
    end;
end;

function TSQLGenerator<T>.GenerateGroupBy(const AGroupBy: TArray<string>;
  const ABaseTableName: string; const AJoins: TArray<IJoin>): string;
var
  SB: TStringBuilder;
  i, Sep: Integer;
  Qualifier: string;
  IsBase: Boolean;
begin
  if Length(AGroupBy) = 0 then Exit('');
  
  SB := TStringBuilder.Create;
  try
    SB.Append(' GROUP BY ');
    for i := 0 to High(AGroupBy) do
    begin
      if i > 0 then SB.Append(', ');
      Sep := Pos(SpecOwnerSeparator, AGroupBy[i]);
      if Sep > 0 then
      begin
        // Owner + separator + column: a prototype property of some table
        Qualifier := QualifierForOwner(Copy(AGroupBy[i], 1, Sep - 1),
          ABaseTableName, AJoins, IsBase);
        if Qualifier <> '' then
          SB.Append(Qualifier).Append('.').Append(FDialect.QuoteIdentifier(
            Copy(AGroupBy[i], Sep + 1, MaxInt)))
        else
          SB.Append(QuoteColumnOrAlias(Copy(AGroupBy[i], Sep + 1, MaxInt)));
      end
      else
        SB.Append(QuoteColumnOrAlias(AGroupBy[i]));
    end;
    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

function TSQLGenerator<T>.QuoteColumnOrAlias(const AName: string): string;
var
  Parts: TArray<string>;
  i: Integer;
begin
  if AName.Contains('.') then
  begin
    Parts := AName.Split(['.']);
    Result := '';
    for i := 0 to High(Parts) do
    begin
      if i > 0 then Result := Result + '.';
      Result := Result + FDialect.QuoteIdentifier(Parts[i]);
    end;
  end
  else
    Result := FDialect.QuoteIdentifier(AName);
end;

end.

