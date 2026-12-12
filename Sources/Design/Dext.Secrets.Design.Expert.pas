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
{           License.                                                        }
{                                                                           }
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-12-12                                                      }
{                                                                           }
{  S95 — IDE expert: manage CredMan secrets for the active project.         }
{                                                                           }
{***************************************************************************}
unit Dext.Secrets.Design.Expert;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.Classes,
  ToolsAPI;

type
  TDextSecretsProjectMenuItem = class(TNotifierObject, IOTALocalMenu, IOTAProjectManagerMenu)
  private
    FProject: IOTAProject;
    FPosition: Integer;
  public
    constructor Create(const AProject: IOTAProject);

    function GetCaption: string;
    function GetChecked: Boolean;
    function GetEnabled: Boolean;
    function GetHelpContext: Integer;
    function GetName: string;
    function GetParent: string;
    function GetPosition: Integer;
    function GetVerb: string;
    procedure SetCaption(const Value: string);
    procedure SetChecked(Value: Boolean);
    procedure SetEnabled(Value: Boolean);
    procedure SetHelpContext(Value: Integer);
    procedure SetName(const Value: string);
    procedure SetParent(const Value: string);
    procedure SetPosition(Value: Integer);
    procedure SetVerb(const Value: string);

    function GetIsMultiSelectable: Boolean;
    procedure SetIsMultiSelectable(Value: Boolean);
    procedure Execute(const MenuContextList: IInterfaceList);
    function PreExecute(const MenuContextList: IInterfaceList): Boolean;
    function PostExecute(const MenuContextList: IInterfaceList): Boolean;
  end;

  TDextSecretsProjectMenuCreator = class(TNotifierObject, IOTAProjectMenuItemCreatorNotifier)
  public
    procedure AddMenu(const Project: IOTAProject; const IdentList: TStrings;
      const ProjectManagerMenuList: IInterfaceList; IsMultiSelect: Boolean);
  end;

procedure RegisterSecretsExpert;
procedure UnregisterSecretsExpert;
procedure ShowDextSecretsDialog(const AProject: IOTAProject);

implementation

uses
  System.IOUtils,
  System.JSON,
  System.StrUtils,
  System.UITypes,
  Vcl.Forms,
  Vcl.Controls,
  Vcl.StdCtrls,
  Vcl.ExtCtrls,
  Vcl.ComCtrls,
  Vcl.Dialogs,
  Vcl.Menus,
  Winapi.Windows,
  Dext.Secrets,
  Dext.Secrets.Windows.CredentialManager;

var
  FSecretsNotifierIndex: Integer = -1;
  FToolsMenuItem: TMenuItem = nil;

const
  cDextConfigSecretsIdKey = 'user_secrets_id';

type
  TSecretsForm = class(TForm)
  private
    FProject: IOTAProject;
    FProjectDir: string;
    FConfigPath: string;
    FStore: IDextSecretStore;

    FPanelTop: TPanel;
    FPanelEdit: TPanel;
    FPanelBottom: TPanel;
    FEditScope: TEdit;
    FBtnApplyScope: TButton;
    FListNames: TListView;
    FEditName: TEdit;
    FEditValue: TEdit;
    FChkShowValue: TCheckBox;
    FBtnSet: TButton;
    FBtnGet: TButton;
    FBtnDelete: TButton;
    FBtnRefresh: TButton;
    FBtnClose: TButton;
    FStatus: TLabel;

    function ScaleValue(AValue: Integer): Integer;
    procedure InitializeUI;
    procedure SetStatus(const Msg: string);
    function CurrentScope: string;
    procedure EnsureStore;
    procedure LoadScopeFromConfig;
    procedure SaveScopeToConfig;
    procedure RefreshList;
    procedure OnApplyScopeClick(Sender: TObject);
    procedure OnSetClick(Sender: TObject);
    procedure OnGetClick(Sender: TObject);
    procedure OnDeleteClick(Sender: TObject);
    procedure OnRefreshClick(Sender: TObject);
    procedure OnListSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
    procedure OnShowValueClick(Sender: TObject);
    procedure OnCloseClick(Sender: TObject);
  public
    constructor Create(AOwner: TComponent; const AProject: IOTAProject); reintroduce;
  end;

function SanitizeScopeCandidate(const Raw: string): string;
var
  S: string;
begin
  S := Trim(Raw);
  S := StringReplace(S, '/', '-', [rfReplaceAll]);
  S := StringReplace(S, '\', '-', [rfReplaceAll]);
  Result := S;
end;

function ProjectDextConfigPath(const Project: IOTAProject): string;
begin
  if (Project = nil) or (Project.FileName = '') then
    Exit('');
  Result := TPath.Combine(ExtractFilePath(Project.FileName),
    TPath.GetFileNameWithoutExtension(Project.FileName) + '.dext');
end;

function ReadSecretsIdFromDextConfig(const ConfigPath: string): string;
var
  JSON: TJSONObject;
  Content: string;
begin
  Result := '';
  if (ConfigPath = '') or not TFile.Exists(ConfigPath) then
    Exit;
  try
    Content := TFile.ReadAllText(ConfigPath, TEncoding.UTF8);
    JSON := TJSONObject.ParseJSONValue(Content) as TJSONObject;
    if JSON = nil then
      Exit;
    try
      if JSON.GetValue(cDextConfigSecretsIdKey) <> nil then
        Result := Trim(JSON.GetValue(cDextConfigSecretsIdKey).Value);
    finally
      JSON.Free;
    end;
  except
    Result := '';
  end;
end;

procedure WriteSecretsIdToDextConfig(const ConfigPath, ScopeId: string);
var
  JSON: TJSONObject;
  Content: string;
  Removed: TJSONPair;
begin
  if ConfigPath = '' then
    Exit;
  JSON := nil;
  try
    if TFile.Exists(ConfigPath) then
    begin
      Content := TFile.ReadAllText(ConfigPath, TEncoding.UTF8);
      JSON := TJSONObject.ParseJSONValue(Content) as TJSONObject;
    end;
    if JSON = nil then
      JSON := TJSONObject.Create;
    Removed := JSON.RemovePair(cDextConfigSecretsIdKey);
    Removed.Free;
    JSON.AddPair(cDextConfigSecretsIdKey, ScopeId);
    TFile.WriteAllText(ConfigPath, JSON.ToString, TEncoding.UTF8);
  finally
    JSON.Free;
  end;
end;

function ResolveDefaultScope(const Project: IOTAProject): string;
var
  ConfigPath: string;
  EnvId: string;
begin
  Result := '';
  if Project <> nil then
  begin
    ConfigPath := ProjectDextConfigPath(Project);
    Result := ReadSecretsIdFromDextConfig(ConfigPath);
  end;
  if Result = '' then
  begin
    EnvId := Trim(GetEnvironmentVariable('DEXT_USERSECRETS_ID'));
    if EnvId <> '' then
      Result := SanitizeScopeCandidate(EnvId);
  end;
  if (Result = '') and (Project <> nil) and (Project.FileName <> '') then
    Result := SanitizeScopeCandidate(TPath.GetFileNameWithoutExtension(Project.FileName));
  if Result = '' then
    Result := 'dext-app';
end;

procedure ShowDextSecretsDialog(const AProject: IOTAProject);
var
  Form: TSecretsForm;
begin
{$IFNDEF MSWINDOWS}
  MessageDlg('Windows Credential Manager secrets require Windows.', mtInformation, [mbOK], 0);
  Exit;
{$ENDIF}
  Form := TSecretsForm.Create(Application, AProject);
  try
    Form.ShowModal;
  finally
    Form.Free;
  end;
end;

{ TDextSecretsProjectMenuItem }

constructor TDextSecretsProjectMenuItem.Create(const AProject: IOTAProject);
begin
  inherited Create;
  FProject := AProject;
  FPosition := 55; // Near other Dext project menu items (DocExpert uses 50)
end;

function TDextSecretsProjectMenuItem.GetCaption: string;
begin
  Result := 'Dext Secrets (Credential Manager)...';
end;

function TDextSecretsProjectMenuItem.GetChecked: Boolean;
begin
  Result := False;
end;

function TDextSecretsProjectMenuItem.GetEnabled: Boolean;
begin
  Result := FProject <> nil;
end;

function TDextSecretsProjectMenuItem.GetHelpContext: Integer;
begin
  Result := 0;
end;

function TDextSecretsProjectMenuItem.GetName: string;
begin
  Result := 'DextSecretsProjectMenu';
end;

function TDextSecretsProjectMenuItem.GetParent: string;
begin
  Result := '';
end;

function TDextSecretsProjectMenuItem.GetPosition: Integer;
begin
  Result := FPosition;
end;

function TDextSecretsProjectMenuItem.GetVerb: string;
begin
  Result := GetCaption;
end;

function TDextSecretsProjectMenuItem.GetIsMultiSelectable: Boolean;
begin
  Result := False;
end;

procedure TDextSecretsProjectMenuItem.SetCaption(const Value: string); begin end;
procedure TDextSecretsProjectMenuItem.SetChecked(Value: Boolean); begin end;
procedure TDextSecretsProjectMenuItem.SetEnabled(Value: Boolean); begin end;
procedure TDextSecretsProjectMenuItem.SetHelpContext(Value: Integer); begin end;
procedure TDextSecretsProjectMenuItem.SetName(const Value: string); begin end;
procedure TDextSecretsProjectMenuItem.SetParent(const Value: string); begin end;
procedure TDextSecretsProjectMenuItem.SetPosition(Value: Integer); begin FPosition := Value; end;
procedure TDextSecretsProjectMenuItem.SetVerb(const Value: string); begin end;
procedure TDextSecretsProjectMenuItem.SetIsMultiSelectable(Value: Boolean); begin end;

function TDextSecretsProjectMenuItem.PreExecute(const MenuContextList: IInterfaceList): Boolean;
begin
  Result := True;
end;

function TDextSecretsProjectMenuItem.PostExecute(const MenuContextList: IInterfaceList): Boolean;
begin
  Result := True;
end;

procedure TDextSecretsProjectMenuItem.Execute(const MenuContextList: IInterfaceList);
begin
  ShowDextSecretsDialog(FProject);
end;

{ TDextSecretsProjectMenuCreator }

procedure TDextSecretsProjectMenuCreator.AddMenu(const Project: IOTAProject;
  const IdentList: TStrings; const ProjectManagerMenuList: IInterfaceList;
  IsMultiSelect: Boolean);
begin
  if (Project <> nil) and not IsMultiSelect then
    ProjectManagerMenuList.Add(TDextSecretsProjectMenuItem.Create(Project));
end;

{ TSecretsForm }

constructor TSecretsForm.Create(AOwner: TComponent; const AProject: IOTAProject);
begin
  inherited CreateNew(AOwner);
  FProject := AProject;
  if FProject <> nil then
  begin
    FProjectDir := ExtractFilePath(FProject.FileName);
    FConfigPath := ProjectDextConfigPath(FProject);
  end
  else
  begin
    FProjectDir := '';
    FConfigPath := '';
  end;
  BorderStyle := bsDialog;
  Position := poScreenCenter;
  Caption := 'Dext Secrets — Windows Credential Manager';
  Width := ScaleValue(560);
  Height := ScaleValue(480);
  InitializeUI;
  LoadScopeFromConfig;
  EnsureStore;
  RefreshList;
end;

function TSecretsForm.ScaleValue(AValue: Integer): Integer;
var
  PPI: Integer;
begin
  PPI := CurrentPPI;
  if PPI <= 0 then
    PPI := 96;
  Result := MulDiv(AValue, PPI, 96);
end;

procedure TSecretsForm.InitializeUI;
var
  Lbl: TLabel;
  Pad, RowH, EditH: Integer;
begin
  Pad := ScaleValue(10);
  RowH := ScaleValue(28);
  EditH := ScaleValue(24);

  FPanelTop := TPanel.Create(Self);
  FPanelTop.Parent := Self;
  FPanelTop.Align := alTop;
  FPanelTop.Height := ScaleValue(70);
  FPanelTop.BevelOuter := bvNone;

  Lbl := TLabel.Create(Self);
  Lbl.Parent := FPanelTop;
  Lbl.Left := Pad;
  Lbl.Top := Pad;
  Lbl.Caption := 'Scope Id (DEXT_USERSECRETS_ID / .dext):';

  FEditScope := TEdit.Create(Self);
  FEditScope.Parent := FPanelTop;
  FEditScope.Left := Pad;
  FEditScope.Top := Pad + ScaleValue(20);
  FEditScope.Width := ScaleValue(360);
  FEditScope.Height := EditH;

  FBtnApplyScope := TButton.Create(Self);
  FBtnApplyScope.Parent := FPanelTop;
  FBtnApplyScope.Left := Pad + ScaleValue(370);
  FBtnApplyScope.Top := Pad + ScaleValue(18);
  FBtnApplyScope.Width := ScaleValue(150);
  FBtnApplyScope.Height := EditH + ScaleValue(4);
  FBtnApplyScope.Caption := 'Apply && Save Scope';
  FBtnApplyScope.OnClick := OnApplyScopeClick;

  FPanelEdit := TPanel.Create(Self);
  FPanelEdit.Parent := Self;
  FPanelEdit.Align := alBottom;
  FPanelEdit.Height := ScaleValue(150);
  FPanelEdit.BevelOuter := bvNone;

  Lbl := TLabel.Create(Self);
  Lbl.Parent := FPanelEdit;
  Lbl.Left := Pad;
  Lbl.Top := Pad;
  Lbl.Caption := 'Name (config key, e.g. Database:Password):';

  FEditName := TEdit.Create(Self);
  FEditName.Parent := FPanelEdit;
  FEditName.Left := Pad;
  FEditName.Top := Pad + ScaleValue(18);
  FEditName.Width := ScaleValue(520);
  FEditName.Height := EditH;

  Lbl := TLabel.Create(Self);
  Lbl.Parent := FPanelEdit;
  Lbl.Left := Pad;
  Lbl.Top := Pad + RowH + ScaleValue(10);
  Lbl.Caption := 'Value:';

  FEditValue := TEdit.Create(Self);
  FEditValue.Parent := FPanelEdit;
  FEditValue.Left := Pad;
  FEditValue.Top := Pad + RowH + ScaleValue(28);
  FEditValue.Width := ScaleValue(420);
  FEditValue.Height := EditH;
  FEditValue.PasswordChar := '*';

  FChkShowValue := TCheckBox.Create(Self);
  FChkShowValue.Parent := FPanelEdit;
  FChkShowValue.Left := Pad + ScaleValue(430);
  FChkShowValue.Top := Pad + RowH + ScaleValue(30);
  FChkShowValue.Width := ScaleValue(100);
  FChkShowValue.Caption := 'Show';
  FChkShowValue.OnClick := OnShowValueClick;

  FBtnSet := TButton.Create(Self);
  FBtnSet.Parent := FPanelEdit;
  FBtnSet.Left := Pad;
  FBtnSet.Top := Pad + ScaleValue(95);
  FBtnSet.Width := ScaleValue(90);
  FBtnSet.Caption := 'Set';
  FBtnSet.OnClick := OnSetClick;

  FBtnGet := TButton.Create(Self);
  FBtnGet.Parent := FPanelEdit;
  FBtnGet.Left := Pad + ScaleValue(100);
  FBtnGet.Top := Pad + ScaleValue(95);
  FBtnGet.Width := ScaleValue(90);
  FBtnGet.Caption := 'Get';
  FBtnGet.OnClick := OnGetClick;

  FBtnDelete := TButton.Create(Self);
  FBtnDelete.Parent := FPanelEdit;
  FBtnDelete.Left := Pad + ScaleValue(200);
  FBtnDelete.Top := Pad + ScaleValue(95);
  FBtnDelete.Width := ScaleValue(90);
  FBtnDelete.Caption := 'Delete';
  FBtnDelete.OnClick := OnDeleteClick;

  FBtnRefresh := TButton.Create(Self);
  FBtnRefresh.Parent := FPanelEdit;
  FBtnRefresh.Left := Pad + ScaleValue(300);
  FBtnRefresh.Top := Pad + ScaleValue(95);
  FBtnRefresh.Width := ScaleValue(90);
  FBtnRefresh.Caption := 'Refresh';
  FBtnRefresh.OnClick := OnRefreshClick;

  FPanelBottom := TPanel.Create(Self);
  FPanelBottom.Parent := Self;
  FPanelBottom.Align := alBottom;
  FPanelBottom.Height := ScaleValue(40);
  FPanelBottom.BevelOuter := bvNone;

  FStatus := TLabel.Create(Self);
  FStatus.Parent := FPanelBottom;
  FStatus.Left := Pad;
  FStatus.Top := ScaleValue(12);
  FStatus.Width := ScaleValue(420);
  FStatus.Caption := '';

  FBtnClose := TButton.Create(Self);
  FBtnClose.Parent := FPanelBottom;
  FBtnClose.Left := ScaleValue(450);
  FBtnClose.Top := ScaleValue(6);
  FBtnClose.Width := ScaleValue(90);
  FBtnClose.Caption := 'Close';
  FBtnClose.OnClick := OnCloseClick;
  FBtnClose.ModalResult := mrOk;

  FListNames := TListView.Create(Self);
  FListNames.Parent := Self;
  FListNames.Align := alClient;
  FListNames.AlignWithMargins := True;
  FListNames.Margins.Left := Pad;
  FListNames.Margins.Right := Pad;
  FListNames.Margins.Top := ScaleValue(4);
  FListNames.Margins.Bottom := ScaleValue(4);
  FListNames.ViewStyle := vsReport;
  FListNames.ReadOnly := True;
  FListNames.RowSelect := True;
  FListNames.OnSelectItem := OnListSelect;
  with FListNames.Columns.Add do
  begin
    Caption := 'Secret name';
    Width := ScaleValue(500);
  end;
end;

procedure TSecretsForm.SetStatus(const Msg: string);
begin
  FStatus.Caption := Msg;
end;

function TSecretsForm.CurrentScope: string;
begin
  Result := SanitizeScopeCandidate(FEditScope.Text);
end;

procedure TSecretsForm.EnsureStore;
var
  Scope: string;
begin
  Scope := CurrentScope;
  if Scope = '' then
    raise EDextSecretStoreException.Create('Scope Id cannot be empty.');
  FStore := TWindowsCredentialSecretStore.Create(Scope, False);
end;

procedure TSecretsForm.LoadScopeFromConfig;
begin
  FEditScope.Text := ResolveDefaultScope(FProject);
end;

procedure TSecretsForm.SaveScopeToConfig;
var
  Scope: string;
begin
  Scope := CurrentScope;
  if (FConfigPath <> '') and (Scope <> '') then
    WriteSecretsIdToDextConfig(FConfigPath, Scope);
end;

procedure TSecretsForm.RefreshList;
var
  Names: TArray<string>;
  N: string;
  Item: TListItem;
begin
  FListNames.Items.BeginUpdate;
  try
    FListNames.Items.Clear;
    if FStore = nil then
      Exit;
    Names := FStore.ListNames;
    for N in Names do
    begin
      Item := FListNames.Items.Add;
      Item.Caption := N;
    end;
    SetStatus(Format('%d secret(s) under DextSecret/%s/', [Length(Names), FStore.GetScopeId]));
  finally
    FListNames.Items.EndUpdate;
  end;
end;

procedure TSecretsForm.OnApplyScopeClick(Sender: TObject);
begin
  try
    EnsureStore;
    SaveScopeToConfig;
    RefreshList;
    SetStatus('Scope applied. Target prefix: DextSecret/' + CurrentScope + '/');
  except
    on E: Exception do
      MessageDlg(E.Message, mtError, [mbOK], 0);
  end;
end;

procedure TSecretsForm.OnSetClick(Sender: TObject);
begin
  try
    EnsureStore;
    if Trim(FEditName.Text) = '' then
      raise EDextSecretStoreException.Create('Secret name is required.');
    FStore.SetValue(Trim(FEditName.Text), FEditValue.Text);
    RefreshList;
    SetStatus('Saved: ' + Trim(FEditName.Text));
  except
    on E: Exception do
      MessageDlg(E.Message, mtError, [mbOK], 0);
  end;
end;

procedure TSecretsForm.OnGetClick(Sender: TObject);
var
  Value: string;
begin
  try
    EnsureStore;
    if Trim(FEditName.Text) = '' then
      raise EDextSecretStoreException.Create('Secret name is required.');
    if not FStore.TryGet(Trim(FEditName.Text), Value) then
    begin
      MessageDlg('Secret not found.', mtInformation, [mbOK], 0);
      Exit;
    end;
    FEditValue.Text := Value;
    SetStatus('Loaded: ' + Trim(FEditName.Text));
  except
    on E: Exception do
      MessageDlg(E.Message, mtError, [mbOK], 0);
  end;
end;

procedure TSecretsForm.OnDeleteClick(Sender: TObject);
begin
  try
    EnsureStore;
    if Trim(FEditName.Text) = '' then
      raise EDextSecretStoreException.Create('Secret name is required.');
    if MessageDlg('Delete secret "' + Trim(FEditName.Text) + '" from Credential Manager?',
      mtConfirmation, [mbYes, mbNo], 0) <> mrYes then
      Exit;
    if FStore.Delete(Trim(FEditName.Text)) then
      SetStatus('Deleted: ' + Trim(FEditName.Text))
    else
      SetStatus('Secret was not present.');
    FEditValue.Text := '';
    RefreshList;
  except
    on E: Exception do
      MessageDlg(E.Message, mtError, [mbOK], 0);
  end;
end;

procedure TSecretsForm.OnRefreshClick(Sender: TObject);
begin
  try
    EnsureStore;
    RefreshList;
  except
    on E: Exception do
      MessageDlg(E.Message, mtError, [mbOK], 0);
  end;
end;

procedure TSecretsForm.OnListSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
begin
  if Selected and (Item <> nil) then
  begin
    FEditName.Text := Item.Caption;
    FEditValue.Text := '';
  end;
end;

procedure TSecretsForm.OnShowValueClick(Sender: TObject);
begin
  if FChkShowValue.Checked then
    FEditValue.PasswordChar := #0
  else
    FEditValue.PasswordChar := '*';
end;

procedure TSecretsForm.OnCloseClick(Sender: TObject);
begin
  Close;
end;

type
  TDextSecretsMenuActions = class
  public
    class procedure OnToolsSecretsClick(Sender: TObject);
  end;

class procedure TDextSecretsMenuActions.OnToolsSecretsClick(Sender: TObject);
var
  ModuleServices: IOTAModuleServices;
  Project: IOTAProject;
begin
  Project := nil;
  if Supports(BorlandIDEServices, IOTAModuleServices, ModuleServices) then
    Project := ModuleServices.GetActiveProject;
  ShowDextSecretsDialog(Project);
end;

procedure EnsureToolsMenu;
var
  NTAServices: INTAServices;
  ToolsMenu, DextMenu: TMenuItem;
  I: Integer;
begin
  if FToolsMenuItem <> nil then
    Exit;
  if not Supports(BorlandIDEServices, INTAServices, NTAServices) then
    Exit;
  if (NTAServices.MainMenu = nil) then
    Exit;

  ToolsMenu := nil;
  for I := 0 to NTAServices.MainMenu.Items.Count - 1 do
    if SameText(NTAServices.MainMenu.Items[I].Name, 'ToolsMenu') or
       SameText(NTAServices.MainMenu.Items[I].Caption, '&Tools') then
    begin
      ToolsMenu := NTAServices.MainMenu.Items[I];
      Break;
    end;
  if ToolsMenu = nil then
    Exit;

  DextMenu := nil;
  for I := 0 to ToolsMenu.Count - 1 do
    if SameText(ToolsMenu.Items[I].Name, 'DextToolsMenu') then
    begin
      DextMenu := ToolsMenu.Items[I];
      Break;
    end;
  if DextMenu = nil then
  begin
    DextMenu := TMenuItem.Create(ToolsMenu);
    DextMenu.Name := 'DextToolsMenu';
    DextMenu.Caption := 'Dext';
    ToolsMenu.Add(DextMenu);
  end;

  FToolsMenuItem := TMenuItem.Create(DextMenu);
  FToolsMenuItem.Name := 'DextSecretsToolsMenu';
  FToolsMenuItem.Caption := 'Secrets (Credential Manager)...';
  FToolsMenuItem.OnClick := TDextSecretsMenuActions.OnToolsSecretsClick;
  DextMenu.Add(FToolsMenuItem);
end;

procedure RemoveToolsMenu;
begin
  if FToolsMenuItem <> nil then
  begin
    FToolsMenuItem.Free;
    FToolsMenuItem := nil;
  end;
end;

procedure RegisterSecretsExpert;
var
  ProjectManager: IOTAProjectManager;
begin
  if FSecretsNotifierIndex = -1 then
  begin
    if Supports(BorlandIDEServices, IOTAProjectManager, ProjectManager) then
      FSecretsNotifierIndex := ProjectManager.AddMenuItemCreatorNotifier(
        TDextSecretsProjectMenuCreator.Create);
  end;
  EnsureToolsMenu;
end;

procedure UnregisterSecretsExpert;
var
  ProjectManager: IOTAProjectManager;
begin
  RemoveToolsMenu;
  if FSecretsNotifierIndex <> -1 then
  begin
    if Supports(BorlandIDEServices, IOTAProjectManager, ProjectManager) then
      ProjectManager.RemoveMenuItemCreatorNotifier(FSecretsNotifierIndex);
    FSecretsNotifierIndex := -1;
  end;
end;

end.
