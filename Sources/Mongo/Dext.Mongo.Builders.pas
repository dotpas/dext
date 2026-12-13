{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2025 Cesar Romero & Dext Contributors             }
{                                                                           }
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
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-12-12                                                      }
{                                                                           }
{  S81 — ORM-style Mongo DSL (BooleanExpression / Prop.Asc) + fluent Find.  }
{                                                                           }
{***************************************************************************}
unit Dext.Mongo.Builders;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.Rtti,
  System.TypInfo,
  System.JSON,
  Dext.Collections,
  Dext.Core.SmartTypes,
  Dext.Specifications.Interfaces,
  Dext.Specifications.Types,
  Dext.Mongo.Attributes,
  Dext.Mongo.Client;

type
  /// <summary>Typed predicate for Mongo filters (LINQ-like Smart Properties).</summary>
  TMongoPredicate<T: class> = reference to function(Doc: T): BooleanExpression;

  /// <summary>Immutable filter definition (renders to Mongo filter JSON).</summary>
  TMongoFilterDefinition = record
  private
    FJson: string;
  public
    /// <summary>Empty filter (<c>{}</c>).</summary>
    class function Empty: TMongoFilterDefinition; static;
    /// <summary>Wraps raw filter JSON.</summary>
    class function FromJson(const AJson: string): TMongoFilterDefinition; static;
    /// <summary>Renders an expression tree to a filter definition.</summary>
    class function FromExpression(const AExpression: IExpression): TMongoFilterDefinition; static;
    /// <summary>Logical <c>$and</c> with another filter.</summary>
    function AndAlso(const AOther: TMongoFilterDefinition): TMongoFilterDefinition;
    /// <summary>Logical <c>$or</c> with another filter.</summary>
    function OrElse(const AOther: TMongoFilterDefinition): TMongoFilterDefinition;
    /// <summary>Materializes the filter JSON string.</summary>
    function Render: string;
    /// <summary>Underlying JSON text.</summary>
    property Json: string read FJson;
  end;

  /// <summary>Projection definition (<c>{"field":1}</c> style).</summary>
  TMongoProjectionDefinition = record
  private
    FJson: string;
  public
    /// <summary>Empty projection.</summary>
    class function Empty: TMongoProjectionDefinition; static;
    /// <summary>Wraps raw projection JSON.</summary>
    class function FromJson(const AJson: string): TMongoProjectionDefinition; static;
    /// <summary>Materializes the projection JSON string.</summary>
    function Render: string;
    /// <summary>Underlying JSON text.</summary>
    property Json: string read FJson;
  end;

  /// <summary>Sort definition (<c>{"field":1|-1}</c>).</summary>
  TMongoSortDefinition = record
  private
    FJson: string;
  public
    /// <summary>Empty sort.</summary>
    class function Empty: TMongoSortDefinition; static;
    /// <summary>Wraps raw sort JSON.</summary>
    class function FromJson(const AJson: string): TMongoSortDefinition; static;
    /// <summary>Materializes the sort JSON string.</summary>
    function Render: string;
    /// <summary>Underlying JSON text.</summary>
    property Json: string read FJson;
  end;

  /// <summary>Update definition (prefers <c>$set</c>; stores also accept flat patches).</summary>
  TMongoUpdateDefinition = record
  private
    FJson: string;
  public
    /// <summary>Empty update.</summary>
    class function Empty: TMongoUpdateDefinition; static;
    /// <summary>Wraps raw update JSON.</summary>
    class function FromJson(const AJson: string): TMongoUpdateDefinition; static;
    /// <summary>Materializes the update JSON string.</summary>
    function Render: string;
    /// <summary>Underlying JSON text.</summary>
    property Json: string read FJson;
  end;

  /// <summary>Renders expression trees to Mongo filter JSON.</summary>
  TMongoExpressionRenderer = class
  public
    /// <summary>Converts an <see cref="IExpression"/> to Mongo filter JSON.</summary>
    class function ToFilterJson(const AExpression: IExpression): string; static;
  end;

  /// <summary>Resolves POCO property names to BSON element names.</summary>
  TMongoElementNames = class
  public
    /// <summary>Maps a property name through <c>[BsonElement]</c> / <c>[BsonId]</c>.</summary>
    class function Resolve(ATypeInfo: PTypeInfo; const APropertyName: string): string; overload; static;
    /// <summary>Maps a Prop info to its BSON element name.</summary>
    class function Resolve(ATypeInfo: PTypeInfo; const AProp: IPropInfo): string; overload; static;
  end;

  /// <summary>Shared helpers for Builders (must be interface-visible for generics).</summary>
  TMongoBuilderHelpers = class
  public
    /// <summary>BSON field name for a Prop (falls back to column name).</summary>
    class function FieldNameOf(const AProp: IPropInfo): string; static;
    /// <summary>Builds <c>{"field": value}</c> equality JSON.</summary>
    class function FieldEqJson(const AField: string; const AValue: TValue): string; static;
    /// <summary>Builds <c>{"field":{"$op":value}}</c> JSON.</summary>
    class function FieldOpJson(const AField, AOp: string; const AValue: TValue): string; static;
    /// <summary>Shallow-merges two JSON object strings.</summary>
    class function CombineJsonObjects(const ALeft, ARight: string): string; static;
    /// <summary>Wraps two filters in <c>$and</c>.</summary>
    class function AndFilterJson(const ALeft, ARight: string): string; static;
    /// <summary>Wraps two filters in <c>$or</c>.</summary>
    class function OrFilterJson(const ALeft, ARight: string): string; static;
    /// <summary>Converts a <see cref="TValue"/> to a JSON node (caller owns).</summary>
    class function ValueToJsonValue(const AValue: TValue): TJSONValue; static;
  end;

  /// <summary>Internal BSON-aware prototype cache (avoids E2506 for generics).</summary>
  TMongoPrototypeCache = class
  public
    /// <summary>Returns a cached BSON-aware prototype instance for <paramref name="ATypeInfo"/>.</summary>
    class function GetOrCreate(ATypeInfo: PTypeInfo): TObject; static;
  end;

  /// <summary>
  ///   BSON-aware <c>Prototype.Entity&lt;T&gt;</c> for Mongo POCOs (maps
  ///   <c>[BsonElement]</c> / <c>[BsonId]</c> into Prop column names).
  /// </summary>
  TMongoPrototype = class
  public
    /// <summary>Shared prototype entity for Smart Property filter expressions.</summary>
    class function Entity<T: class>: T; static;
  end;

  /// <summary>Non-generic filter helpers (field name / Prop / expression).</summary>
  TMongoFilter = class
  public
    /// <summary>Empty filter definition.</summary>
    class function Empty: TMongoFilterDefinition; static;
    /// <summary>Equality on a BSON field name.</summary>
    class function Eq(const AField: string; const AValue: TValue): TMongoFilterDefinition; overload; static;
    /// <summary>Equality on a Smart Property.</summary>
    class function Eq(const AProp: IPropInfo; const AValue: TValue): TMongoFilterDefinition; overload; static;
    /// <summary><c>$ne</c> on a BSON field name.</summary>
    class function Ne(const AField: string; const AValue: TValue): TMongoFilterDefinition; overload; static;
    /// <summary><c>$ne</c> on a Smart Property.</summary>
    class function Ne(const AProp: IPropInfo; const AValue: TValue): TMongoFilterDefinition; overload; static;
    /// <summary><c>$gt</c> on a BSON field name.</summary>
    class function Gt(const AField: string; const AValue: TValue): TMongoFilterDefinition; overload; static;
    /// <summary><c>$gt</c> on a Smart Property.</summary>
    class function Gt(const AProp: IPropInfo; const AValue: TValue): TMongoFilterDefinition; overload; static;
    /// <summary><c>$gte</c> on a BSON field name.</summary>
    class function Gte(const AField: string; const AValue: TValue): TMongoFilterDefinition; overload; static;
    /// <summary><c>$gte</c> on a Smart Property.</summary>
    class function Gte(const AProp: IPropInfo; const AValue: TValue): TMongoFilterDefinition; overload; static;
    /// <summary><c>$lt</c> on a BSON field name.</summary>
    class function Lt(const AField: string; const AValue: TValue): TMongoFilterDefinition; overload; static;
    /// <summary><c>$lt</c> on a Smart Property.</summary>
    class function Lt(const AProp: IPropInfo; const AValue: TValue): TMongoFilterDefinition; overload; static;
    /// <summary><c>$lte</c> on a BSON field name.</summary>
    class function Lte(const AField: string; const AValue: TValue): TMongoFilterDefinition; overload; static;
    /// <summary><c>$lte</c> on a Smart Property.</summary>
    class function Lte(const AProp: IPropInfo; const AValue: TValue): TMongoFilterDefinition; overload; static;
    /// <summary>Combines filters with <c>$and</c>.</summary>
    class function AndAlso(const ALeft, ARight: TMongoFilterDefinition): TMongoFilterDefinition; static;
    /// <summary>Combines filters with <c>$or</c>.</summary>
    class function OrElse(const ALeft, ARight: TMongoFilterDefinition): TMongoFilterDefinition; static;
    /// <summary>Builds a filter from an expression tree.</summary>
    class function Where(const AExpression: IExpression): TMongoFilterDefinition; overload; static;
    /// <summary>Builds a filter from a BooleanExpression (ORM DSL).</summary>
    class function Where(const AValue: BooleanExpression): TMongoFilterDefinition; overload; static;
  end;

  /// <summary>Typed filter builder (C# <c>Builders&lt;T&gt;.Filter</c>).</summary>
  TMongoFilterBuilder<T: class> = class
  public
    /// <summary>Empty filter.</summary>
    class function Empty: TMongoFilterDefinition; static;
    /// <summary>Builds a filter from a typed predicate over the prototype.</summary>
    class function Where(const APredicate: TMongoPredicate<T>): TMongoFilterDefinition; overload; static;
    /// <summary>Builds a filter from an expression tree.</summary>
    class function Where(const AExpression: IExpression): TMongoFilterDefinition; overload; static;
    /// <summary>Builds a filter from a BooleanExpression.</summary>
    class function Where(const AValue: BooleanExpression): TMongoFilterDefinition; overload; static;
    /// <summary>Equality on a Smart Property.</summary>
    class function Eq(const AProp: IPropInfo; const AValue: TValue): TMongoFilterDefinition; static;
    /// <summary>Equality on a raw BSON field.</summary>
    class function EqField(const AField: string; const AValue: TValue): TMongoFilterDefinition; static;
    /// <summary><c>$ne</c> on a Smart Property.</summary>
    class function Ne(const AProp: IPropInfo; const AValue: TValue): TMongoFilterDefinition; static;
    /// <summary><c>$gt</c> on a Smart Property.</summary>
    class function Gt(const AProp: IPropInfo; const AValue: TValue): TMongoFilterDefinition; static;
    /// <summary><c>$gte</c> on a Smart Property.</summary>
    class function Gte(const AProp: IPropInfo; const AValue: TValue): TMongoFilterDefinition; static;
    /// <summary><c>$lt</c> on a Smart Property.</summary>
    class function Lt(const AProp: IPropInfo; const AValue: TValue): TMongoFilterDefinition; static;
    /// <summary><c>$lte</c> on a Smart Property.</summary>
    class function Lte(const AProp: IPropInfo; const AValue: TValue): TMongoFilterDefinition; static;
    /// <summary>Combines filters with <c>$and</c>.</summary>
    class function AndAlso(const ALeft, ARight: TMongoFilterDefinition): TMongoFilterDefinition; static;
    /// <summary>Combines filters with <c>$or</c>.</summary>
    class function OrElse(const ALeft, ARight: TMongoFilterDefinition): TMongoFilterDefinition; static;
  end;

  /// <summary>Typed projection builder.</summary>
  TMongoProjectionBuilder<T: class> = class
  public
    /// <summary>Includes a Smart Property (<c>field:1</c>).</summary>
    class function Include(const AProp: IPropInfo): TMongoProjectionDefinition; static;
    /// <summary>Includes a raw BSON field.</summary>
    class function IncludeField(const AField: string): TMongoProjectionDefinition; static;
    /// <summary>Excludes a Smart Property (<c>field:0</c>).</summary>
    class function Exclude(const AProp: IPropInfo): TMongoProjectionDefinition; static;
    /// <summary>Excludes a raw BSON field.</summary>
    class function ExcludeField(const AField: string): TMongoProjectionDefinition; static;
    /// <summary>Merges two projections.</summary>
    class function Combine(const ALeft, ARight: TMongoProjectionDefinition): TMongoProjectionDefinition; static;
  end;

  /// <summary>Typed update builder (C# <c>Update.Set</c>).</summary>
  TMongoUpdateBuilder<T: class> = class
  public
    /// <summary><c>$set</c> on a Smart Property.</summary>
    class function &Set(const AProp: IPropInfo; const AValue: TValue): TMongoUpdateDefinition; static;
    /// <summary><c>$set</c> on a raw BSON field.</summary>
    class function SetField(const AField: string; const AValue: TValue): TMongoUpdateDefinition; static;
    /// <summary>Merges two update definitions.</summary>
    class function Combine(const ALeft, ARight: TMongoUpdateDefinition): TMongoUpdateDefinition; static;
  end;

  /// <summary>Typed sort builder.</summary>
  TMongoSortBuilder<T: class> = class
  public
    /// <summary>Ascending sort on a Smart Property.</summary>
    class function Ascending(const AProp: IPropInfo): TMongoSortDefinition; static;
    /// <summary>Ascending sort on a raw BSON field.</summary>
    class function AscendingField(const AField: string): TMongoSortDefinition; static;
    /// <summary>Descending sort on a Smart Property.</summary>
    class function Descending(const AProp: IPropInfo): TMongoSortDefinition; static;
    /// <summary>Descending sort on a raw BSON field.</summary>
    class function DescendingField(const AField: string): TMongoSortDefinition; static;
    /// <summary>Merges two sort definitions.</summary>
    class function Combine(const ALeft, ARight: TMongoSortDefinition): TMongoSortDefinition; static;
  end;

  /// <summary>
  ///   C# <c>Builders&lt;T&gt;</c> shortcuts. Nested statics map to
  ///   <c>TMongoFilterBuilder&lt;T&gt;</c> / Projection / Update / Sort builders.
  /// </summary>
  TMongoBuilders<T: class> = class
  public
    /// <summary>Shortcut for <see cref="TMongoFilterBuilder.Where"/>.</summary>
    class function FilterWhere(const APredicate: TMongoPredicate<T>): TMongoFilterDefinition; static;
    /// <summary>Shortcut for equality filter.</summary>
    class function FilterEq(const AProp: IPropInfo; const AValue: TValue): TMongoFilterDefinition; static;
    /// <summary>Shortcut for projection include.</summary>
    class function ProjectInclude(const AProp: IPropInfo): TMongoProjectionDefinition; static;
    /// <summary>Shortcut for <c>$set</c>.</summary>
    class function UpdateSet(const AProp: IPropInfo; const AValue: TValue): TMongoUpdateDefinition; static;
    /// <summary>Shortcut for ascending sort.</summary>
    class function SortAscending(const AProp: IPropInfo): TMongoSortDefinition; static;
    /// <summary>Shortcut for descending sort.</summary>
    class function SortDescending(const AProp: IPropInfo): TMongoSortDefinition; static;
  end;

  /// <summary>Fluent Find (filter → project → sort → limit) over a typed collection.</summary>
  TMongoFindFluent<T: class> = class
  private
    FInner: IMongoCollection;
    FFilter: TMongoFilterDefinition;
    FProjection: TMongoProjectionDefinition;
    FSort: TMongoSortDefinition;
    FSkip: Integer;
    FLimit: Integer;
    function BuildPipeline: string;
  public
    /// <summary>Starts a fluent find with the given filter.</summary>
    constructor Create(const AInner: IMongoCollection; const AFilter: TMongoFilterDefinition);
    /// <summary>Applies a projection definition.</summary>
    function Project(const AProjection: TMongoProjectionDefinition): TMongoFindFluent<T>; overload;
    /// <summary>Projects a single Smart Property.</summary>
    function Project(const AProp: IPropInfo): TMongoFindFluent<T>; overload;
    /// <summary>ORM style: <c>.Sort(d.Name.Asc)</c>.</summary>
    function Sort(const AOrder: IOrderBy): TMongoFindFluent<T>; overload;
    /// <summary>Applies a sort definition.</summary>
    function Sort(const ASort: TMongoSortDefinition): TMongoFindFluent<T>; overload;
    /// <summary>Skips the first <paramref name="ASkip"/> matches.</summary>
    function Skip(ASkip: Integer): TMongoFindFluent<T>;
    /// <summary>Limits the result set size.</summary>
    function Limit(ALimit: Integer): TMongoFindFluent<T>;
    /// <summary>Materializes matching POCOs.</summary>
    function ToList: IList<T>;
    /// <summary>Returns the first match or nil.</summary>
    function FirstOrDefault: T;
    /// <summary>Counts documents matching the current filter.</summary>
    function CountDocuments: Integer;
  end;

  /// <summary>
  ///   Typed collection — ORM DSL like DbSet:
  ///   <c>Col.Find((d.Sku = 'W-1') and (d.Qty &gt; 1)).Sort(d.Name.Asc).ToList</c>.
  /// </summary>
  TMongoCollectionFluent<T: class> = class(TMongoCollectionOf<T>)
  public
    /// <summary>Builds a filter definition (ORM <c>Where</c>).</summary>
    function Where(const AValue: BooleanExpression): TMongoFilterDefinition; overload;
    /// <summary>Builds a filter from an expression tree.</summary>
    function Where(const AExpression: IExpression): TMongoFilterDefinition; overload;
    /// <summary>Builds a filter from a fluent expression.</summary>
    function Where(const AExpression: TFluentExpression): TMongoFilterDefinition; overload;
    /// <summary>ORM style: <c>Find((d.Sku = 'W-1') and (d.Qty &gt; 1))</c>.</summary>
    function Find(const AValue: BooleanExpression): TMongoFindFluent<T>; overload;
    /// <summary>Starts a fluent find from an expression tree.</summary>
    function Find(const AExpression: IExpression): TMongoFindFluent<T>; overload;
    /// <summary>Starts a fluent find from a fluent expression.</summary>
    function Find(const AExpression: TFluentExpression): TMongoFindFluent<T>; overload;
    /// <summary>Starts a fluent find from a filter definition.</summary>
    function Find(const AFilter: TMongoFilterDefinition): TMongoFindFluent<T>; overload;
    /// <summary>Updates one document matching a BooleanExpression.</summary>
    function UpdateOne(const AValue: BooleanExpression;
      const AUpdate: TMongoUpdateDefinition): Integer; overload;
    /// <summary>Updates one document matching a filter definition.</summary>
    function UpdateOne(const AFilter: TMongoFilterDefinition;
      const AUpdate: TMongoUpdateDefinition): Integer; overload;
    /// <summary>Deletes one document matching a BooleanExpression.</summary>
    function DeleteOne(const AValue: BooleanExpression): Integer; overload;
    /// <summary>Deletes one document matching a filter definition.</summary>
    function DeleteOne(const AFilter: TMongoFilterDefinition): Integer; overload;
    /// <summary>Deletes all documents matching a BooleanExpression.</summary>
    function DeleteMany(const AValue: BooleanExpression): Integer; overload;
    /// <summary>Deletes all documents matching a filter definition.</summary>
    function DeleteMany(const AFilter: TMongoFilterDefinition): Integer; overload;
    /// <summary>Counts documents matching a BooleanExpression.</summary>
    function CountDocuments(const AValue: BooleanExpression): Integer; overload;
    /// <summary>Counts documents matching a filter definition.</summary>
    function CountDocuments(const AFilter: TMongoFilterDefinition): Integer; overload;
  end;

implementation

uses
  Dext.Collections.Dict,
  Dext.Core.Reflection,
  Dext.Mongo.Filter;

var
  GMongoPrototypeCache: IDictionary<PTypeInfo, TObject>;

procedure FreeMongoPrototypeCache;
begin
  GMongoPrototypeCache := nil;
end;

class function TMongoBuilderHelpers.ValueToJsonValue(const AValue: TValue): TJSONValue;
begin
  if AValue.IsEmpty then
    Exit(TJSONNull.Create);
  case AValue.Kind of
    tkInteger, tkInt64:
      Result := TJSONNumber.Create(AValue.AsInt64);
    tkFloat:
      if (AValue.TypeInfo = TypeInfo(TDateTime)) or (AValue.TypeInfo = TypeInfo(TDate)) or
         (AValue.TypeInfo = TypeInfo(TTime)) then
        Result := TJSONString.Create(DateTimeToStr(AValue.AsExtended))
      else
        Result := TJSONNumber.Create(AValue.AsExtended);
    tkEnumeration:
      if AValue.TypeInfo = TypeInfo(Boolean) then
      begin
        if AValue.AsBoolean then
          Result := TJSONTrue.Create
        else
          Result := TJSONFalse.Create;
      end
      else
        Result := TJSONString.Create(AValue.ToString);
    tkString, tkLString, tkWString, tkUString, tkChar, tkWChar:
      Result := TJSONString.Create(AValue.AsString);
  else
    Result := TJSONString.Create(AValue.ToString);
  end;
end;

class function TMongoBuilderHelpers.FieldNameOf(const AProp: IPropInfo): string;
begin
  if AProp = nil then
    Exit('');
  if AProp.ColumnName <> '' then
    Result := AProp.ColumnName
  else
    Result := AProp.PropertyName;
end;

class function TMongoBuilderHelpers.FieldOpJson(const AField, AOp: string; const AValue: TValue): string;
var
  Root, OpObj: TJSONObject;
begin
  Root := TJSONObject.Create;
  OpObj := TJSONObject.Create;
  try
    OpObj.AddPair(AOp, TMongoBuilderHelpers.ValueToJsonValue(AValue));
    Root.AddPair(AField, OpObj);
    OpObj := nil;
    Result := Root.ToJSON;
  finally
    OpObj.Free;
    Root.Free;
  end;
end;

class function TMongoBuilderHelpers.FieldEqJson(const AField: string; const AValue: TValue): string;
var
  Root: TJSONObject;
begin
  Root := TJSONObject.Create;
  try
    Root.AddPair(AField, TMongoBuilderHelpers.ValueToJsonValue(AValue));
    Result := Root.ToJSON;
  finally
    Root.Free;
  end;
end;

class function TMongoBuilderHelpers.CombineJsonObjects(const ALeft, ARight: string): string;
var
  L, R: TJSONObject;
  Pair: TJSONPair;
begin
  L := TJSONObject.ParseJSONValue(ALeft) as TJSONObject;
  R := TJSONObject.ParseJSONValue(ARight) as TJSONObject;
  if (L = nil) and (R = nil) then
    Exit('{}');
  if L = nil then
  begin
    Result := ARight;
    R.Free;
    Exit;
  end;
  if R = nil then
  begin
    Result := ALeft;
    L.Free;
    Exit;
  end;
  try
    for Pair in R do
      L.AddPair(Pair.JsonString.Value, Pair.JsonValue.Clone as TJSONValue);
    Result := L.ToJSON;
  finally
    L.Free;
    R.Free;
  end;
end;

class function TMongoBuilderHelpers.AndFilterJson(const ALeft, ARight: string): string;
var
  Root: TJSONObject;
  Arr: TJSONArray;
  L, R: TJSONValue;
begin
  if (ALeft = '') or (ALeft = '{}') then
    Exit(ARight);
  if (ARight = '') or (ARight = '{}') then
    Exit(ALeft);
  L := TJSONObject.ParseJSONValue(ALeft);
  R := TJSONObject.ParseJSONValue(ARight);
  Root := TJSONObject.Create;
  Arr := TJSONArray.Create;
  try
    if L <> nil then
      Arr.AddElement(L)
    else
      L.Free;
    if R <> nil then
      Arr.AddElement(R)
    else
      R.Free;
    Root.AddPair('$and', Arr);
    Arr := nil;
    Result := Root.ToJSON;
  finally
    Arr.Free;
    Root.Free;
  end;
end;

class function TMongoBuilderHelpers.OrFilterJson(const ALeft, ARight: string): string;
var
  Root: TJSONObject;
  Arr: TJSONArray;
  L, R: TJSONValue;
begin
  L := TJSONObject.ParseJSONValue(ALeft);
  R := TJSONObject.ParseJSONValue(ARight);
  Root := TJSONObject.Create;
  Arr := TJSONArray.Create;
  try
    if L <> nil then
      Arr.AddElement(L)
    else
      L.Free;
    if R <> nil then
      Arr.AddElement(R)
    else
      R.Free;
    Root.AddPair('$or', Arr);
    Arr := nil;
    Result := Root.ToJSON;
  finally
    Arr.Free;
    Root.Free;
  end;
end;

function RenderExpression(const AExpression: IExpression): TJSONValue;
var
  Bin: TBinaryExpression;
  Log: TLogicalExpression;
  Un: TUnaryExpression;
  Lit: TLiteralExpression;
  ConstExpr: TConstantExpression;
  FieldName: string;
  OpObj, Root: TJSONObject;
  Arr: TJSONArray;
  OpName: string;
  Child: TJSONValue;
begin
  Result := nil;
  if AExpression = nil then
    Exit(TJSONObject.Create);

  if AExpression is TConstantExpression then
  begin
    ConstExpr := TConstantExpression(AExpression);
    if ConstExpr.Value then
      Exit(TJSONObject.Create);
    Root := TJSONObject.Create;
    Root.AddPair('_id', TJSONString.Create('__dext_mongo_never__'));
    Exit(Root);
  end;

  if AExpression is TLogicalExpression then
  begin
    Log := TLogicalExpression(AExpression);
    Arr := TJSONArray.Create;
    Child := RenderExpression(Log.Left);
    if Child <> nil then
      Arr.AddElement(Child);
    Child := RenderExpression(Log.Right);
    if Child <> nil then
      Arr.AddElement(Child);
    Root := TJSONObject.Create;
    if Log.LogicalOperator = loAnd then
      Root.AddPair('$and', Arr)
    else
      Root.AddPair('$or', Arr);
    Exit(Root);
  end;

  if AExpression is TUnaryExpression then
  begin
    Un := TUnaryExpression(AExpression);
    case Un.UnaryOperator of
      uoNot:
        begin
          Root := TJSONObject.Create;
          Child := RenderExpression(Un.Expression);
          if Child <> nil then
            Root.AddPair('$nor', TJSONArray.Create(Child))
          else
            Child.Free;
          Exit(Root);
        end;
      uoIsNull:
        begin
          FieldName := Un.PropertyName;
          if (FieldName = '') and (Un.Expression is TPropertyExpression) then
            FieldName := TPropertyExpression(Un.Expression).PropertyName;
          Root := TJSONObject.Create;
          Root.AddPair(FieldName, TJSONNull.Create);
          Exit(Root);
        end;
      uoIsNotNull:
        begin
          FieldName := Un.PropertyName;
          if (FieldName = '') and (Un.Expression is TPropertyExpression) then
            FieldName := TPropertyExpression(Un.Expression).PropertyName;
          Root := TJSONObject.Create;
          OpObj := TJSONObject.Create;
          OpObj.AddPair('$exists', TJSONTrue.Create);
          OpObj.AddPair('$ne', TJSONNull.Create);
          Root.AddPair(FieldName, OpObj);
          Exit(Root);
        end;
    end;
  end;

  if AExpression is TBinaryExpression then
  begin
    Bin := TBinaryExpression(AExpression);
    FieldName := '';
    if Bin.Left is TPropertyExpression then
      FieldName := TPropertyExpression(Bin.Left).PropertyName
    else if Bin.Right is TPropertyExpression then
      FieldName := TPropertyExpression(Bin.Right).PropertyName;

    if FieldName = '' then
      Exit(TJSONObject.Create);

    if Bin.Right is TLiteralExpression then
      Lit := TLiteralExpression(Bin.Right)
    else if Bin.Left is TLiteralExpression then
      Lit := TLiteralExpression(Bin.Left)
    else
      Lit := nil;

    case Bin.BinaryOperator of
      boEqual:
        if Lit <> nil then
        begin
          Root := TJSONObject.Create;
          Root.AddPair(FieldName, TMongoBuilderHelpers.ValueToJsonValue(Lit.Value));
          Exit(Root);
        end;
      boNotEqual:
        OpName := '$ne';
      boGreaterThan:
        OpName := '$gt';
      boGreaterThanOrEqual:
        OpName := '$gte';
      boLessThan:
        OpName := '$lt';
      boLessThanOrEqual:
        OpName := '$lte';
      boIn:
        OpName := '$in';
      boNotIn:
        OpName := '$nin';
    else
      OpName := '';
    end;

    if (OpName <> '') and (Lit <> nil) then
    begin
      Root := TJSONObject.Create;
      OpObj := TJSONObject.Create;
      OpObj.AddPair(OpName, TMongoBuilderHelpers.ValueToJsonValue(Lit.Value));
      Root.AddPair(FieldName, OpObj);
      Exit(Root);
    end;
  end;

  Result := TJSONObject.Create;
end;

{ TMongoFilterDefinition }

class function TMongoFilterDefinition.Empty: TMongoFilterDefinition;
begin
  Result.FJson := '{}';
end;

class function TMongoFilterDefinition.FromJson(const AJson: string): TMongoFilterDefinition;
begin
  if AJson = '' then
    Result.FJson := '{}'
  else
    Result.FJson := AJson;
end;

class function TMongoFilterDefinition.FromExpression(
  const AExpression: IExpression): TMongoFilterDefinition;
begin
  Result.FJson := TMongoExpressionRenderer.ToFilterJson(AExpression);
end;

function TMongoFilterDefinition.AndAlso(
  const AOther: TMongoFilterDefinition): TMongoFilterDefinition;
begin
  Result.FJson := TMongoBuilderHelpers.AndFilterJson(FJson, AOther.FJson);
end;

function TMongoFilterDefinition.OrElse(
  const AOther: TMongoFilterDefinition): TMongoFilterDefinition;
begin
  Result.FJson := TMongoBuilderHelpers.OrFilterJson(FJson, AOther.FJson);
end;

function TMongoFilterDefinition.Render: string;
begin
  Result := FJson;
  if Result = '' then
    Result := '{}';
end;

{ TMongoProjectionDefinition }

class function TMongoProjectionDefinition.Empty: TMongoProjectionDefinition;
begin
  Result.FJson := '{}';
end;

class function TMongoProjectionDefinition.FromJson(
  const AJson: string): TMongoProjectionDefinition;
begin
  if AJson = '' then
    Result.FJson := '{}'
  else
    Result.FJson := AJson;
end;

function TMongoProjectionDefinition.Render: string;
begin
  Result := FJson;
  if Result = '' then
    Result := '{}';
end;

{ TMongoSortDefinition }

class function TMongoSortDefinition.Empty: TMongoSortDefinition;
begin
  Result.FJson := '{}';
end;

class function TMongoSortDefinition.FromJson(const AJson: string): TMongoSortDefinition;
begin
  if AJson = '' then
    Result.FJson := '{}'
  else
    Result.FJson := AJson;
end;

function TMongoSortDefinition.Render: string;
begin
  Result := FJson;
  if Result = '' then
    Result := '{}';
end;

{ TMongoUpdateDefinition }

class function TMongoUpdateDefinition.Empty: TMongoUpdateDefinition;
begin
  Result.FJson := '{}';
end;

class function TMongoUpdateDefinition.FromJson(const AJson: string): TMongoUpdateDefinition;
begin
  if AJson = '' then
    Result.FJson := '{}'
  else
    Result.FJson := AJson;
end;

function TMongoUpdateDefinition.Render: string;
begin
  Result := FJson;
  if Result = '' then
    Result := '{}';
end;

{ TMongoExpressionRenderer }

class function TMongoExpressionRenderer.ToFilterJson(
  const AExpression: IExpression): string;
var
  Node: TJSONValue;
begin
  Node := RenderExpression(AExpression);
  try
    if Node = nil then
      Result := '{}'
    else
      Result := Node.ToJSON;
  finally
    Node.Free;
  end;
end;

{ TMongoElementNames }

class function TMongoElementNames.Resolve(ATypeInfo: PTypeInfo;
  const APropertyName: string): string;
var
  Typ: TRttiType;
  Prop: TRttiProperty;
  Attr: TCustomAttribute;
begin
  Result := APropertyName;
  if (ATypeInfo = nil) or (APropertyName = '') then
    Exit;
  Typ := TReflection.Context.GetType(ATypeInfo);
  if Typ = nil then
    Exit;
  for Prop in Typ.GetProperties do
  begin
    if not SameText(Prop.Name, APropertyName) then
      Continue;
    for Attr in Prop.GetAttributes do
    begin
      if Attr is BsonIdAttribute then
        Exit('_id');
      if Attr is BsonElementAttribute then
        Exit(BsonElementAttribute(Attr).Name);
    end;
    Exit(Prop.Name);
  end;
end;

class function TMongoElementNames.Resolve(ATypeInfo: PTypeInfo;
  const AProp: IPropInfo): string;
begin
  Result := TMongoBuilderHelpers.FieldNameOf(AProp);
  if Result = '' then
    Exit;
  if ATypeInfo <> nil then
    Result := Resolve(ATypeInfo, Result);
end;

{ TMongoPrototypeCache }

function CreateMongoPrototype(ATypeInfo: PTypeInfo): TObject;
var
  Typ: TRttiType;
  Fld: TRttiField;
  Meta, Inner: TTypeMetadata;
  Offset: Integer;
  PropName, ElementName: string;
  Info: IPropInfo;
  Prop: TRttiProperty;
  Attr: TCustomAttribute;
begin
  Result := Prototype.CreateDefault(ATypeInfo);
  Typ := TReflection.Context.GetType(ATypeInfo);
  if Typ = nil then
    Exit;

  for Fld in Typ.GetFields do
  begin
    if Fld.FieldType = nil then
      Continue;
    Meta := TReflection.GetMetadata(Fld.FieldType.Handle);
    if not (Meta.IsSmartProp or Meta.IsNullable) or Meta.IsLazy then
      Continue;

    Offset := -1;
    if (Meta.InnerType <> nil) and string(Meta.InnerType.Name).Contains('Nullable') then
    begin
      if Meta.ValueField <> nil then
      begin
        Inner := TReflection.GetMetadata(Meta.InnerType);
        if (Inner.HasValueField <> nil) and
           (Inner.HasValueField.FieldType.TypeKind = tkInterface) then
          Offset := Fld.Offset + Meta.ValueField.Offset + Inner.HasValueField.Offset;
      end;
    end
    else if (Meta.HasValueField <> nil) and
            (Meta.HasValueField.FieldType.TypeKind = tkInterface) then
      Offset := Fld.Offset + Meta.HasValueField.Offset;
    if Offset < 0 then
      Continue;

    PropName := TReflection.NormalizeFieldName(Fld.Name);
    ElementName := PropName;
    Prop := Typ.GetProperty(PropName);
    if Prop <> nil then
      for Attr in Prop.GetAttributes do
      begin
        if Attr is BsonIdAttribute then
          ElementName := '_id'
        else if Attr is BsonElementAttribute then
          ElementName := BsonElementAttribute(Attr).Name;
      end;

    Info := IPropInfo(IInterface(PPointer(NativeInt(Result) + Offset)^));
    if Info <> nil then
      Info._Release;
    Info := TPropInfo.Create(ElementName, PropName);
    Info._AddRef;
    PPointer(NativeInt(Result) + Offset)^ := Pointer(Info);
  end;
end;

class function TMongoPrototypeCache.GetOrCreate(ATypeInfo: PTypeInfo): TObject;
begin
  if GMongoPrototypeCache.TryGetValue(ATypeInfo, Result) then
    Exit;
  Result := CreateMongoPrototype(ATypeInfo);
  GMongoPrototypeCache.Add(ATypeInfo, Result);
end;

class function TMongoPrototype.Entity<T>: T;
var
  Obj: TObject;
begin
  Obj := TMongoPrototypeCache.GetOrCreate(TypeInfo(T));
  Result := T(Pointer(@Obj)^);
end;

{ TMongoFilter }

class function TMongoFilter.Empty: TMongoFilterDefinition;
begin
  Result := TMongoFilterDefinition.Empty;
end;

class function TMongoFilter.Eq(const AField: string;
  const AValue: TValue): TMongoFilterDefinition;
begin
  Result := TMongoFilterDefinition.FromJson(TMongoBuilderHelpers.FieldEqJson(AField, AValue));
end;

class function TMongoFilter.Eq(const AProp: IPropInfo;
  const AValue: TValue): TMongoFilterDefinition;
begin
  Result := Eq(TMongoBuilderHelpers.FieldNameOf(AProp), AValue);
end;

class function TMongoFilter.Ne(const AField: string;
  const AValue: TValue): TMongoFilterDefinition;
begin
  Result := TMongoFilterDefinition.FromJson(TMongoBuilderHelpers.FieldOpJson(AField, '$ne', AValue));
end;

class function TMongoFilter.Ne(const AProp: IPropInfo;
  const AValue: TValue): TMongoFilterDefinition;
begin
  Result := Ne(TMongoBuilderHelpers.FieldNameOf(AProp), AValue);
end;

class function TMongoFilter.Gt(const AField: string;
  const AValue: TValue): TMongoFilterDefinition;
begin
  Result := TMongoFilterDefinition.FromJson(TMongoBuilderHelpers.FieldOpJson(AField, '$gt', AValue));
end;

class function TMongoFilter.Gt(const AProp: IPropInfo;
  const AValue: TValue): TMongoFilterDefinition;
begin
  Result := Gt(TMongoBuilderHelpers.FieldNameOf(AProp), AValue);
end;

class function TMongoFilter.Gte(const AField: string;
  const AValue: TValue): TMongoFilterDefinition;
begin
  Result := TMongoFilterDefinition.FromJson(TMongoBuilderHelpers.FieldOpJson(AField, '$gte', AValue));
end;

class function TMongoFilter.Gte(const AProp: IPropInfo;
  const AValue: TValue): TMongoFilterDefinition;
begin
  Result := Gte(TMongoBuilderHelpers.FieldNameOf(AProp), AValue);
end;

class function TMongoFilter.Lt(const AField: string;
  const AValue: TValue): TMongoFilterDefinition;
begin
  Result := TMongoFilterDefinition.FromJson(TMongoBuilderHelpers.FieldOpJson(AField, '$lt', AValue));
end;

class function TMongoFilter.Lt(const AProp: IPropInfo;
  const AValue: TValue): TMongoFilterDefinition;
begin
  Result := Lt(TMongoBuilderHelpers.FieldNameOf(AProp), AValue);
end;

class function TMongoFilter.Lte(const AField: string;
  const AValue: TValue): TMongoFilterDefinition;
begin
  Result := TMongoFilterDefinition.FromJson(TMongoBuilderHelpers.FieldOpJson(AField, '$lte', AValue));
end;

class function TMongoFilter.Lte(const AProp: IPropInfo;
  const AValue: TValue): TMongoFilterDefinition;
begin
  Result := Lte(TMongoBuilderHelpers.FieldNameOf(AProp), AValue);
end;

class function TMongoFilter.AndAlso(const ALeft,
  ARight: TMongoFilterDefinition): TMongoFilterDefinition;
begin
  Result := ALeft.AndAlso(ARight);
end;

class function TMongoFilter.OrElse(const ALeft,
  ARight: TMongoFilterDefinition): TMongoFilterDefinition;
begin
  Result := ALeft.OrElse(ARight);
end;

class function TMongoFilter.Where(
  const AExpression: IExpression): TMongoFilterDefinition;
begin
  Result := TMongoFilterDefinition.FromExpression(AExpression);
end;

class function TMongoFilter.Where(
  const AValue: BooleanExpression): TMongoFilterDefinition;
begin
  Result := Where(AValue.Expression);
end;

{ TMongoFilterBuilder<T> }

class function TMongoFilterBuilder<T>.Empty: TMongoFilterDefinition;
begin
  Result := TMongoFilter.Empty;
end;

class function TMongoFilterBuilder<T>.Where(
  const APredicate: TMongoPredicate<T>): TMongoFilterDefinition;
var
  Expr: BooleanExpression;
begin
  Expr := APredicate(TMongoPrototype.Entity<T>);
  Result := TMongoFilter.Where(Expr);
end;

class function TMongoFilterBuilder<T>.Where(
  const AExpression: IExpression): TMongoFilterDefinition;
begin
  Result := TMongoFilter.Where(AExpression);
end;

class function TMongoFilterBuilder<T>.Where(
  const AValue: BooleanExpression): TMongoFilterDefinition;
begin
  Result := TMongoFilter.Where(AValue);
end;

class function TMongoFilterBuilder<T>.Eq(const AProp: IPropInfo;
  const AValue: TValue): TMongoFilterDefinition;
begin
  Result := TMongoFilter.Eq(TMongoBuilderHelpers.FieldNameOf(AProp), AValue);
end;

class function TMongoFilterBuilder<T>.EqField(const AField: string;
  const AValue: TValue): TMongoFilterDefinition;
begin
  Result := TMongoFilter.Eq(TMongoElementNames.Resolve(TypeInfo(T), AField), AValue);
end;

class function TMongoFilterBuilder<T>.Ne(const AProp: IPropInfo;
  const AValue: TValue): TMongoFilterDefinition;
begin
  Result := TMongoFilter.Ne(TMongoBuilderHelpers.FieldNameOf(AProp), AValue);
end;

class function TMongoFilterBuilder<T>.Gt(const AProp: IPropInfo;
  const AValue: TValue): TMongoFilterDefinition;
begin
  Result := TMongoFilter.Gt(TMongoBuilderHelpers.FieldNameOf(AProp), AValue);
end;

class function TMongoFilterBuilder<T>.Gte(const AProp: IPropInfo;
  const AValue: TValue): TMongoFilterDefinition;
begin
  Result := TMongoFilter.Gte(TMongoBuilderHelpers.FieldNameOf(AProp), AValue);
end;

class function TMongoFilterBuilder<T>.Lt(const AProp: IPropInfo;
  const AValue: TValue): TMongoFilterDefinition;
begin
  Result := TMongoFilter.Lt(TMongoBuilderHelpers.FieldNameOf(AProp), AValue);
end;

class function TMongoFilterBuilder<T>.Lte(const AProp: IPropInfo;
  const AValue: TValue): TMongoFilterDefinition;
begin
  Result := TMongoFilter.Lte(TMongoBuilderHelpers.FieldNameOf(AProp), AValue);
end;

class function TMongoFilterBuilder<T>.AndAlso(const ALeft,
  ARight: TMongoFilterDefinition): TMongoFilterDefinition;
begin
  Result := TMongoFilter.AndAlso(ALeft, ARight);
end;

class function TMongoFilterBuilder<T>.OrElse(const ALeft,
  ARight: TMongoFilterDefinition): TMongoFilterDefinition;
begin
  Result := TMongoFilter.OrElse(ALeft, ARight);
end;

{ TMongoProjectionBuilder<T> }

class function TMongoProjectionBuilder<T>.Include(
  const AProp: IPropInfo): TMongoProjectionDefinition;
begin
  Result := IncludeField(TMongoBuilderHelpers.FieldNameOf(AProp));
end;

class function TMongoProjectionBuilder<T>.IncludeField(
  const AField: string): TMongoProjectionDefinition;
var
  Root: TJSONObject;
  Name: string;
begin
  Name := TMongoElementNames.Resolve(TypeInfo(T), AField);
  Root := TJSONObject.Create;
  try
    Root.AddPair(Name, TJSONNumber.Create(1));
    Result := TMongoProjectionDefinition.FromJson(Root.ToJSON);
  finally
    Root.Free;
  end;
end;

class function TMongoProjectionBuilder<T>.Exclude(
  const AProp: IPropInfo): TMongoProjectionDefinition;
begin
  Result := ExcludeField(TMongoBuilderHelpers.FieldNameOf(AProp));
end;

class function TMongoProjectionBuilder<T>.ExcludeField(
  const AField: string): TMongoProjectionDefinition;
var
  Root: TJSONObject;
  Name: string;
begin
  Name := TMongoElementNames.Resolve(TypeInfo(T), AField);
  Root := TJSONObject.Create;
  try
    Root.AddPair(Name, TJSONNumber.Create(0));
    Result := TMongoProjectionDefinition.FromJson(Root.ToJSON);
  finally
    Root.Free;
  end;
end;

class function TMongoProjectionBuilder<T>.Combine(const ALeft,
  ARight: TMongoProjectionDefinition): TMongoProjectionDefinition;
begin
  Result := TMongoProjectionDefinition.FromJson(
    TMongoBuilderHelpers.CombineJsonObjects(ALeft.Render, ARight.Render));
end;

{ TMongoUpdateBuilder<T> }

class function TMongoUpdateBuilder<T>.&Set(const AProp: IPropInfo;
  const AValue: TValue): TMongoUpdateDefinition;
begin
  Result := SetField(TMongoBuilderHelpers.FieldNameOf(AProp), AValue);
end;

class function TMongoUpdateBuilder<T>.SetField(const AField: string;
  const AValue: TValue): TMongoUpdateDefinition;
var
  Root, SetObj: TJSONObject;
  Name: string;
begin
  Name := TMongoElementNames.Resolve(TypeInfo(T), AField);
  Root := TJSONObject.Create;
  SetObj := TJSONObject.Create;
  try
    SetObj.AddPair(Name, TMongoBuilderHelpers.ValueToJsonValue(AValue));
    Root.AddPair('$set', SetObj);
    SetObj := nil;
    Result := TMongoUpdateDefinition.FromJson(Root.ToJSON);
  finally
    SetObj.Free;
    Root.Free;
  end;
end;

class function TMongoUpdateBuilder<T>.Combine(const ALeft,
  ARight: TMongoUpdateDefinition): TMongoUpdateDefinition;
var
  L, R, OutRoot, OutSet: TJSONObject;
  Ls, Rs: TJSONValue;
  Pair: TJSONPair;
begin
  L := TJSONObject.ParseJSONValue(ALeft.Render) as TJSONObject;
  R := TJSONObject.ParseJSONValue(ARight.Render) as TJSONObject;
  OutRoot := TJSONObject.Create;
  OutSet := TJSONObject.Create;
  try
    if L <> nil then
    begin
      Ls := L.Values['$set'];
      if Ls is TJSONObject then
        for Pair in TJSONObject(Ls) do
          OutSet.AddPair(Pair.JsonString.Value, Pair.JsonValue.Clone as TJSONValue)
      else
        for Pair in L do
          if Pair.JsonString.Value <> '$set' then
            OutSet.AddPair(Pair.JsonString.Value, Pair.JsonValue.Clone as TJSONValue);
    end;
    if R <> nil then
    begin
      Rs := R.Values['$set'];
      if Rs is TJSONObject then
        for Pair in TJSONObject(Rs) do
          OutSet.AddPair(Pair.JsonString.Value, Pair.JsonValue.Clone as TJSONValue)
      else
        for Pair in R do
          if Pair.JsonString.Value <> '$set' then
            OutSet.AddPair(Pair.JsonString.Value, Pair.JsonValue.Clone as TJSONValue);
    end;
    OutRoot.AddPair('$set', OutSet);
    OutSet := nil;
    Result := TMongoUpdateDefinition.FromJson(OutRoot.ToJSON);
  finally
    OutSet.Free;
    OutRoot.Free;
    L.Free;
    R.Free;
  end;
end;

{ TMongoSortBuilder<T> }

class function TMongoSortBuilder<T>.Ascending(
  const AProp: IPropInfo): TMongoSortDefinition;
begin
  Result := AscendingField(TMongoBuilderHelpers.FieldNameOf(AProp));
end;

class function TMongoSortBuilder<T>.AscendingField(
  const AField: string): TMongoSortDefinition;
var
  Root: TJSONObject;
begin
  Root := TJSONObject.Create;
  try
    Root.AddPair(TMongoElementNames.Resolve(TypeInfo(T), AField), TJSONNumber.Create(1));
    Result := TMongoSortDefinition.FromJson(Root.ToJSON);
  finally
    Root.Free;
  end;
end;

class function TMongoSortBuilder<T>.Descending(
  const AProp: IPropInfo): TMongoSortDefinition;
begin
  Result := DescendingField(TMongoBuilderHelpers.FieldNameOf(AProp));
end;

class function TMongoSortBuilder<T>.DescendingField(
  const AField: string): TMongoSortDefinition;
var
  Root: TJSONObject;
begin
  Root := TJSONObject.Create;
  try
    Root.AddPair(TMongoElementNames.Resolve(TypeInfo(T), AField), TJSONNumber.Create(-1));
    Result := TMongoSortDefinition.FromJson(Root.ToJSON);
  finally
    Root.Free;
  end;
end;

class function TMongoSortBuilder<T>.Combine(const ALeft,
  ARight: TMongoSortDefinition): TMongoSortDefinition;
begin
  Result := TMongoSortDefinition.FromJson(
    TMongoBuilderHelpers.CombineJsonObjects(ALeft.Render, ARight.Render));
end;

{ TMongoBuilders<T> }

class function TMongoBuilders<T>.FilterWhere(
  const APredicate: TMongoPredicate<T>): TMongoFilterDefinition;
begin
  Result := TMongoFilterBuilder<T>.Where(APredicate);
end;

class function TMongoBuilders<T>.FilterEq(const AProp: IPropInfo;
  const AValue: TValue): TMongoFilterDefinition;
begin
  Result := TMongoFilterBuilder<T>.Eq(AProp, AValue);
end;

class function TMongoBuilders<T>.ProjectInclude(
  const AProp: IPropInfo): TMongoProjectionDefinition;
begin
  Result := TMongoProjectionBuilder<T>.Include(AProp);
end;

class function TMongoBuilders<T>.UpdateSet(const AProp: IPropInfo;
  const AValue: TValue): TMongoUpdateDefinition;
begin
  Result := TMongoUpdateBuilder<T>.&Set(AProp, AValue);
end;

class function TMongoBuilders<T>.SortAscending(
  const AProp: IPropInfo): TMongoSortDefinition;
begin
  Result := TMongoSortBuilder<T>.Ascending(AProp);
end;

class function TMongoBuilders<T>.SortDescending(
  const AProp: IPropInfo): TMongoSortDefinition;
begin
  Result := TMongoSortBuilder<T>.Descending(AProp);
end;

{ TMongoFindFluent<T> }

constructor TMongoFindFluent<T>.Create(const AInner: IMongoCollection;
  const AFilter: TMongoFilterDefinition);
begin
  inherited Create;
  if AInner = nil then
    raise EArgumentNilException.Create('AInner');
  FInner := AInner;
  FFilter := AFilter;
  FProjection := TMongoProjectionDefinition.Empty;
  FSort := TMongoSortDefinition.Empty;
  FSkip := 0;
  FLimit := 0;
end;

function TMongoFindFluent<T>.Project(
  const AProjection: TMongoProjectionDefinition): TMongoFindFluent<T>;
begin
  FProjection := AProjection;
  Result := Self;
end;

function TMongoFindFluent<T>.Project(const AProp: IPropInfo): TMongoFindFluent<T>;
begin
  Result := Project(TMongoProjectionBuilder<T>.Include(AProp));
end;

function TMongoFindFluent<T>.Sort(const AOrder: IOrderBy): TMongoFindFluent<T>;
var
  Root: TJSONObject;
  Dir: Integer;
  Piece: string;
begin
  if AOrder = nil then
    Exit(Self);
  if AOrder.GetAscending then
    Dir := 1
  else
    Dir := -1;
  Root := TJSONObject.Create;
  try
    Root.AddPair(AOrder.GetPropertyName, TJSONNumber.Create(Dir));
    Piece := Root.ToJSON;
  finally
    Root.Free;
  end;
  FSort := TMongoSortDefinition.FromJson(
    TMongoBuilderHelpers.CombineJsonObjects(FSort.Render, Piece));
  Result := Self;
end;

function TMongoFindFluent<T>.Sort(
  const ASort: TMongoSortDefinition): TMongoFindFluent<T>;
begin
  FSort := ASort;
  Result := Self;
end;

function TMongoFindFluent<T>.Skip(ASkip: Integer): TMongoFindFluent<T>;
begin
  FSkip := ASkip;
  Result := Self;
end;

function TMongoFindFluent<T>.Limit(ALimit: Integer): TMongoFindFluent<T>;
begin
  FLimit := ALimit;
  Result := Self;
end;

function TMongoFindFluent<T>.BuildPipeline: string;
var
  Arr: TJSONArray;
  Stage: TJSONObject;
  Proj, SortJson: string;
begin
  Arr := TJSONArray.Create;
  try
    Stage := TJSONObject.Create;
    Stage.AddPair('$match', TJSONObject.ParseJSONValue(FFilter.Render));
    Arr.AddElement(Stage);

    Proj := FProjection.Render;
    if (Proj <> '') and (Proj <> '{}') then
    begin
      Stage := TJSONObject.Create;
      Stage.AddPair('$project', TJSONObject.ParseJSONValue(Proj));
      Arr.AddElement(Stage);
    end;

    SortJson := FSort.Render;
    if (SortJson <> '') and (SortJson <> '{}') then
    begin
      Stage := TJSONObject.Create;
      Stage.AddPair('$sort', TJSONObject.ParseJSONValue(SortJson));
      Arr.AddElement(Stage);
    end;

    if FSkip > 0 then
    begin
      Stage := TJSONObject.Create;
      Stage.AddPair('$skip', TJSONNumber.Create(FSkip));
      Arr.AddElement(Stage);
    end;

    if FLimit > 0 then
    begin
      Stage := TJSONObject.Create;
      Stage.AddPair('$limit', TJSONNumber.Create(FLimit));
      Arr.AddElement(Stage);
    end;

    Result := Arr.ToJSON;
  finally
    Arr.Free;
  end;
end;

function TMongoFindFluent<T>.ToList: IList<T>;
var
  Docs: IList<string>;
  Doc: string;
  Item: T;
  Proj, SortJson: string;
begin
  Proj := FProjection.Render;
  SortJson := FSort.Render;
  if ((Proj = '') or (Proj = '{}')) and ((SortJson = '') or (SortJson = '{}')) and
     (FSkip <= 0) and (FLimit <= 0) then
  begin
    Result := TCollections.CreateList<T>;
    Docs := FInner.Find(FFilter.Render);
    for Doc in Docs do
    begin
      Item := TMongoMapper.FromDocument<T>(Doc);
      Result.Add(Item);
    end;
    Exit;
  end;

  Result := TCollections.CreateList<T>;
  Docs := FInner.Aggregate(BuildPipeline);
  for Doc in Docs do
  begin
    Item := TMongoMapper.FromDocument<T>(Doc);
    Result.Add(Item);
  end;
end;

function TMongoFindFluent<T>.FirstOrDefault: T;
var
  List: IList<T>;
  Fluent: TMongoFindFluent<T>;
begin
  Fluent := TMongoFindFluent<T>.Create(FInner, FFilter);
  try
    Fluent.FProjection := FProjection;
    Fluent.FSort := FSort;
    Fluent.FSkip := FSkip;
    if FLimit <= 0 then
      Fluent.FLimit := 1
    else
      Fluent.FLimit := FLimit;
    List := Fluent.ToList;
  finally
    Fluent.Free;
  end;
  if List.Count = 0 then
    Result := nil
  else
    Result := List[0];
end;

function TMongoFindFluent<T>.CountDocuments: Integer;
begin
  Result := FInner.CountDocuments(FFilter.Render);
end;

{ TMongoCollectionFluent<T> }

function TMongoCollectionFluent<T>.Where(
  const AValue: BooleanExpression): TMongoFilterDefinition;
begin
  Result := TMongoFilter.Where(AValue);
end;

function TMongoCollectionFluent<T>.Where(
  const AExpression: IExpression): TMongoFilterDefinition;
begin
  Result := TMongoFilter.Where(AExpression);
end;

function TMongoCollectionFluent<T>.Where(
  const AExpression: TFluentExpression): TMongoFilterDefinition;
begin
  Result := TMongoFilter.Where(AExpression.Expression);
end;

function TMongoCollectionFluent<T>.Find(
  const AValue: BooleanExpression): TMongoFindFluent<T>;
begin
  Result := Find(TMongoFilter.Where(AValue));
end;

function TMongoCollectionFluent<T>.Find(
  const AExpression: IExpression): TMongoFindFluent<T>;
begin
  Result := Find(TMongoFilter.Where(AExpression));
end;

function TMongoCollectionFluent<T>.Find(
  const AExpression: TFluentExpression): TMongoFindFluent<T>;
begin
  Result := Find(TMongoFilter.Where(AExpression.Expression));
end;

function TMongoCollectionFluent<T>.Find(
  const AFilter: TMongoFilterDefinition): TMongoFindFluent<T>;
begin
  Result := TMongoFindFluent<T>.Create(Inner, AFilter);
end;

function TMongoCollectionFluent<T>.UpdateOne(const AValue: BooleanExpression;
  const AUpdate: TMongoUpdateDefinition): Integer;
begin
  Result := UpdateOne(TMongoFilter.Where(AValue), AUpdate);
end;

function TMongoCollectionFluent<T>.UpdateOne(const AFilter: TMongoFilterDefinition;
  const AUpdate: TMongoUpdateDefinition): Integer;
begin
  Result := Inner.UpdateOne(AFilter.Render,
    TMongoUpdateNormalizer.ToMergePatch(AUpdate.Render));
end;

function TMongoCollectionFluent<T>.DeleteOne(
  const AValue: BooleanExpression): Integer;
begin
  Result := DeleteOne(TMongoFilter.Where(AValue));
end;

function TMongoCollectionFluent<T>.DeleteOne(
  const AFilter: TMongoFilterDefinition): Integer;
begin
  Result := Inner.DeleteOne(AFilter.Render);
end;

function TMongoCollectionFluent<T>.DeleteMany(
  const AValue: BooleanExpression): Integer;
begin
  Result := DeleteMany(TMongoFilter.Where(AValue));
end;

function TMongoCollectionFluent<T>.DeleteMany(
  const AFilter: TMongoFilterDefinition): Integer;
begin
  Result := Inner.DeleteMany(AFilter.Render);
end;

function TMongoCollectionFluent<T>.CountDocuments(
  const AValue: BooleanExpression): Integer;
begin
  Result := CountDocuments(TMongoFilter.Where(AValue));
end;

function TMongoCollectionFluent<T>.CountDocuments(
  const AFilter: TMongoFilterDefinition): Integer;
begin
  Result := Inner.CountDocuments(AFilter.Render);
end;

initialization
  GMongoPrototypeCache := TCollections.CreateDictionary<PTypeInfo, TObject>(True);

finalization
  FreeMongoPrototypeCache;

end.
