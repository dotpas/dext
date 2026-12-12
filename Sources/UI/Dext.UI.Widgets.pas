{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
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
{                                                                           }
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-11-15                                                      }
{                                                                           }
{  S86 — Declarative widget tree (Flutter-inspired primitives).             }
{                                                                           }
{***************************************************************************}
unit Dext.UI.Widgets;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  Dext.Collections;

type
  /// <summary>Primitive widget kinds for the multi-renderer DSL.</summary>
  TUiWidgetKind = (
    uwColumn,
    uwRow,
    uwText,
    uwButton,
    uwTextField,
    uwList
  );

  /// <summary>
  ///   One node in the declarative UI tree. Parents own children and free them.
  ///   Renderers must not take ownership of the root — the caller frees it.
  /// </summary>
  TUiWidget = class
  private
    FKind: TUiWidgetKind;
    FText: string;
    FKey: string;
    FClickId: string;
    FChildren: IList<TUiWidget>;
    FItems: TArray<string>;
  public
    constructor Create(AKind: TUiWidgetKind);
    destructor Destroy; override;

    class function Column(const AChildren: array of TUiWidget): TUiWidget; static;
    class function Row(const AChildren: array of TUiWidget): TUiWidget; static;
    class function Text(const AValue: string): TUiWidget; static;
    class function Button(const ACaption: string; const AClickId: string = ''): TUiWidget; static;
    class function TextField(const AKey, AValue: string): TUiWidget; static;
    class function List(const AItems: array of string): TUiWidget; static;

    /// <summary>Depth-first search for a button/action id.</summary>
    function FindByClickId(const AClickId: string): TUiWidget;
    /// <summary>Depth-first search for a text-field key.</summary>
    function FindByKey(const AKey: string): TUiWidget;
    /// <summary>Stable kind name for describe/tests.</summary>
    function KindName: string;

    property Kind: TUiWidgetKind read FKind;
    /// <summary>Display text (label caption, button caption, text-field value).</summary>
    property Caption: string read FText;
    property Key: string read FKey;
    property ClickId: string read FClickId;
    property Children: IList<TUiWidget> read FChildren;
    property Items: TArray<string> read FItems;
  end;

implementation

procedure AdoptChildren(AParent: TUiWidget; const AChildren: array of TUiWidget);
var
  Child: TUiWidget;
begin
  for Child in AChildren do
    if Child <> nil then
      AParent.FChildren.Add(Child);
end;

{ TUiWidget }

constructor TUiWidget.Create(AKind: TUiWidgetKind);
begin
  inherited Create;
  FKind := AKind;
  FChildren := TCollections.CreateList<TUiWidget>;
  SetLength(FItems, 0);
end;

destructor TUiWidget.Destroy;
var
  Index: Integer;
begin
  if FChildren <> nil then
  begin
    for Index := 0 to FChildren.Count - 1 do
      FChildren[Index].Free;
    FChildren.Clear;
  end;
  inherited;
end;

class function TUiWidget.Column(const AChildren: array of TUiWidget): TUiWidget;
begin
  Result := TUiWidget.Create(uwColumn);
  AdoptChildren(Result, AChildren);
end;

class function TUiWidget.Row(const AChildren: array of TUiWidget): TUiWidget;
begin
  Result := TUiWidget.Create(uwRow);
  AdoptChildren(Result, AChildren);
end;

class function TUiWidget.Text(const AValue: string): TUiWidget;
begin
  Result := TUiWidget.Create(uwText);
  Result.FText := AValue;
end;

class function TUiWidget.Button(const ACaption, AClickId: string): TUiWidget;
begin
  Result := TUiWidget.Create(uwButton);
  Result.FText := ACaption;
  Result.FClickId := AClickId;
end;

class function TUiWidget.TextField(const AKey, AValue: string): TUiWidget;
begin
  Result := TUiWidget.Create(uwTextField);
  Result.FKey := AKey;
  Result.FText := AValue;
end;

class function TUiWidget.List(const AItems: array of string): TUiWidget;
var
  Index: Integer;
begin
  Result := TUiWidget.Create(uwList);
  SetLength(Result.FItems, Length(AItems));
  for Index := 0 to High(AItems) do
    Result.FItems[Index] := AItems[Index];
end;

function TUiWidget.KindName: string;
begin
  case FKind of
    uwColumn: Result := 'Column';
    uwRow: Result := 'Row';
    uwText: Result := 'Text';
    uwButton: Result := 'Button';
    uwTextField: Result := 'TextField';
    uwList: Result := 'List';
  else
    Result := 'Widget';
  end;
end;

function TUiWidget.FindByClickId(const AClickId: string): TUiWidget;
var
  Index: Integer;
  Found: TUiWidget;
begin
  Result := nil;
  if AClickId = '' then
    Exit;
  if SameText(FClickId, AClickId) then
    Exit(Self);
  for Index := 0 to FChildren.Count - 1 do
  begin
    Found := FChildren[Index].FindByClickId(AClickId);
    if Found <> nil then
      Exit(Found);
  end;
end;

function TUiWidget.FindByKey(const AKey: string): TUiWidget;
var
  Index: Integer;
  Found: TUiWidget;
begin
  Result := nil;
  if AKey = '' then
    Exit;
  if SameText(FKey, AKey) then
    Exit(Self);
  for Index := 0 to FChildren.Count - 1 do
  begin
    Found := FChildren[Index].FindByKey(AKey);
    if Found <> nil then
      Exit(Found);
  end;
end;

end.
