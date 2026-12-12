{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (c) 2024 Dext Framework                               }
{                                                                           }
{           https://github.com/dext-framework/dext                          }
{                                                                           }
{***************************************************************************}
{                                                                           }
{  Licensed under the Apache License, Version 2.0 (the "License");          }
{  you may not use this file except in compliance with the License.         }
{  You may obtain a copy of the License at                                  }
{                                                                           }
{      http://www.apache.org/licenses/LICENSE-2.0                           }
{                                                                           }
{  Unless required by applicable law or agreed to in writing, software      }
{  distributed under the License is distributed on an "AS IS" BASIS,        }
{  WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied. }
{  See the License for the specific language governing permissions and      }
{  limitations under the License.                                           }
{                                                                           }
{***************************************************************************}

unit Dext.Testing.Design.Expert;

interface

uses
  System.SysUtils,
  System.Classes,
  Dext.Collections,
  ToolsAPI,
  Vcl.Menus;

type
  { IDE Notifier to handle Auto-Run after compiles }
  TDextTestRunnerIDENotifier = class(TNotifierObject, IOTAIDENotifier)
  public
    procedure FileNotification(NotifyCode: TOTAFileNotification; const FileName: string; var CanModify: Boolean);
    procedure BeforeCompile(const Project: IOTAProject; var CanCompile: Boolean); overload;
    procedure AfterCompile(Succeeded: Boolean); overload;
    procedure BeforeCompile(const Project: IOTAProject; IsCodeInsight: Boolean; var CanCompile: Boolean); overload;
    procedure AfterCompile(Succeeded: Boolean; IsCodeInsight: Boolean); overload;
  end;

  { Module Notifier to handle File Save events }
  TDextModuleNotifier = class(TNotifierObject, IOTAModuleNotifier)
  private
    FFileName: string;
  protected
    { IOTANotifier }
    procedure AfterSave;
    procedure BeforeSave;
    procedure Destroyed;
    procedure Modified;
    { IOTAModuleNotifier }
    function CheckOverwrite: Boolean;
    procedure ModuleRenamed(const NewName: string);
  public
    constructor Create(const AFileName: string);
    destructor Destroy; override;
  end;

  TModuleNotifierInfo = record
    FileName: string;
    NotifierIndex: Integer;
  end;

procedure RegisterExpert;
procedure AttachNotifiersToOpenModules;
procedure ApplyDextTestExplorerEnabledState(AEnabled: Boolean);

implementation

uses
  Winapi.Windows,
  Vcl.Forms,
  Vcl.ExtCtrls,
  Dext.Testing.Design.ExpertTrace,
  Dext.Testing.Design.Server,
  Dext.Testing.Design.DockableForm,
  Dext.Testing.Design.Gutter,
  Dext.Testing.Design.Coverage;

procedure LogExpert(const AMsg: string);
begin
  ExpertTrace('[Expert] ' + AMsg);
  LogToFile('[Expert] ' + AMsg);
end;

type
  // A TComponent so it can receive FreeNotification from the menu item.
  // Once the item sits under Tools, the IDE destroys it together with its
  // menu on shutdown, before our finalization runs. Without the notification
  // FTestExplorerMenu would still point at freed memory there.
  TDextMenuHelper = class(TComponent)
  protected
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  public
    procedure OnMenuClick(Sender: TObject);
    procedure OnMenuWatchTimer(Sender: TObject);
  end;

var
  FNotifierIndex: Integer = -1;
  FTestExplorerMenu: TMenuItem = nil;
  FMenuHelper: TDextMenuHelper = nil;
  FAttachedNotifiers: TList<TModuleNotifierInfo> = nil;
  FMenuWatchTimer: TTimer = nil;
  FMenuWatchTicks: Integer = 0;

procedure TDextMenuHelper.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited;
  if (Operation = opRemove) and (AComponent = FTestExplorerMenu) then
    FTestExplorerMenu := nil;
end;

procedure TDextMenuHelper.OnMenuClick(Sender: TObject);
begin
  ShowDextTestExplorer;
end;

function MenuStillAttached: Boolean;
begin
  Result := Assigned(FTestExplorerMenu) and (FTestExplorerMenu.Parent <> nil);
end;

procedure SetupMenus;
var
  NtaServices: INTAServices;
begin
  { BPL Register runs late — LToolsMenu.Add sticks.
    Expert DLL InitWizard runs early — IDE rebuilds Tools and wipes manual Add.
    Use INTAServices.AddActionMenu (child of ToolsMenu) so the IDE owns the slot. }
  if MenuStillAttached then
  begin
    LogExpert('SetupMenus: already attached under ' + FTestExplorerMenu.Parent.Name);
    Exit;
  end;

  LogExpert('SetupMenus: Creating menu item via AddActionMenu');

  if not Assigned(BorlandIDEServices) then
  begin
    LogExpert('SetupMenus: BorlandIDEServices is nil');
    Exit;
  end;

  if not Supports(BorlandIDEServices, INTAServices, NtaServices) then
  begin
    LogExpert('SetupMenus: INTAServices not available');
    Exit;
  end;

  if FMenuHelper = nil then
    FMenuHelper := TDextMenuHelper.Create(nil);

  if Assigned(FTestExplorerMenu) then
  begin
    { Detached by an IDE menu rebuild but still alive: if the IDE had destroyed
      it, the free notification would already have cleared the reference. }
    LogExpert('SetupMenus: previous menu orphaned; creating a new item');
    FreeAndNil(FTestExplorerMenu);
  end;

  FTestExplorerMenu := TMenuItem.Create(nil);
  FTestExplorerMenu.FreeNotification(FMenuHelper);
  FTestExplorerMenu.Name := 'DextTestExplorerMenuItem';
  FTestExplorerMenu.Caption := 'Dext Test Explorer';
  FTestExplorerMenu.OnClick := FMenuHelper.OnMenuClick;

  { Name, Action=nil, Item, InsertAdjacent=False, InsertChild=True → under Tools. }
  NtaServices.AddActionMenu('ToolsMenu', nil, FTestExplorerMenu, False, True);
  LogExpert(Format('SetupMenus: AddActionMenu done; Parent=%s',
    [BoolToStr(Assigned(FTestExplorerMenu.Parent), True)]));
  if Assigned(FTestExplorerMenu.Parent) then
    LogExpert('SetupMenus: parent name=' + FTestExplorerMenu.Parent.Name);
end;

procedure TDextMenuHelper.OnMenuWatchTimer(Sender: TObject);
begin
  Inc(FMenuWatchTicks);
  if MenuStillAttached then
  begin
    LogExpert('MenuWatch: still attached (tick ' + IntToStr(FMenuWatchTicks) + ')');
    if FMenuWatchTicks >= 8 then
    begin
      FreeAndNil(FMenuWatchTimer);
      LogExpert('MenuWatch: stopped (menu stable)');
    end;
    Exit;
  end;

  LogExpert('MenuWatch: menu missing — re-adding (tick ' + IntToStr(FMenuWatchTicks) + ')');
  try
    SetupMenus;
  except
    on E: Exception do
      LogExpert('MenuWatch EXCEPTION: ' + E.Message);
  end;

  if FMenuWatchTicks >= 15 then
  begin
    FreeAndNil(FMenuWatchTimer);
    LogExpert('MenuWatch: gave up after 15 ticks');
  end;
end;

procedure StartMenuWatch;
begin
  if Assigned(FMenuWatchTimer) then
    Exit;
  if FMenuHelper = nil then
    FMenuHelper := TDextMenuHelper.Create(nil);
  FMenuWatchTicks := 0;
  FMenuWatchTimer := TTimer.Create(nil);
  FMenuWatchTimer.Interval := 2000;
  FMenuWatchTimer.OnTimer := FMenuHelper.OnMenuWatchTimer;
  FMenuWatchTimer.Enabled := True;
  LogExpert('MenuWatch: started (2s interval)');
end;

procedure RemoveMenus;
begin
  LogExpert('RemoveMenus: Removing menu item');
  FreeAndNil(FMenuWatchTimer);
  // Still assigned only if the IDE has not destroyed the item already
  // (e.g. the package is being uninstalled while the IDE keeps running).
  if Assigned(FTestExplorerMenu) then
  begin
    try
      FTestExplorerMenu.Free;
    except
    end;
    FTestExplorerMenu := nil;
  end;
  if Assigned(FMenuHelper) then
  begin
    FMenuHelper.Free;
    FMenuHelper := nil;
  end;
end;

function IsSourceModuleForRunOnSave(const AFileName: string): Boolean;
var
  Ext: string;
begin
  Ext := ExtractFileExt(AFileName);
  Result := SameText(Ext, '.pas') or SameText(Ext, '.cpp') or SameText(Ext, '.h') or
    SameText(Ext, '.hpp') or SameText(Ext, '.cc') or SameText(Ext, '.cxx') or
    SameText(Ext, '.dpr') or SameText(Ext, '.dpk');
end;

procedure AttachNotifierToModule(const AFileName: string);
var
  ModuleServices: IOTAModuleServices;
  Module: IOTAModule;
  NotifierIndex: Integer;
  Info: TModuleNotifierInfo;
  i: Integer;
begin
  if not IsDextTestExplorerEnabled then
    Exit;
  { Was .pas-only — C++Builder saves never reached AfterSave / Run on Save. Not a DLL limit. }
  if not IsSourceModuleForRunOnSave(AFileName) then Exit;
  if not Assigned(FAttachedNotifiers) then Exit;
  LogExpert('AttachNotifierToModule: ' + AFileName);

  // Check if already attached
  for i := 0 to FAttachedNotifiers.Count - 1 do
    if SameText(FAttachedNotifiers[i].FileName, AFileName) then Exit;
  
  if Supports(BorlandIDEServices, IOTAModuleServices, ModuleServices) then
  begin
    Module := ModuleServices.FindModule(AFileName);
    if Assigned(Module) then
    begin
      NotifierIndex := Module.AddNotifier(TDextModuleNotifier.Create(AFileName));
      Info.FileName := AFileName;
      Info.NotifierIndex := NotifierIndex;
      FAttachedNotifiers.Add(Info);
    end;
  end;
end;

procedure AttachNotifiersToOpenModules;
var
  ModuleServices: IOTAModuleServices;
  Module: IOTAModule;
  i: Integer;
begin
  if not IsDextTestExplorerEnabled then
    Exit;
  if Supports(BorlandIDEServices, IOTAModuleServices, ModuleServices) then
  begin
    for i := 0 to ModuleServices.ModuleCount - 1 do
    begin
      Module := ModuleServices.Modules[i];
      if Assigned(Module) then
        AttachNotifierToModule(Module.FileName);
    end;
  end;
end;

procedure RemoveAllModuleNotifiers;
var
  ModuleServices: IOTAModuleServices;
  Module: IOTAModule;
  i: Integer;
begin
  if not Assigned(FAttachedNotifiers) then Exit;
  if not Supports(BorlandIDEServices, IOTAModuleServices, ModuleServices) then Exit;
  LogExpert('RemoveAllModuleNotifiers: Removing ' + FAttachedNotifiers.Count.ToString + ' notifiers');
  
  for i := FAttachedNotifiers.Count - 1 downto 0 do
  begin
    try
      Module := ModuleServices.FindModule(FAttachedNotifiers[i].FileName);
      if Assigned(Module) then
        Module.RemoveNotifier(FAttachedNotifiers[i].NotifierIndex);
    except
      // Ignore exceptions on cleanup
    end;
  end;
  FAttachedNotifiers.Clear;
end;

procedure OnDextEnabledChanged(AEnabled: Boolean);
begin
  if AEnabled then
  begin
    LogExpert('ApplyEnabled: ON — gutter + module notifiers');
    try
      RegisterGutterVisualizer;
    except
    end;
    AttachNotifiersToOpenModules;
  end
  else
  begin
    LogExpert('ApplyEnabled: OFF — remove module notifiers + gutter');
    RemoveAllModuleNotifiers;
    try
      UnregisterGutterVisualizer;
    except
    end;
  end;
end;

procedure ApplyDextTestExplorerEnabledState(AEnabled: Boolean);
begin
  SetDextTestExplorerEnabled(AEnabled);
end;

procedure RegisterExpert;
var
  OtaServices: IOTAServices;
begin
  LoadDextTestExplorerEnabledFromIni;
  SetDextEnabledChangedHook(OnDextEnabledChanged);
  LogExpert('RegisterExpert: begin');
  LogExpert(Format('RegisterExpert: Enabled=%s BorlandIDEServices=%s',
    [BoolToStr(IsDextTestExplorerEnabled, True),
     BoolToStr(Assigned(BorlandIDEServices), True)]));
  if FNotifierIndex = -1 then
  begin
    if Supports(BorlandIDEServices, IOTAServices, OtaServices) then
    begin
      FNotifierIndex := OtaServices.AddNotifier(TDextTestRunnerIDENotifier.Create);
      LogExpert('RegisterExpert: IDE notifier index=' + IntToStr(FNotifierIndex));
    end
    else
      LogExpert('RegisterExpert: IOTAServices not available');
  end
  else
    LogExpert('RegisterExpert: notifier already registered');

  LogExpert('RegisterExpert: SetupMenus');
  SetupMenus;
  StartMenuWatch;
  LogExpert('RegisterExpert: RegisterDockableForm');
  RegisterDockableForm;
  { Gutter / module notifiers only when enabled — disabled must be inert for IDE open. }
  if IsDextTestExplorerEnabled then
  begin
    LogExpert('RegisterExpert: RegisterGutterVisualizer');
    RegisterGutterVisualizer;
    LogExpert('RegisterExpert: AttachNotifiersToOpenModules');
    AttachNotifiersToOpenModules;
  end
  else
    LogExpert('RegisterExpert: skipped gutter/notifiers (disabled in ini)');
  LogExpert('RegisterExpert: done');
end;

{ TDextTestRunnerIDENotifier }

procedure TDextTestRunnerIDENotifier.AfterCompile(Succeeded: Boolean);
begin
  if not IsDextTestExplorerEnabled then
    Exit;
  LogExpert('AfterCompile: Compilation finished. Success = ' + BoolToStr(Succeeded, True));
  if Assigned(FormDextTestRunner) then
    FormDextTestRunner.NotifyCompileComplete(Succeeded);
end;

procedure TDextTestRunnerIDENotifier.AfterCompile(Succeeded, IsCodeInsight: Boolean);
begin
  { Code Insight / background parse must not drive Run All — it clears FWaitingForCompile
    before the real project build finishes (common with C++Builder). }
  if IsCodeInsight then
  begin
    LogExpert('AfterCompile: ignored (CodeInsight)');
    Exit;
  end;
  AfterCompile(Succeeded);
end;

procedure TDextTestRunnerIDENotifier.BeforeCompile(const Project: IOTAProject; var CanCompile: Boolean);
begin
end;

procedure TDextTestRunnerIDENotifier.BeforeCompile(const Project: IOTAProject; IsCodeInsight: Boolean; var CanCompile: Boolean);
begin
end;

function OtaFileNotifyName(NotifyCode: TOTAFileNotification): string;
begin
  case NotifyCode of
    ofnFileOpening: Result := 'FileOpening';
    ofnFileOpened: Result := 'FileOpened';
    ofnFileClosing: Result := 'FileClosing';
    ofnActiveProjectChanged: Result := 'ActiveProjectChanged';
    ofnProjectDesktopLoad: Result := 'ProjectDesktopLoad';
    ofnProjectDesktopSave: Result := 'ProjectDesktopSave';
    ofnBeginProjectGroupOpen: Result := 'BeginProjectGroupOpen';
    ofnEndProjectGroupOpen: Result := 'EndProjectGroupOpen';
    ofnBeginProjectGroupClose: Result := 'BeginProjectGroupClose';
    ofnEndProjectGroupClose: Result := 'EndProjectGroupClose';
  else
    Result := 'Notify' + IntToStr(Ord(NotifyCode));
  end;
end;

procedure TDextTestRunnerIDENotifier.FileNotification(NotifyCode: TOTAFileNotification; const FileName: string; var CanModify: Boolean);
var
  Surface: string;
begin
  { Do not assign CanModify — never veto IDE open. }
  if not IsDextTestExplorerEnabled then
    Exit;

  if Assigned(FormDextTestRunner) then
    Surface := Format(' visible=%s showing=%s floating=%s',
      [BoolToStr(FormDextTestRunner.Visible, True),
       BoolToStr(FormDextTestRunner.Showing, True),
       BoolToStr(FormDextTestRunner.Floating, True)])
  else
    Surface := ' form=nil';
  { Per-file open/close floods the log; project and desktop events are the ones that repaint. }
  if not (NotifyCode in [ofnFileOpening, ofnFileOpened, ofnFileClosing]) or
     SameText(ExtractFileExt(FileName), '.cbproj') or
     SameText(ExtractFileExt(FileName), '.dproj') or
     SameText(ExtractFileExt(FileName), '.groupproj') then
    LogExpert('FileNotification: ' + OtaFileNotifyName(NotifyCode) + ' ' + FileName + Surface);

  { Do not AttachNotifier on ofnFileOpened — C++ MainSource open is aborted when
    experts touch modules during Opening/Opened. Run-on-Save uses edit-view AfterSave. }

  if not Assigned(FormDextTestRunner) then
    Exit;

  { Refresh project combo only after a group finishes opening — never on
    ofnFileOpened, and never on close. EndProjectGroupClose walks a dying
    IOTAProjectGroup and the queued refresh re-enters DoHide (IDE stays up). }
  if (NotifyCode = ofnActiveProjectChanged) or
     (NotifyCode = ofnEndProjectGroupOpen) then
  begin
    LogExpert('FileNotification: queue RefreshProjects for ' + FileName);
    if IsTestingDesignShuttingDown then
      Exit;
    TThread.ForceQueue(nil, TThreadProcedure(procedure
      begin
        if IsTestingDesignShuttingDown or not IsDextTestExplorerEnabled then
          Exit;
        if Assigned(FormDextTestRunner) and not (csDestroying in FormDextTestRunner.ComponentState) then
          FormDextTestRunner.RefreshProjects;
      end));
  end;
end;

{ TDextModuleNotifier }

constructor TDextModuleNotifier.Create(const AFileName: string);
begin
  inherited Create;
  FFileName := AFileName;
end;

destructor TDextModuleNotifier.Destroy;
begin
  inherited Destroy;
end;

procedure TDextModuleNotifier.AfterSave;
begin
  if not IsDextTestExplorerEnabled then
    Exit;
  LogExpert('AfterSave: ' + FFileName);
  if Assigned(FormDextTestRunner) then
    FormDextTestRunner.HandleFileSaved(FFileName)
  else
    LogExpert('AfterSave: FormDextTestRunner is nil (open Test Explorer once)');
end;

procedure TDextModuleNotifier.BeforeSave;
begin
end;

procedure TDextModuleNotifier.Destroyed;
var
  i: Integer;
begin
  // The module is being destroyed, so we don't need to call RemoveNotifier anymore.
  // We just remove it from our FAttachedNotifiers tracking list.
  if Assigned(FAttachedNotifiers) then
  begin
    for i := FAttachedNotifiers.Count - 1 downto 0 do
    begin
      if SameText(FAttachedNotifiers[i].FileName, FFileName) then
      begin
        FAttachedNotifiers.Delete(i);
        Break;
      end;
    end;
  end;
end;

procedure TDextModuleNotifier.Modified;
begin
end;

function TDextModuleNotifier.CheckOverwrite: Boolean;
begin
  Result := True;
end;

procedure TDextModuleNotifier.ModuleRenamed(const NewName: string);
var
  i: Integer;
  Info: TModuleNotifierInfo;
begin
  if Assigned(FAttachedNotifiers) then
  begin
    for i := 0 to FAttachedNotifiers.Count - 1 do
    begin
      if SameText(FAttachedNotifiers[i].FileName, FFileName) then
      begin
        Info := FAttachedNotifiers[i];
        Info.FileName := NewName;
        FAttachedNotifiers[i] := Info;
        Break;
      end;
    end;
  end;
  FFileName := NewName;
end;

initialization
  LogExpert('Unit initialization: creating notifiers list');
  FAttachedNotifiers := TList<TModuleNotifierInfo>.Create;

finalization
  LogExpert('Unit finalization: package unloading/uninstalling');
  BeginTestingDesignShutdown;
  if Assigned(BorlandIDEServices) then
  begin
    RemoveAllModuleNotifiers;
    if FNotifierIndex <> -1 then
    begin
      LogExpert('Unit finalization: removing IDE notifier');
      try
        (BorlandIDEServices as IOTAServices).RemoveNotifier(FNotifierIndex);
      except
      end;
      FNotifierIndex := -1;
    end;
  end;
  RemoveMenus;
  LogExpert('Unit finalization: unregistering dockable form');
  UnregisterDockableForm;
  LogExpert('Unit finalization: unregistering gutter visualizer');
  UnregisterGutterVisualizer;
  FAttachedNotifiers.Free;
  LogExpert('Unit finalization: complete');

end.
