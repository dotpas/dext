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
unit Dext.Entity.Migrations.Builder;

interface

uses
  System.SysUtils,
  System.Classes,
  Dext.Collections.Base,
  Dext.Collections,
  Dext.Entity.Migrations.Operations;

type
  // Forward declarations
  TSchemaBuilder = class;
  TTableBuilder = class;
  TColumnBuilder = class;

  /// <summary>
  ///   Fluent API for defining a column in a CreateTable operation.
  /// </summary>
  IColumnBuilder = interface
    ['{4A8D6C5B-1E2F-4A3B-9C8D-7E6F5A4B3C2D}']
    function NotNull: IColumnBuilder;
    function Nullable: IColumnBuilder;
    function PrimaryKey: IColumnBuilder;
    function Identity: IColumnBuilder;
    function Default(const AValue: string): IColumnBuilder;
    function Length(ALength: Integer): IColumnBuilder;
    function Precision(APrecision, AScale: Integer): IColumnBuilder;
  end;

  /// <summary>
  ///   Fluent API for defining a column in a CreateTable operation.
  /// </summary>
  TColumnBuilder = class(TInterfacedObject, IColumnBuilder)
  private
    FDef: TColumnDefinition;
  public
    constructor Create(ADef: TColumnDefinition);
    
    function NotNull: IColumnBuilder;
    function Nullable: IColumnBuilder;
    function PrimaryKey: IColumnBuilder;
    function Identity: IColumnBuilder;
    function Default(const AValue: string): IColumnBuilder;
    function Length(ALength: Integer): IColumnBuilder;
    function Precision(APrecision, AScale: Integer): IColumnBuilder;
  end;

  /// <summary>
  ///   Fluent API for defining a table structure.
  /// </summary>
  TTableBuilder = class
  private
    FOp: TCreateTableOperation;
    FForeignKeys: IList<TMigrationOperation>;
  public
    constructor Create(AOp: TCreateTableOperation);
    
    function Column(const AName: string; const AType: string): IColumnBuilder; overload;
    function Column(const AName: string; const AType: string; ALength: Integer): IColumnBuilder; overload;
    function Column(const AName: string; const AType: string; APrecision, AScale: Integer): IColumnBuilder; overload;
    
    function PrimaryKey(const AColumns: array of string): TTableBuilder;
    function ForeignKey(const AName: string; const AColumn: string; const ARefTable, ARefColumn: string): TTableBuilder; overload;
    /// <summary>S90: composite FK (same length for local and referenced columns).</summary>
    function ForeignKey(const AName: string; const AColumns: array of string;
      const ARefTable: string; const ARefColumns: array of string): TTableBuilder; overload;
    /// <summary>S90: set ON DELETE on the last ForeignKey added to this table.</summary>
    function OnDelete(const AAction: string): TTableBuilder;
    /// <summary>S90: set ON UPDATE on the last ForeignKey added to this table.</summary>
    function OnUpdate(const AAction: string): TTableBuilder;

    /// <summary>
    ///   Foreign keys declared with ForeignKey. TSchemaBuilder.CreateTable moves
    ///   them to the operation list, right after the CREATE TABLE.
    /// </summary>
    property ForeignKeys: IList<TMigrationOperation> read FForeignKeys;
  end;

  /// <summary>
  ///   Main entry point for defining schema changes.
  /// </summary>
  TSchemaBuilder = class
  private
    FOperations: IList<TMigrationOperation>;
  public
    constructor Create;
    destructor Destroy; override;
    
    // Operations
    function CreateTable(const AName: string; const ABuildProc: TProc<TTableBuilder>): TSchemaBuilder;
    function DropTable(const AName: string): TSchemaBuilder;
    
    function AddColumn(const ATable, AName, AType: string; ALength: Integer = 0; AIsNullable: Boolean = True): TSchemaBuilder;
    function DropColumn(const ATable, AName: string): TSchemaBuilder;
    function AlterColumn(const ATable, AName, AType: string): TSchemaBuilder; // Simplified
    
    function AddForeignKey(const ATable, AName, AColumn, ARefTable, ARefColumn: string): TSchemaBuilder; overload;
    /// <summary>S90: composite FK via ALTER TABLE ADD CONSTRAINT.</summary>
    function AddForeignKey(const ATable, AName: string; const AColumns: array of string;
      const ARefTable: string; const ARefColumns: array of string): TSchemaBuilder; overload;
    /// <summary>S90: set ON DELETE on the last AddForeignKey operation.</summary>
    function OnDelete(const AAction: string): TSchemaBuilder;
    /// <summary>S90: set ON UPDATE on the last AddForeignKey operation.</summary>
    function OnUpdate(const AAction: string): TSchemaBuilder;
    function DropForeignKey(const ATable, AName: string): TSchemaBuilder;
    
    function CreateIndex(const ATable, AName: string; const AColumns: array of string; AUnique: Boolean = False): TSchemaBuilder;
    function DropIndex(const ATable, AName: string): TSchemaBuilder;
    function RenameTable(const AOldName, ANewName: string): TSchemaBuilder;
    /// <summary>
    ///   Reference data: one INSERT per row. Dates go as ISO text ('yyyy-mm-dd hh:nn:ss').
    /// </summary>
    function Seed(const ATable: string; const AColumns: array of string;
      const ARows: TArray<TArray<Variant>>): TSchemaBuilder;
    /// <summary>
    ///   Deletes the rows that match the given values; the inverse of Seed.
    /// </summary>
    function DeleteData(const ATable: string; const AColumns: array of string;
      const ARows: TArray<TArray<Variant>>): TSchemaBuilder;
    function RenameColumn(const ATable, AOldName, ANewName: string): TSchemaBuilder;
    
    function Sql(const ASql: string): TSchemaBuilder;
    
    property Operations: IList<TMigrationOperation> read FOperations;
  end;

implementation

{ TColumnBuilder }

constructor TColumnBuilder.Create(ADef: TColumnDefinition);
begin
  FDef := ADef;
end;

function TColumnBuilder.Default(const AValue: string): IColumnBuilder;
begin
  FDef.DefaultValue := AValue;
  Result := Self;
end;

function TColumnBuilder.Identity: IColumnBuilder;
begin
  FDef.IsIdentity := True;
  Result := Self;
end;

function TColumnBuilder.Length(ALength: Integer): IColumnBuilder;
begin
  FDef.Length := ALength;
  Result := Self;
end;

function TColumnBuilder.NotNull: IColumnBuilder;
begin
  FDef.IsNullable := False;
  Result := Self;
end;

function TColumnBuilder.Nullable: IColumnBuilder;
begin
  FDef.IsNullable := True;
  Result := Self;
end;

function TColumnBuilder.Precision(APrecision, AScale: Integer): IColumnBuilder;
begin
  FDef.Precision := APrecision;
  FDef.Scale := AScale;
  Result := Self;
end;

function TColumnBuilder.PrimaryKey: IColumnBuilder;
begin
  FDef.IsPrimaryKey := True;
  Result := Self;
end;

{ TTableBuilder }

constructor TTableBuilder.Create(AOp: TCreateTableOperation);
begin
  FOp := AOp;
  FForeignKeys := TCollections.CreateList<TMigrationOperation>(True);
end;

function TTableBuilder.Column(const AName, AType: string): IColumnBuilder;
var
  Def: TColumnDefinition;
begin
  Def := TColumnDefinition.Create(AName, AType);
  FOp.Columns.Add(Def);
  Result := TColumnBuilder.Create(Def);
end;

function TTableBuilder.Column(const AName, AType: string; ALength: Integer): IColumnBuilder;
begin
  Result := Column(AName, AType).Length(ALength);
end;

function TTableBuilder.Column(const AName, AType: string; APrecision, AScale: Integer): IColumnBuilder;
begin
  Result := Column(AName, AType).Precision(APrecision, AScale);
end;

function TTableBuilder.ForeignKey(const AName, AColumn, ARefTable,
  ARefColumn: string): TTableBuilder;
begin
  Result := ForeignKey(AName, [AColumn], ARefTable, [ARefColumn]);
end;

function TTableBuilder.ForeignKey(const AName: string; const AColumns: array of string;
  const ARefTable: string; const ARefColumns: array of string): TTableBuilder;
var
  Cols, RefCols: TArray<string>;
  Index: Integer;
begin
  if Length(AColumns) = 0 then
    raise EArgumentException.Create('ForeignKey requires at least one column');
  if Length(AColumns) <> Length(ARefColumns) then
    raise EArgumentException.Create('ForeignKey column count must match referenced column count');

  SetLength(Cols, Length(AColumns));
  for Index := 0 to High(AColumns) do
    Cols[Index] := AColumns[Index];
  SetLength(RefCols, Length(ARefColumns));
  for Index := 0 to High(ARefColumns) do
    RefCols[Index] := ARefColumns[Index];

  // The foreign key is its own operation (ALTER TABLE ... ADD CONSTRAINT),
  // emitted right after the CREATE TABLE by TSchemaBuilder.CreateTable.
  FForeignKeys.Add(TAddForeignKeyOperation.Create(FOp.Name, AName, Cols,
    ARefTable, RefCols));
  Result := Self;
end;

function TTableBuilder.OnDelete(const AAction: string): TTableBuilder;
begin
  if FForeignKeys.Count = 0 then
    raise EInvalidOpException.Create('OnDelete requires a preceding ForeignKey');
  TAddForeignKeyOperation(FForeignKeys[FForeignKeys.Count - 1]).OnDelete := AAction;
  Result := Self;
end;

function TTableBuilder.OnUpdate(const AAction: string): TTableBuilder;
begin
  if FForeignKeys.Count = 0 then
    raise EInvalidOpException.Create('OnUpdate requires a preceding ForeignKey');
  TAddForeignKeyOperation(FForeignKeys[FForeignKeys.Count - 1]).OnUpdate := AAction;
  Result := Self;
end;

function TTableBuilder.PrimaryKey(const AColumns: array of string): TTableBuilder;
var
  Arr: TArray<string>;
  i: Integer;
begin
  SetLength(Arr, Length(AColumns));
  for i := 0 to High(AColumns) do
    Arr[i] := AColumns[i];
  FOp.PrimaryKey := Arr;
  Result := Self;
end;

{ TSchemaBuilder }

constructor TSchemaBuilder.Create;
begin
  FOperations := TCollections.CreateList<TMigrationOperation>(True);
end;

destructor TSchemaBuilder.Destroy;
begin
  inherited;
end;

function TSchemaBuilder.AddColumn(const ATable, AName, AType: string;
  ALength: Integer; AIsNullable: Boolean): TSchemaBuilder;
var
  Col: TColumnDefinition;
begin
  Col := TColumnDefinition.Create(AName, AType);
  Col.Length := ALength;
  Col.IsNullable := AIsNullable;
  FOperations.Add(TAddColumnOperation.Create(ATable, Col));
  Result := Self;
end;

function TSchemaBuilder.AddForeignKey(const ATable, AName, AColumn, ARefTable,
  ARefColumn: string): TSchemaBuilder;
begin
  Result := AddForeignKey(ATable, AName, [AColumn], ARefTable, [ARefColumn]);
end;

function TSchemaBuilder.AddForeignKey(const ATable, AName: string;
  const AColumns: array of string; const ARefTable: string;
  const ARefColumns: array of string): TSchemaBuilder;
var
  Cols, RefCols: TArray<string>;
  Index: Integer;
begin
  if Length(AColumns) = 0 then
    raise EArgumentException.Create('AddForeignKey requires at least one column');
  if Length(AColumns) <> Length(ARefColumns) then
    raise EArgumentException.Create('AddForeignKey column count must match referenced column count');

  SetLength(Cols, Length(AColumns));
  for Index := 0 to High(AColumns) do
    Cols[Index] := AColumns[Index];
  SetLength(RefCols, Length(ARefColumns));
  for Index := 0 to High(ARefColumns) do
    RefCols[Index] := ARefColumns[Index];

  FOperations.Add(TAddForeignKeyOperation.Create(ATable, AName, Cols, ARefTable, RefCols));
  Result := Self;
end;

function TSchemaBuilder.OnDelete(const AAction: string): TSchemaBuilder;
var
  Index: Integer;
  Op: TAddForeignKeyOperation;
begin
  Op := nil;
  for Index := FOperations.Count - 1 downto 0 do
    if FOperations[Index] is TAddForeignKeyOperation then
    begin
      Op := TAddForeignKeyOperation(FOperations[Index]);
      Break;
    end;
  if Op = nil then
    raise EInvalidOpException.Create('OnDelete requires a preceding AddForeignKey');
  Op.OnDelete := AAction;
  Result := Self;
end;

function TSchemaBuilder.OnUpdate(const AAction: string): TSchemaBuilder;
var
  Index: Integer;
  Op: TAddForeignKeyOperation;
begin
  Op := nil;
  for Index := FOperations.Count - 1 downto 0 do
    if FOperations[Index] is TAddForeignKeyOperation then
    begin
      Op := TAddForeignKeyOperation(FOperations[Index]);
      Break;
    end;
  if Op = nil then
    raise EInvalidOpException.Create('OnUpdate requires a preceding AddForeignKey');
  Op.OnUpdate := AAction;
  Result := Self;
end;

function TSchemaBuilder.AlterColumn(const ATable, AName, AType: string): TSchemaBuilder;
var
  Col: TColumnDefinition;
begin
  Col := TColumnDefinition.Create(AName, AType);
  FOperations.Add(TAlterColumnOperation.Create(ATable, Col));
  Result := Self;
end;

function TSchemaBuilder.CreateIndex(const ATable, AName: string;
  const AColumns: array of string; AUnique: Boolean): TSchemaBuilder;
var
  Arr: TArray<string>;
  i: Integer;
begin
  SetLength(Arr, Length(AColumns));
  for i := 0 to High(AColumns) do
    Arr[i] := AColumns[i];
    
  FOperations.Add(TCreateIndexOperation.Create(ATable, AName, Arr, AUnique));
  Result := Self;
end;

function TSchemaBuilder.CreateTable(const AName: string;
  const ABuildProc: TProc<TTableBuilder>): TSchemaBuilder;
var
  Op: TCreateTableOperation;
  Builder: TTableBuilder;
  Fk: TMigrationOperation;
begin
  Op := TCreateTableOperation.Create(AName);
  Builder := TTableBuilder.Create(Op);
  try
    try
      ABuildProc(Builder);
    except
      Op.Free;
      raise;
    end;
    FOperations.Add(Op);
    while Builder.ForeignKeys.Count > 0 do
    begin
      Fk := Builder.ForeignKeys.First;
      Builder.ForeignKeys.Extract(Fk);
      FOperations.Add(Fk);
    end;
  finally
    Builder.Free;
  end;
  Result := Self;
end;

function TSchemaBuilder.DropColumn(const ATable, AName: string): TSchemaBuilder;
begin
  FOperations.Add(TDropColumnOperation.Create(ATable, AName));
  Result := Self;
end;

function TSchemaBuilder.DropForeignKey(const ATable, AName: string): TSchemaBuilder;
begin
  FOperations.Add(TDropForeignKeyOperation.Create(ATable, AName));
  Result := Self;
end;

function TSchemaBuilder.DropIndex(const ATable, AName: string): TSchemaBuilder;
begin
  FOperations.Add(TDropIndexOperation.Create(ATable, AName));
  Result := Self;
end;

function TSchemaBuilder.RenameTable(const AOldName, ANewName: string): TSchemaBuilder;
begin
  FOperations.Add(TRenameTableOperation.Create(AOldName, ANewName));
  Result := Self;
end;

function TSchemaBuilder.RenameColumn(const ATable, AOldName, ANewName: string): TSchemaBuilder;
begin
  FOperations.Add(TRenameColumnOperation.Create(ATable, AOldName, ANewName));
  Result := Self;
end;

function TSchemaBuilder.Seed(const ATable: string; const AColumns: array of string;
  const ARows: TArray<TArray<Variant>>): TSchemaBuilder;
var
  Cols: TArray<string>;
  i: Integer;
begin
  SetLength(Cols, Length(AColumns));
  for i := 0 to High(AColumns) do
    Cols[i] := AColumns[i];
  FOperations.Add(TSeedDataOperation.Create(ATable, Cols, ARows));
  Result := Self;
end;

function TSchemaBuilder.DeleteData(const ATable: string; const AColumns: array of string;
  const ARows: TArray<TArray<Variant>>): TSchemaBuilder;
var
  Cols: TArray<string>;
  i: Integer;
begin
  SetLength(Cols, Length(AColumns));
  for i := 0 to High(AColumns) do
    Cols[i] := AColumns[i];
  FOperations.Add(TDeleteDataOperation.Create(ATable, Cols, ARows));
  Result := Self;
end;

function TSchemaBuilder.DropTable(const AName: string): TSchemaBuilder;
begin
  FOperations.Add(TDropTableOperation.Create(AName));
  Result := Self;
end;

function TSchemaBuilder.Sql(const ASql: string): TSchemaBuilder;
begin
  FOperations.Add(TSqlOperation.Create(ASql));
  Result := Self;
end;

end.

