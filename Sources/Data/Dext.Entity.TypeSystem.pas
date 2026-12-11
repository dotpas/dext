unit Dext.Entity.TypeSystem;

interface

uses
  System.SysUtils,
  System.Classes,
  System.Rtti,
  System.TypInfo,
  Dext.Collections,
  Dext.Core.Reflection,
  Dext.Core.ValueConverters,
  Dext.Specifications.Types,
  Dext.Specifications.Interfaces; // For IPredicate/IExpression

type
  /// <summary>
  ///   Holds the heavy RTTI metadata for a property.
  ///   Class-based to ensure single instance per property per entity type.
  /// </summary>
  TPropertyInfo = class
  private
    FName: string;
    FPropInfo: PPropInfo;
    FPropTypeInfo: PTypeInfo;
    FConverter: IValueConverter;
    FHandler: IPropertyHandler; // Cached handler for high-performance access
  public
    constructor Create(const AName: string; APropInfo: PPropInfo; APropTypeInfo: PTypeInfo; AConverter: IValueConverter = nil);
    
    // RTTI & Metadata
    property Name: string read FName;
    property PropInfo: PPropInfo read FPropInfo;
    property PropTypeInfo: PTypeInfo read FPropTypeInfo;
    property Converter: IValueConverter read FConverter write FConverter;
    
    // Runtime Access helpers (using TypeInfo cache)
    function GetValue(Instance: TObject): TValue;
    procedure SetValue(Instance: TObject; const Value: TValue);
  end;

  /// <summary>
  ///   Lightweight record wrapper for TPropertyInfo that provides strongest typing and
  ///   operator overloading for the Query Expressions syntax.
  ///   TProp&lt;Integer&gt; -&gt; allows operators &gt;, &lt;, =, etc. against Integers.
  /// </summary>
  TProp<T> = record
  private
    FInfo: TPropertyInfo;
    // Set when the value is computed (Total - Discount, Name.ToUpper): the
    // record then stands for that expression, not for a property.
    FExpression: IExpression;
    function Node: IExpression;
    function Cmp(const AValue: TValue; AOp: TBinaryOperator): TFluentExpression;
    function Fn(AKind: TFunctionKind; AArg1: Integer = 0; AArg2: Integer = 0): IExpression;
    class function Arith(const ALeft, ARight: IExpression;
      AOp: TArithmeticOperator): TProp<T>; static;
  public
    /// <summary>A TProp that stands for an expression (a calculated value).</summary>
    class function FromExpression(const AExpression: IExpression): TProp<T>; static;
    // Implicit conversion to "Old" TPropExpression for backward compatibility
    class operator Implicit(const Value: TProp<T>): TPropExpression;
    class operator Implicit(const Value: TProp<T>): string;
    
    // Implicit from TPropertyInfo (used by the scaffold/init)
    class operator Implicit(const Value: TPropertyInfo): TProp<T>;
    
    // Implicit to TPropertyInfo (for usage in IEntityBuilder)
    class operator Implicit(const Value: TProp<T>): TPropertyInfo;

    // Operators returning TFluentExpression (compatible with logical & and |)
    class operator Equal(const Left: TProp<T>; Right: T): TFluentExpression;
    class operator NotEqual(const Left: TProp<T>; Right: T): TFluentExpression;
    class operator GreaterThan(const Left: TProp<T>; Right: T): TFluentExpression;
    class operator GreaterThanOrEqual(const Left: TProp<T>; Right: T): TFluentExpression;
    class operator LessThan(const Left: TProp<T>; Right: T): TFluentExpression;
    class operator LessThanOrEqual(const Left: TProp<T>; Right: T): TFluentExpression;
    
    // Fluent Methods (Strings, Nulls, Sets)
    function Like(const Pattern: string): TFluentExpression;
    function NotLike(const Pattern: string): TFluentExpression;
    function StartsWith(const Value: string): TFluentExpression;
    function EndsWith(const Value: string): TFluentExpression;
    function Contains(const Value: string): TFluentExpression;
    
    function In_(const Values: TArray<T>): TFluentExpression;
    function NotIn(const Values: TArray<T>): TFluentExpression;
    
    function IsNull: TFluentExpression;
    function IsNotNull: TFluentExpression;
    
    function Between(const Lower, Upper: T): TFluentExpression;

    /// <summary>A path inside a JSON column, as TPropExpression.Json.</summary>
    function Json(const APath: string): TPropExpression;

    // Arithmetic: the result is a TProp that stands for the expression
    class operator Add(const Left: TProp<T>; Right: T): TProp<T>;
    class operator Add(const Left, Right: TProp<T>): TProp<T>;
    class operator Subtract(const Left: TProp<T>; Right: T): TProp<T>;
    class operator Subtract(const Left, Right: TProp<T>): TProp<T>;
    class operator Multiply(const Left: TProp<T>; Right: T): TProp<T>;
    class operator Multiply(const Left, Right: TProp<T>): TProp<T>;
    class operator Divide(const Left: TProp<T>; Right: T): TProp<T>;
    class operator Divide(const Left, Right: TProp<T>): TProp<T>;
    class operator Modulus(const Left: TProp<T>; Right: T): TProp<T>;
    class operator Modulus(const Left, Right: TProp<T>): TProp<T>;
    class operator IntDivide(const Left: TProp<T>; Right: T): TProp<T>;
    class operator IntDivide(const Left, Right: TProp<T>): TProp<T>;
    // Comparison with another property or expression
    class operator Equal(const Left, Right: TProp<T>): TFluentExpression;
    class operator NotEqual(const Left, Right: TProp<T>): TFluentExpression;
    class operator GreaterThan(const Left, Right: TProp<T>): TFluentExpression;
    class operator GreaterThanOrEqual(const Left, Right: TProp<T>): TFluentExpression;
    class operator LessThan(const Left, Right: TProp<T>): TFluentExpression;
    class operator LessThanOrEqual(const Left, Right: TProp<T>): TFluentExpression;

    // Scalar functions, the same as Prop<T> in Dext.Core.SmartTypes
    function ToUpper: TProp<string>;
    function ToLower: TProp<string>;
    function Trim: TProp<string>;
    function Len: TProp<Integer>;
    /// <summary>The index is zero-based (LINQ).</summary>
    function Substring(AStartIndex, ALength: Integer): TProp<string>;
    function Concat(const AValue: string): TProp<string>; overload;
    function Concat(const AOther: TProp<string>): TProp<string>; overload;
    function Replace(const AOld, ANew: string): TProp<string>;
    function Year: TProp<Integer>;
    function Month: TProp<Integer>;
    function Day: TProp<Integer>;
    function Hour: TProp<Integer>;
    function Minute: TProp<Integer>;
    function Date: TProp<TDate>;
    function AddDays(ADays: Integer): TProp<T>;
    function Abs: TProp<T>;
    /// <summary>Rounds half away from zero, as ROUND does in SQL.</summary>
    function Round(ADigits: Integer = 0): TProp<T>;
    function Coalesce<TResult>(const ADefault: TResult): TProp<TResult>;

    /// <summary>The node of the property, or the calculated expression.</summary>
    property Expression: IExpression read Node;
    
    // OrderBy
    function Asc: IOrderBy;
    function Desc: IOrderBy;

    // Access to underlying metadata
    property Info: TPropertyInfo read FInfo;
  end;

  /// <summary>
  ///   Fluent builder for creating and populating entities using TypeSystem metadata.
  /// </summary>
  IEntityBuilder<T: class> = interface
    ['{A1C2E3B4-D5F6-4789-8123-456789ABCDEF}']
    function Prop(const AInfo: TPropertyInfo; const AValue: TValue): IEntityBuilder<T>; overload;
    function Prop(const AProp: TProp<string>; const AValue: string): IEntityBuilder<T>; overload;
    function Prop(const AProp: TProp<Integer>; const AValue: Integer): IEntityBuilder<T>; overload;
    function Prop(const AProp: TProp<Double>; const AValue: Double): IEntityBuilder<T>; overload;
    function Prop(const AProp: TProp<Boolean>; const AValue: Boolean): IEntityBuilder<T>; overload;
    function Prop(const AProp: TProp<TDateTime>; const AValue: TDateTime): IEntityBuilder<T>; overload;
    function Build: T;
  end;

  /// <summary>
  ///   Default implementation of IEntityBuilder.
  /// </summary>
  TEntityBuilder<T: class> = class(TInterfacedObject, IEntityBuilder<T>)
  private
    FEntity: T;
  public
    constructor Create;
    destructor Destroy; override;
    function Prop(const AInfo: TPropertyInfo; const AValue: TValue): IEntityBuilder<T>; overload;
    function Prop(const AProp: TProp<string>; const AValue: string): IEntityBuilder<T>; overload;
    function Prop(const AProp: TProp<Integer>; const AValue: Integer): IEntityBuilder<T>; overload;
    function Prop(const AProp: TProp<Double>; const AValue: Double): IEntityBuilder<T>; overload;
    function Prop(const AProp: TProp<Boolean>; const AValue: Boolean): IEntityBuilder<T>; overload;
    function Prop(const AProp: TProp<TDateTime>; const AValue: TDateTime): IEntityBuilder<T>; overload;
    function Build: T;
  end;

  /// <summary>
  ///   Static registry for an entity type.
  ///   This class is inherited by scaffolded classes to provide fast access to metadata and builders.
  ///   e.g. TUserType = class(TEntityType&lt;TUser&gt;)
  /// </summary>
  TEntityType<T: class> = class
  public
    class var EntityTypeInfo: PTypeInfo;
    class constructor Create;
    class function New: IEntityBuilder<T>;
    class function Construct(const AInit: TProc<IEntityBuilder<T>>): T; static;
  end;

implementation

{ TPropertyInfo }

constructor TPropertyInfo.Create(const AName: string; APropInfo: PPropInfo;
  APropTypeInfo: PTypeInfo; AConverter: IValueConverter);
begin
  FName := AName;
  FPropInfo := APropInfo;
  FPropTypeInfo := APropTypeInfo;
  FConverter := AConverter;
end;

function TPropertyInfo.GetValue(Instance: TObject): TValue;
begin
  if FHandler = nil then
    FHandler := TReflection.GetHandler(Instance.ClassInfo, FName);
    
  if FHandler <> nil then
    Result := FHandler.GetValue(Instance)
  else
    Result := TValue.Empty;
end;

procedure TPropertyInfo.SetValue(Instance: TObject; const Value: TValue);
begin
  if FHandler = nil then
    FHandler := TReflection.GetHandler(Instance.ClassInfo, FName);

  if FHandler <> nil then
    FHandler.SetValue(Instance, Value);
end;

{ TProp<T> }

class operator TProp<T>.Implicit(const Value: TProp<T>): string;
begin
  if Value.FInfo = nil then
    Result := ''
  else
    Result := Value.FInfo.Name;
end;

class operator TProp<T>.Implicit(const Value: TProp<T>): TPropExpression;
begin
  if Value.FInfo = nil then
    Result := TPropExpression.Create('')
  else
    Result := TPropExpression.Create(Value.FInfo.Name);
end;

class operator TProp<T>.Implicit(const Value: TPropertyInfo): TProp<T>;
begin
  Result.FInfo := Value;
end;

class operator TProp<T>.Implicit(const Value: TProp<T>): TPropertyInfo;
begin
  Result := Value.FInfo;
end;

class operator TProp<T>.Equal(const Left: TProp<T>; Right: T): TFluentExpression;
begin
  Result := Left.Cmp(TValue.From<T>(Right), boEqual);
end;

class operator TProp<T>.NotEqual(const Left: TProp<T>; Right: T): TFluentExpression;
begin
  Result := Left.Cmp(TValue.From<T>(Right), boNotEqual);
end;

class operator TProp<T>.GreaterThan(const Left: TProp<T>; Right: T): TFluentExpression;
begin
  Result := Left.Cmp(TValue.From<T>(Right), boGreaterThan);
end;

class operator TProp<T>.GreaterThanOrEqual(const Left: TProp<T>; Right: T): TFluentExpression;
begin
  Result := Left.Cmp(TValue.From<T>(Right), boGreaterThanOrEqual);
end;

class operator TProp<T>.LessThan(const Left: TProp<T>; Right: T): TFluentExpression;
begin
  Result := Left.Cmp(TValue.From<T>(Right), boLessThan);
end;

class operator TProp<T>.LessThanOrEqual(const Left: TProp<T>; Right: T): TFluentExpression;
begin
  Result := Left.Cmp(TValue.From<T>(Right), boLessThanOrEqual);
end;

function TProp<T>.Like(const Pattern: string): TFluentExpression;
begin
  Result := Cmp(TValue.From<string>(Pattern), boLike);
end;

function TProp<T>.NotLike(const Pattern: string): TFluentExpression;
begin
  Result := Cmp(TValue.From<string>(Pattern), boNotLike);
end;

function TProp<T>.Json(const APath: string): TPropExpression;
begin
  if FInfo = nil then
    raise EArgumentException.Create(
      'TProp<T> has no property: it was not initialized.');
  Result := TPropExpression.Create(FInfo.Name, APath);
end;

function TProp<T>.StartsWith(const Value: string): TFluentExpression;
begin
  Result := Cmp(TValue.From<string>(Value), boStartsWith);
end;

function TProp<T>.EndsWith(const Value: string): TFluentExpression;
begin
  Result := Cmp(TValue.From<string>(Value), boEndsWith);
end;

function TProp<T>.Contains(const Value: string): TFluentExpression;
begin
  Result := Cmp(TValue.From<string>(Value), boContains);
end;

function TProp<T>.In_(const Values: TArray<T>): TFluentExpression;
var
  LBinary: IExpression;
begin
  LBinary := Cmp(TValue.From<TArray<T>>(Values), boIn);
  Result := TFluentExpression.From(LBinary);
end;

function TProp<T>.NotIn(const Values: TArray<T>): TFluentExpression;
var
  LBinary: IExpression;
begin
  LBinary := Cmp(TValue.From<TArray<T>>(Values), boNotIn);
  Result := TFluentExpression.From(LBinary);
end;

function TProp<T>.IsNull: TFluentExpression;
begin
  if FExpression <> nil then
    Result := TFluentExpression.From(TUnaryExpression.Create(FExpression, uoIsNull))
  else
    Result := TPropExpression.Create(FInfo.Name).IsNull;
end;

function TProp<T>.IsNotNull: TFluentExpression;
begin
  if FExpression <> nil then
    Result := TFluentExpression.From(TUnaryExpression.Create(FExpression, uoIsNotNull))
  else
    Result := TPropExpression.Create(FInfo.Name).IsNotNull;
end;

function TProp<T>.Between(const Lower, Upper: T): TFluentExpression;
begin
  Result := TFluentExpression.From(TLogicalExpression.Create(
    Cmp(TValue.From<T>(Lower), boGreaterThanOrEqual),
    Cmp(TValue.From<T>(Upper), boLessThanOrEqual), loAnd));
end;

function TProp<T>.Node: IExpression;
begin
  if FExpression <> nil then
    Result := FExpression
  else if FInfo <> nil then
    Result := TPropertyExpression.Create(FInfo.Name)
  else
    raise EArgumentException.Create(
      'TProp<T> has no property: it was not initialized.');
end;

function TProp<T>.Cmp(const AValue: TValue; AOp: TBinaryOperator): TFluentExpression;
begin
  Result := TFluentExpression.From(TBinaryExpression.Create(Node,
    TLiteralExpression.Create(AValue), AOp));
end;

function TProp<T>.Fn(AKind: TFunctionKind; AArg1, AArg2: Integer): IExpression;
begin
  Result := TFunctionExpression.Create(AKind, Node, AArg1, AArg2);
end;

class function TProp<T>.FromExpression(const AExpression: IExpression): TProp<T>;
begin
  Result.FInfo := nil;
  Result.FExpression := AExpression;
end;

class function TProp<T>.Arith(const ALeft, ARight: IExpression;
  AOp: TArithmeticOperator): TProp<T>;
begin
  Result.FInfo := nil;
  Result.FExpression := TArithmeticExpression.Create(ALeft, ARight, AOp);
end;

class operator TProp<T>.Add(const Left: TProp<T>; Right: T): TProp<T>;
begin
  Result := Arith(Left.Node, TLiteralExpression.Create(TValue.From<T>(Right)), aoAdd);
end;

class operator TProp<T>.Add(const Left, Right: TProp<T>): TProp<T>;
begin
  Result := Arith(Left.Node, Right.Node, aoAdd);
end;

class operator TProp<T>.Subtract(const Left: TProp<T>; Right: T): TProp<T>;
begin
  Result := Arith(Left.Node, TLiteralExpression.Create(TValue.From<T>(Right)), aoSubtract);
end;

class operator TProp<T>.Subtract(const Left, Right: TProp<T>): TProp<T>;
begin
  Result := Arith(Left.Node, Right.Node, aoSubtract);
end;

class operator TProp<T>.Multiply(const Left: TProp<T>; Right: T): TProp<T>;
begin
  Result := Arith(Left.Node, TLiteralExpression.Create(TValue.From<T>(Right)), aoMultiply);
end;

class operator TProp<T>.Multiply(const Left, Right: TProp<T>): TProp<T>;
begin
  Result := Arith(Left.Node, Right.Node, aoMultiply);
end;

class operator TProp<T>.Divide(const Left: TProp<T>; Right: T): TProp<T>;
begin
  Result := Arith(Left.Node, TLiteralExpression.Create(TValue.From<T>(Right)), aoDivide);
end;

class operator TProp<T>.Divide(const Left, Right: TProp<T>): TProp<T>;
begin
  Result := Arith(Left.Node, Right.Node, aoDivide);
end;

class operator TProp<T>.Modulus(const Left: TProp<T>; Right: T): TProp<T>;
begin
  Result := Arith(Left.Node, TLiteralExpression.Create(TValue.From<T>(Right)), aoModulus);
end;

class operator TProp<T>.Modulus(const Left, Right: TProp<T>): TProp<T>;
begin
  Result := Arith(Left.Node, Right.Node, aoModulus);
end;

class operator TProp<T>.IntDivide(const Left: TProp<T>; Right: T): TProp<T>;
begin
  Result := Arith(Left.Node, TLiteralExpression.Create(TValue.From<T>(Right)), aoIntDivide);
end;

class operator TProp<T>.IntDivide(const Left, Right: TProp<T>): TProp<T>;
begin
  Result := Arith(Left.Node, Right.Node, aoIntDivide);
end;

class operator TProp<T>.Equal(const Left, Right: TProp<T>): TFluentExpression;
begin
  Result := TFluentExpression.From(TBinaryExpression.Create(Left.Node, Right.Node, boEqual));
end;

class operator TProp<T>.NotEqual(const Left, Right: TProp<T>): TFluentExpression;
begin
  Result := TFluentExpression.From(TBinaryExpression.Create(Left.Node, Right.Node, boNotEqual));
end;

class operator TProp<T>.GreaterThan(const Left, Right: TProp<T>): TFluentExpression;
begin
  Result := TFluentExpression.From(TBinaryExpression.Create(Left.Node, Right.Node, boGreaterThan));
end;

class operator TProp<T>.GreaterThanOrEqual(const Left, Right: TProp<T>): TFluentExpression;
begin
  Result := TFluentExpression.From(TBinaryExpression.Create(Left.Node, Right.Node, boGreaterThanOrEqual));
end;

class operator TProp<T>.LessThan(const Left, Right: TProp<T>): TFluentExpression;
begin
  Result := TFluentExpression.From(TBinaryExpression.Create(Left.Node, Right.Node, boLessThan));
end;

class operator TProp<T>.LessThanOrEqual(const Left, Right: TProp<T>): TFluentExpression;
begin
  Result := TFluentExpression.From(TBinaryExpression.Create(Left.Node, Right.Node, boLessThanOrEqual));
end;

function TProp<T>.ToUpper: TProp<string>;
begin
  Result := TProp<string>.FromExpression(Fn(fkUpper));
end;

function TProp<T>.ToLower: TProp<string>;
begin
  Result := TProp<string>.FromExpression(Fn(fkLower));
end;

function TProp<T>.Trim: TProp<string>;
begin
  Result := TProp<string>.FromExpression(Fn(fkTrim));
end;

function TProp<T>.Len: TProp<Integer>;
begin
  Result := TProp<Integer>.FromExpression(Fn(fkLength));
end;

function TProp<T>.Substring(AStartIndex, ALength: Integer): TProp<string>;
begin
  Result := TProp<string>.FromExpression(Fn(fkSubstring, AStartIndex, ALength));
end;

function TProp<T>.Concat(const AValue: string): TProp<string>;
begin
  Result := TProp<string>.FromExpression(TFunctionExpression.Create(fkConcat,
    Node, [TLiteralExpression.Create(TValue.From<string>(AValue))]));
end;

function TProp<T>.Concat(const AOther: TProp<string>): TProp<string>;
begin
  Result := TProp<string>.FromExpression(TFunctionExpression.Create(fkConcat,
    Node, [AOther.Node]));
end;

function TProp<T>.Replace(const AOld, ANew: string): TProp<string>;
begin
  Result := TProp<string>.FromExpression(TFunctionExpression.Create(fkReplace,
    Node, [TLiteralExpression.Create(TValue.From<string>(AOld)),
           TLiteralExpression.Create(TValue.From<string>(ANew))]));
end;

function TProp<T>.Year: TProp<Integer>;
begin
  Result := TProp<Integer>.FromExpression(Fn(fkYear));
end;

function TProp<T>.Month: TProp<Integer>;
begin
  Result := TProp<Integer>.FromExpression(Fn(fkMonth));
end;

function TProp<T>.Day: TProp<Integer>;
begin
  Result := TProp<Integer>.FromExpression(Fn(fkDay));
end;

function TProp<T>.Hour: TProp<Integer>;
begin
  Result := TProp<Integer>.FromExpression(Fn(fkHour));
end;

function TProp<T>.Minute: TProp<Integer>;
begin
  Result := TProp<Integer>.FromExpression(Fn(fkMinute));
end;

function TProp<T>.Date: TProp<TDate>;
begin
  Result := TProp<TDate>.FromExpression(Fn(fkDate));
end;

function TProp<T>.AddDays(ADays: Integer): TProp<T>;
begin
  Result := TProp<T>.FromExpression(Fn(fkAddDays, ADays));
end;

function TProp<T>.Abs: TProp<T>;
begin
  Result := TProp<T>.FromExpression(Fn(fkAbs));
end;

function TProp<T>.Round(ADigits: Integer): TProp<T>;
begin
  Result := TProp<T>.FromExpression(Fn(fkRound, ADigits));
end;

function TProp<T>.Coalesce<TResult>(const ADefault: TResult): TProp<TResult>;
begin
  Result := TProp<TResult>.FromExpression(TFunctionExpression.Create(fkCoalesce,
    Node, [TLiteralExpression.Create(TValue.From<TResult>(ADefault))]));
end;

function TProp<T>.Asc: IOrderBy;
begin
  Result := TPropExpression.Create(FInfo.Name).Asc;
end;

function TProp<T>.Desc: IOrderBy;
begin
  Result := TPropExpression.Create(FInfo.Name).Desc;
end;

{ TEntityType<T> }

class constructor TEntityType<T>.Create;
begin
  EntityTypeInfo := TypeInfo(T);
  // Optional: Auto-discover properties via RTTI if not manually defined by scaffold
end;

class function TEntityType<T>.New: IEntityBuilder<T>;
begin
  Result := TEntityBuilder<T>.Create;
end;

class function TEntityType<T>.Construct(const AInit: TProc<IEntityBuilder<T>>): T;
var
  Builder: IEntityBuilder<T>;
begin
  Builder := New;
  if Assigned(AInit) then
    AInit(Builder);
  Result := Builder.Build;
end;

{ TEntityBuilder<T> }

constructor TEntityBuilder<T>.Create;
var
  RType: TRttiType;
  Method: TRttiMethod;
begin
  inherited Create;
  RType := TReflection.Context.GetType(TypeInfo(T));
  if (RType <> nil) and (RType is TRttiInstanceType) then
  begin
    Method := TRttiInstanceType(RType).GetMethod('Create');
    if Method <> nil then
      FEntity := Method.Invoke(TRttiInstanceType(RType).MetaclassType, []).AsType<T>
    else
      FEntity := Default(T);
  end;
end;

destructor TEntityBuilder<T>.Destroy;
begin
  // If Build was NOT called, we must clean up the entity we created
  if FEntity <> nil then
    TObject(FEntity).Free;
  inherited;
end;

function TEntityBuilder<T>.Build: T;
begin
  Result := FEntity;
  FEntity := nil; // Ownership transferred to caller
end;

function TEntityBuilder<T>.Prop(const AInfo: TPropertyInfo;
  const AValue: TValue): IEntityBuilder<T>;
begin
  if (FEntity <> nil) and (AInfo <> nil) then
    AInfo.SetValue(FEntity, AValue);
  Result := Self;
end;

function TEntityBuilder<T>.Prop(const AProp: TProp<string>; const AValue: string): IEntityBuilder<T>;
begin
  Result := Prop(AProp.Info, TValue.From<string>(AValue));
end;

function TEntityBuilder<T>.Prop(const AProp: TProp<Integer>; const AValue: Integer): IEntityBuilder<T>;
begin
  Result := Prop(AProp.Info, TValue.From<Integer>(AValue));
end;

function TEntityBuilder<T>.Prop(const AProp: TProp<Double>; const AValue: Double): IEntityBuilder<T>;
begin
  Result := Prop(AProp.Info, TValue.From<Double>(AValue));
end;

function TEntityBuilder<T>.Prop(const AProp: TProp<Boolean>; const AValue: Boolean): IEntityBuilder<T>;
begin
  Result := Prop(AProp.Info, TValue.From<Boolean>(AValue));
end;

function TEntityBuilder<T>.Prop(const AProp: TProp<TDateTime>; const AValue: TDateTime): IEntityBuilder<T>;
begin
  Result := Prop(AProp.Info, TValue.From<TDateTime>(AValue));
end;


end.
