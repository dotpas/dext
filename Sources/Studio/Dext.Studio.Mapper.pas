{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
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
{  S15 — Visual mapper session deepen (OTA Expert binds UI here).           }
{                                                                           }
{***************************************************************************}
unit Dext.Studio.Mapper;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.Classes,
  Dext.Studio.Schema,
  Dext.Collections,
  Dext.Collections.Dict;

type
  TStudioMapperSelection = record
    TableDbName: string;
    Included: Boolean;
  end;

  TStudioMapperColumnSelection = record
    TableDbName: string;
    ColumnDbName: string;
    PropertyName: string;
    DelphiType: string;
    Included: Boolean;
  end;

  TStudioMapperLayout = record
    TableDbName: string;
    X: Integer;
    Y: Integer;
  end;

  /// <summary>
  ///   In-memory visual mapper state for Studio OTA Expert.
  ///   Selection → schema round-trip, column mapping, layout coords, preview.
  /// </summary>
  TStudioMapperSession = class
  private
    FSchema: TDextStudioSchema;
    FOwnsSchema: Boolean;
    FSelections: IList<TStudioMapperSelection>;
    FColumns: IList<TStudioMapperColumnSelection>;
    FLayouts: IDictionary<string, TStudioMapperLayout>;
  public
    constructor Create(ASchema: TDextStudioSchema = nil);
    destructor Destroy; override;
    procedure SelectTable(const ADbName: string; AIncluded: Boolean = True);
    procedure ClearTableSelections;
    procedure SelectColumn(const ATableDbName, AColumnDbName: string;
      const APropertyName: string = ''; const ADelphiType: string = 'string';
      AIncluded: Boolean = True);
    procedure SetTableLayout(const ADbName: string; AX, AY: Integer);
    function GetTableLayout(const ADbName: string; out ALayout: TStudioMapperLayout): Boolean;
    procedure SuggestGlossary(const ADbName, APropertyName: string);
    procedure ApplySelectionsToSchema;
    procedure ApplyColumnsToSchema;
    function SelectedCount: Integer;
    function SelectedColumnCount: Integer;
    /// <summary>Plain-text preview of included entities (OTA canvas side panel).</summary>
    function PreviewEntities: string;
    property Schema: TDextStudioSchema read FSchema;
    property Layouts: IDictionary<string, TStudioMapperLayout> read FLayouts;
  end;

implementation

constructor TStudioMapperSession.Create(ASchema: TDextStudioSchema);
begin
  inherited Create;
  FOwnsSchema := ASchema = nil;
  if ASchema <> nil then
    FSchema := ASchema
  else
    FSchema := TDextStudioSchema.Create;
  FSelections := TCollections.CreateList<TStudioMapperSelection>;
  FColumns := TCollections.CreateList<TStudioMapperColumnSelection>;
  FLayouts := TCollections.CreateDictionary<string, TStudioMapperLayout>;
end;

destructor TStudioMapperSession.Destroy;
begin
  if FOwnsSchema then
    FSchema.Free;
  inherited;
end;

procedure TStudioMapperSession.SelectTable(const ADbName: string; AIncluded: Boolean);
var
  S: TStudioMapperSelection;
  i: Integer;
begin
  for i := 0 to FSelections.Count - 1 do
    if SameText(FSelections[i].TableDbName, ADbName) then
    begin
      S := FSelections[i];
      S.Included := AIncluded;
      FSelections[i] := S;
      Exit;
    end;
  S.TableDbName := ADbName;
  S.Included := AIncluded;
  FSelections.Add(S);
end;

procedure TStudioMapperSession.ClearTableSelections;
begin
  FSelections.Clear;
end;

procedure TStudioMapperSession.SelectColumn(const ATableDbName, AColumnDbName: string;
  const APropertyName, ADelphiType: string; AIncluded: Boolean);
var
  C: TStudioMapperColumnSelection;
  i: Integer;
  Prop: string;
begin
  if APropertyName <> '' then
    Prop := APropertyName
  else
    Prop := AColumnDbName;
  for i := 0 to FColumns.Count - 1 do
    if SameText(FColumns[i].TableDbName, ATableDbName) and
       SameText(FColumns[i].ColumnDbName, AColumnDbName) then
    begin
      C := FColumns[i];
      C.PropertyName := Prop;
      C.DelphiType := ADelphiType;
      C.Included := AIncluded;
      FColumns[i] := C;
      Exit;
    end;
  C.TableDbName := ATableDbName;
  C.ColumnDbName := AColumnDbName;
  C.PropertyName := Prop;
  C.DelphiType := ADelphiType;
  C.Included := AIncluded;
  FColumns.Add(C);
end;

procedure TStudioMapperSession.SetTableLayout(const ADbName: string; AX, AY: Integer);
var
  L: TStudioMapperLayout;
begin
  L.TableDbName := ADbName;
  L.X := AX;
  L.Y := AY;
  FLayouts.AddOrSetValue(ADbName, L);
end;

function TStudioMapperSession.GetTableLayout(const ADbName: string;
  out ALayout: TStudioMapperLayout): Boolean;
begin
  Result := FLayouts.TryGetValue(ADbName, ALayout);
end;

procedure TStudioMapperSession.SuggestGlossary(const ADbName, APropertyName: string);
begin
  if (ADbName = '') or (APropertyName = '') then
    Exit;
  FSchema.Glossary.AddOrSetValue(ADbName, APropertyName);
end;

procedure TStudioMapperSession.ApplySelectionsToSchema;
var
  S: TStudioMapperSelection;
  T: TDextSchemaTable;
begin
  for S in FSelections do
  begin
    T := FSchema.FindTable(S.TableDbName);
    if T = nil then
      FSchema.AddTable(S.TableDbName, S.TableDbName, S.Included)
    else
      T.Included := S.Included;
  end;
end;

procedure TStudioMapperSession.ApplyColumnsToSchema;
var
  C: TStudioMapperColumnSelection;
  T: TDextSchemaTable;
  Existing: TDextSchemaColumn;
  i: Integer;
  Found: Boolean;
begin
  ApplySelectionsToSchema;
  for C in FColumns do
  begin
    T := FSchema.FindTable(C.TableDbName);
    if T = nil then
      T := FSchema.AddTable(C.TableDbName, C.TableDbName, True);
    Found := False;
    for i := 0 to T.Columns.Count - 1 do
    begin
      Existing := T.Columns[i];
      if SameText(Existing.DbName, C.ColumnDbName) then
      begin
        Existing.PropertyName := C.PropertyName;
        Existing.DelphiType := C.DelphiType;
        Existing.Included := C.Included;
        T.Columns[i] := Existing;
        Found := True;
        Break;
      end;
    end;
    if not Found then
      T.AddColumn(C.ColumnDbName, C.PropertyName, C.DelphiType, C.Included);
  end;
end;

function TStudioMapperSession.SelectedCount: Integer;
var
  S: TStudioMapperSelection;
begin
  Result := 0;
  for S in FSelections do
    if S.Included then
      Inc(Result);
end;

function TStudioMapperSession.SelectedColumnCount: Integer;
var
  C: TStudioMapperColumnSelection;
begin
  Result := 0;
  for C in FColumns do
    if C.Included then
      Inc(Result);
end;

function TStudioMapperSession.PreviewEntities: string;
var
  SB: TStringBuilder;
  T: TDextSchemaTable;
  Col: TDextSchemaColumn;
begin
  SB := TStringBuilder.Create;
  try
    for T in FSchema.Tables do
    begin
      if not T.Included then
        Continue;
      SB.Append('type ').Append(T.EntityName).AppendLine(' = class');
      for Col in T.Columns do
        if Col.Included then
          SB.Append('  property ').Append(Col.PropertyName).Append(': ')
            .Append(Col.DelphiType).AppendLine(';');
      SB.AppendLine('end;').AppendLine;
    end;
    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

end.
