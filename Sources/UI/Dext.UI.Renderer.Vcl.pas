{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-11-15                                                      }
{                                                                           }
{  S86 — VCL adapter for the declarative widget tree.                       }
{                                                                           }
{***************************************************************************}
unit Dext.UI.Renderer.Vcl;

{$I Dext.inc}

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
  ///   controls (Panel/Label/Button/Edit/ListBox). Aligns children top-down.
  /// </summary>
  TVclUiRenderer = class(TInterfacedObject, IDextUiRenderer)
  private
    FHostName: string;
    function BuildControl(AParent: TWinControl; ANode: TUiWidget): TControl;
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

function TVclUiRenderer.BuildControl(AParent: TWinControl; ANode: TUiWidget): TControl;
var
  Panel: TPanel;
  LabelCtrl: TLabel;
  ButtonCtrl: TButton;
  EditCtrl: TEdit;
  ListCtrl: TListBox;
  Index: Integer;
  Child: TControl;
begin
  Result := nil;
  if (AParent = nil) or (ANode = nil) then
    Exit;

  case ANode.Kind of
    uwColumn, uwRow:
      begin
        Panel := TPanel.Create(AParent);
        Panel.Parent := AParent;
        Panel.Align := alTop;
        Panel.Height := 8;
        Panel.BevelOuter := bvNone;
        Panel.Caption := '';
        if ANode.Kind = uwRow then
          Panel.Padding.SetBounds(0, 0, 0, 0);
        for Index := 0 to ANode.Children.Count - 1 do
        begin
          Child := BuildControl(Panel, ANode.Children[Index]);
          if Child <> nil then
            Panel.Height := Panel.Height + Child.Height + 4;
        end;
        if Panel.Height < 24 then
          Panel.Height := 24;
        Result := Panel;
      end;

    uwText:
      begin
        LabelCtrl := TLabel.Create(AParent);
        LabelCtrl.Parent := AParent;
        LabelCtrl.Align := alTop;
        LabelCtrl.Caption := ANode.Caption;
        LabelCtrl.AutoSize := True;
        Result := LabelCtrl;
      end;

    uwButton:
      begin
        ButtonCtrl := TButton.Create(AParent);
        ButtonCtrl.Parent := AParent;
        ButtonCtrl.Align := alTop;
        ButtonCtrl.Caption := ANode.Caption;
        ButtonCtrl.Height := 28;
        if ANode.ClickId <> '' then
          ButtonCtrl.Name := 'btn_' + ANode.ClickId;
        Result := ButtonCtrl;
      end;

    uwTextField:
      begin
        EditCtrl := TEdit.Create(AParent);
        EditCtrl.Parent := AParent;
        EditCtrl.Align := alTop;
        EditCtrl.Text := ANode.Caption;
        EditCtrl.Height := 24;
        if ANode.Key <> '' then
          EditCtrl.Name := 'edt_' + ANode.Key;
        Result := EditCtrl;
      end;

    uwList:
      begin
        ListCtrl := TListBox.Create(AParent);
        ListCtrl.Parent := AParent;
        ListCtrl.Align := alTop;
        ListCtrl.Height := 80;
        for Index := 0 to High(ANode.Items) do
          ListCtrl.Items.Add(ANode.Items[Index]);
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

  BuildControl(Host, ARoot);
end;

end.
