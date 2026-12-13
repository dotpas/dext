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
{  S15 MVP — dext-schema.yaml model (GitOps mapping state, no OTA UI yet).  }
{                                                                           }
{***************************************************************************}
unit Dext.Studio.Schema;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  Dext.Collections,
  Dext.Collections.Dict;

type
  TDextSchemaColumn = record
    DbName: string;
    PropertyName: string;
    DelphiType: string;
    Included: Boolean;
  end;

  TDextSchemaTable = class
  private
    FDbName: string;
    FEntityName: string;
    FIncluded: Boolean;
    FColumns: IList<TDextSchemaColumn>;
  public
    constructor Create(const ADbName, AEntityName: string; AIncluded: Boolean = True);
    function AddColumn(const ADbName, APropertyName, ADelphiType: string;
      AIncluded: Boolean = True): TDextSchemaColumn;
    property DbName: string read FDbName write FDbName;
    property EntityName: string read FEntityName write FEntityName;
    property Included: Boolean read FIncluded write FIncluded;
    property Columns: IList<TDextSchemaColumn> read FColumns;
  end;

  /// <summary>
  ///   In-memory representation of <c>dext-schema.yaml</c> for Studio GitOps.
  ///   Serialize/parse is a minimal subset suitable for unit tests and CLI.
  /// </summary>
  TDextStudioSchema = class
  private
    FConnectionName: string;
    FTargetTemplate: string;
    FTables: IList<TDextSchemaTable>;
    FGlossary: IDictionary<string, string>;
  public
    constructor Create;
    destructor Destroy; override;
    function AddTable(const ADbName, AEntityName: string;
      AIncluded: Boolean = True): TDextSchemaTable;
    function FindTable(const ADbName: string): TDextSchemaTable;
    function ToYaml: string;
    class function ParseYaml(const AYaml: string): TDextStudioSchema; static;
    procedure SaveToFile(const APath: string);
    class function LoadFromFile(const APath: string): TDextStudioSchema; static;
    property ConnectionName: string read FConnectionName write FConnectionName;
    property TargetTemplate: string read FTargetTemplate write FTargetTemplate;
    property Tables: IList<TDextSchemaTable> read FTables;
    property Glossary: IDictionary<string, string> read FGlossary;
  end;

implementation

{ TDextSchemaTable }

constructor TDextSchemaTable.Create(const ADbName, AEntityName: string;
  AIncluded: Boolean);
begin
  inherited Create;
  if ADbName = '' then
    raise EArgumentException.Create('ADbName is required');
  FDbName := ADbName;
  if AEntityName <> '' then
    FEntityName := AEntityName
  else
    FEntityName := ADbName;
  FIncluded := AIncluded;
  FColumns := TCollections.CreateList<TDextSchemaColumn>;
end;

function TDextSchemaTable.AddColumn(const ADbName, APropertyName, ADelphiType: string;
  AIncluded: Boolean): TDextSchemaColumn;
begin
  Result.DbName := ADbName;
  Result.PropertyName := APropertyName;
  Result.DelphiType := ADelphiType;
  Result.Included := AIncluded;
  FColumns.Add(Result);
end;

{ TDextStudioSchema }

constructor TDextStudioSchema.Create;
begin
  inherited Create;
  FConnectionName := 'Default';
  FTargetTemplate := 'SmartProperties';
  FTables := TCollections.CreateList<TDextSchemaTable>;
  FGlossary := TCollections.CreateDictionary<string, string>;
end;

destructor TDextStudioSchema.Destroy;
var
  T: TDextSchemaTable;
begin
  for T in FTables do
    T.Free;
  inherited;
end;

function TDextStudioSchema.AddTable(const ADbName, AEntityName: string;
  AIncluded: Boolean): TDextSchemaTable;
begin
  Result := TDextSchemaTable.Create(ADbName, AEntityName, AIncluded);
  FTables.Add(Result);
end;

function TDextStudioSchema.FindTable(const ADbName: string): TDextSchemaTable;
var
  T: TDextSchemaTable;
begin
  for T in FTables do
    if SameText(T.DbName, ADbName) then
      Exit(T);
  Result := nil;
end;

function TDextStudioSchema.ToYaml: string;
var
  SB: TStringBuilder;
  T: TDextSchemaTable;
  C: TDextSchemaColumn;
  Pair: TPair<string, string>;
  Incl: string;
begin
  SB := TStringBuilder.Create;
  try
    SB.AppendLine('version: 1');
    SB.AppendLine('connection: ' + FConnectionName);
    SB.AppendLine('target: ' + FTargetTemplate);
    SB.AppendLine('glossary:');
    for Pair in FGlossary do
      SB.AppendLine('  ' + Pair.Key + ': ' + Pair.Value);
    SB.AppendLine('tables:');
    for T in FTables do
    begin
      if T.Included then Incl := 'true' else Incl := 'false';
      SB.AppendLine('  - db: ' + T.DbName);
      SB.AppendLine('    entity: ' + T.EntityName);
      SB.AppendLine('    included: ' + Incl);
      SB.AppendLine('    columns:');
      for C in T.Columns do
      begin
        if C.Included then Incl := 'true' else Incl := 'false';
        SB.AppendLine('      - db: ' + C.DbName);
        SB.AppendLine('        property: ' + C.PropertyName);
        SB.AppendLine('        type: ' + C.DelphiType);
        SB.AppendLine('        included: ' + Incl);
      end;
    end;
    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

class function TDextStudioSchema.ParseYaml(const AYaml: string): TDextStudioSchema;
var
  Lines: TArray<string>;
  Line, Key, Value: string;
  i, P: Integer;
  CurrentTable: TDextSchemaTable;
  InGlossary, InTables, InColumns: Boolean;
  Col: TDextSchemaColumn;
begin
  Result := TDextStudioSchema.Create;
  CurrentTable := nil;
  InGlossary := False;
  InTables := False;
  InColumns := False;
  Lines := AYaml.Replace(#13#10, #10).Replace(#13, #10).Split([#10]);
  for i := 0 to High(Lines) do
  begin
    Line := Lines[i].TrimRight;
    if Line.Trim = '' then
      Continue;
    if Line.StartsWith('connection:') then
    begin
      Result.ConnectionName := Line.Substring(Length('connection:')).Trim;
      InGlossary := False;
      InTables := False;
      Continue;
    end;
    if Line.StartsWith('target:') then
    begin
      Result.TargetTemplate := Line.Substring(Length('target:')).Trim;
      Continue;
    end;
    if Line.Trim = 'glossary:' then
    begin
      InGlossary := True;
      InTables := False;
      InColumns := False;
      Continue;
    end;
    if Line.Trim = 'tables:' then
    begin
      InGlossary := False;
      InTables := True;
      InColumns := False;
      Continue;
    end;
    if InGlossary and Line.StartsWith('  ') and (Pos(':', Line) > 0) then
    begin
      P := Pos(':', Line);
      Key := Line.Substring(0, P - 1).Trim;
      Value := Line.Substring(P).Trim;
      Result.Glossary.AddOrSetValue(Key, Value);
      Continue;
    end;
    if InTables and (not InColumns) and Line.TrimLeft.StartsWith('- db:') then
    begin
      InColumns := False;
      Value := Line.TrimLeft.Substring(Length('- db:')).Trim;
      CurrentTable := Result.AddTable(Value, Value, True);
      Continue;
    end;
    if (CurrentTable <> nil) and Line.TrimLeft.StartsWith('entity:') then
    begin
      CurrentTable.EntityName := Line.TrimLeft.Substring(Length('entity:')).Trim;
      Continue;
    end;
    if (CurrentTable <> nil) and Line.TrimLeft.StartsWith('included:')
      and not InColumns then
    begin
      CurrentTable.Included := not SameText(
        Line.TrimLeft.Substring(Length('included:')).Trim, 'false');
      Continue;
    end;
    if (CurrentTable <> nil) and (Line.Trim = 'columns:') then
    begin
      InColumns := True;
      Continue;
    end;
    if InColumns and Line.TrimLeft.StartsWith('- db:') then
    begin
      Col.DbName := Line.TrimLeft.Substring(Length('- db:')).Trim;
      Col.PropertyName := Col.DbName;
      Col.DelphiType := 'string';
      Col.Included := True;
      CurrentTable.Columns.Add(Col);
      Continue;
    end;
    if InColumns and (CurrentTable <> nil) and (CurrentTable.Columns.Count > 0) then
    begin
      Col := CurrentTable.Columns[CurrentTable.Columns.Count - 1];
      if Line.TrimLeft.StartsWith('property:') then
        Col.PropertyName := Line.TrimLeft.Substring(Length('property:')).Trim
      else if Line.TrimLeft.StartsWith('type:') then
        Col.DelphiType := Line.TrimLeft.Substring(Length('type:')).Trim
      else if Line.TrimLeft.StartsWith('included:') then
        Col.Included := not SameText(
          Line.TrimLeft.Substring(Length('included:')).Trim, 'false')
      else
        Continue;
      CurrentTable.Columns[CurrentTable.Columns.Count - 1] := Col;
    end;
  end;
end;

procedure TDextStudioSchema.SaveToFile(const APath: string);
begin
  TFile.WriteAllText(APath, ToYaml, TEncoding.UTF8);
end;

class function TDextStudioSchema.LoadFromFile(const APath: string): TDextStudioSchema;
begin
  Result := ParseYaml(TFile.ReadAllText(APath, TEncoding.UTF8));
end;

end.
