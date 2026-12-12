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
{  S86 — VCL adapter. Compile/link only when DEXT_UI_VCL is defined.        }
{                                                                           }
{***************************************************************************}
unit Dext.UI.Renderer.Vcl;

{$I Dext.inc}

{ Included only by Dext.UI.Core (defines DEXT_UI_VCL). FMX/Skia apps omit this unit. }

interface

uses
  System.SysUtils,
  System.Classes,
  Vcl.Controls,
  Vcl.StdCtrls,
  Vcl.ExtCtrls,
  Dext.UI.Widgets,
  Dext.UI.Renderer;

type
  /// <summary>
  ///   Mounts a widget tree into a <see cref="TWinControl"/> using native VCL
  ///   controls (Panel/Label/Button/Edit/ListBox). Column stacks top-down;
  ///   Row lays children left-to-right.
  /// </summary>
  TVclUiRenderer = class(TInterfacedObject, IDextUiRenderer)
  private
    FHostName: string;
    function BuildControl(AParent: TWinControl; ANode: TUiWidget;
      AHorizontal: Boolean): TControl;
  public
    procedure Mount(AHost: TObject; ARoot: TUiWidget);
    function BackendName: string;
    function Describe: string;
  end;

implementation

{ TVclUiRenderer }

function TVclUiRenderer.BackendName: string;
begin
  Result := 'vcl';
end;

function TVclUiRenderer.Describe: string;
begin
  Result := FHostName;
end;

function TVclUiRenderer.BuildControl(AParent: TWinControl; ANode: TUiWidget;
  AHorizontal: Boolean): TControl;
var
  Panel: TPanel;
  LabelCtrl: TLabel;
  ButtonCtrl: TButton;
  EditCtrl: TEdit;
  ListCtrl: TListBox;
  Index: Integer;
  Child: TControl;
  NextLeft: Integer;
  ContentHeight: Integer;
  ContentWidth: Integer;
begin
  Result := nil;
  if (AParent = nil) or (ANode = nil) then
    Exit;

  case ANode.Kind of
    uwColumn, uwRow:
      begin
        Panel := TPanel.Create(AParent);
        Panel.Parent := AParent;
        Panel.BevelOuter := bvNone;
        Panel.Caption := '';
        if AHorizontal then
        begin
          Panel.Align := alLeft;
          Panel.Width := 8;
        end
        else
        begin
          Panel.Align := alTop;
          Panel.Height := 8;
        end;

        NextLeft := 0;
        ContentHeight := 0;
        ContentWidth := 0;
        for Index := 0 to ANode.Children.Count - 1 do
        begin
          Child := BuildControl(Panel, ANode.Children[Index], ANode.Kind = uwRow);
          if Child = nil then
            Continue;
          if ANode.Kind = uwRow then
          begin
            Child.Align := alNone;
            Child.Left := NextLeft;
            Child.Top := 0;
            NextLeft := NextLeft + Child.Width + 8;
            if Child.Height > ContentHeight then
              ContentHeight := Child.Height;
            ContentWidth := NextLeft;
          end
          else
          begin
            ContentHeight := ContentHeight + Child.Height + 4;
            if Child.Width > ContentWidth then
              ContentWidth := Child.Width;
          end;
        end;

        if ANode.Kind = uwRow then
        begin
          if ContentWidth < 24 then
            ContentWidth := 24;
          if ContentHeight < 24 then
            ContentHeight := 24;
          Panel.Width := ContentWidth;
          Panel.Height := ContentHeight + 4;
        end
        else
        begin
          if ContentHeight < 24 then
            ContentHeight := 24;
          Panel.Height := ContentHeight;
        end;
        Result := Panel;
      end;

    uwText:
      begin
        LabelCtrl := TLabel.Create(AParent);
        LabelCtrl.Parent := AParent;
        LabelCtrl.Caption := ANode.Caption;
        LabelCtrl.AutoSize := True;
        if AHorizontal then
        begin
          LabelCtrl.Align := alNone;
          LabelCtrl.Width := LabelCtrl.Width + 4;
        end
        else
          LabelCtrl.Align := alTop;
        Result := LabelCtrl;
      end;

    uwButton:
      begin
        ButtonCtrl := TButton.Create(AParent);
        ButtonCtrl.Parent := AParent;
        ButtonCtrl.Caption := ANode.Caption;
        ButtonCtrl.Height := 28;
        ButtonCtrl.Width := 96;
        if ANode.ClickId <> '' then
          ButtonCtrl.Name := 'btn_' + ANode.ClickId;
        if AHorizontal then
          ButtonCtrl.Align := alNone
        else
          ButtonCtrl.Align := alTop;
        Result := ButtonCtrl;
      end;

    uwTextField:
      begin
        EditCtrl := TEdit.Create(AParent);
        EditCtrl.Parent := AParent;
        EditCtrl.Text := ANode.Caption;
        EditCtrl.Height := 24;
        EditCtrl.Width := 160;
        if ANode.Key <> '' then
          EditCtrl.Name := 'edt_' + ANode.Key;
        if AHorizontal then
          EditCtrl.Align := alNone
        else
          EditCtrl.Align := alTop;
        Result := EditCtrl;
      end;

    uwList:
      begin
        ListCtrl := TListBox.Create(AParent);
        ListCtrl.Parent := AParent;
        ListCtrl.Height := 80;
        ListCtrl.Width := 200;
        for Index := 0 to High(ANode.Items) do
          ListCtrl.Items.Add(ANode.Items[Index]);
        if AHorizontal then
          ListCtrl.Align := alNone
        else
          ListCtrl.Align := alTop;
        Result := ListCtrl;
      end;
  end;
end;

procedure TVclUiRenderer.Mount(AHost: TObject; ARoot: TUiWidget);
var
  Host: TWinControl;
  Index: Integer;
begin
  if not (AHost is TWinControl) then
    raise EArgumentException.Create('TVclUiRenderer.Mount expects a TWinControl host');
  Host := TWinControl(AHost);
  FHostName := Host.Name;
  if FHostName = '' then
    FHostName := Host.ClassName;

  for Index := Host.ControlCount - 1 downto 0 do
    Host.Controls[Index].Free;

  BuildControl(Host, ARoot, False);
end;

end.
