{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-12-12                                                      }
{                                                                           }
{  Tier 2 MVP — INotifier + memory channel.                                 }
{                                                                           }
{***************************************************************************}
unit Dext.Notifier;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  Dext.Collections;

type
  TNotifySeverity = (nsInfo, nsWarning, nsError);

  TNotifyMessage = record
    Severity: TNotifySeverity;
    Title: string;
    Body: string;
  end;

  INotifier = interface
    ['{7C060601-60E5-4B11-9C01-ABCDEF007C06}']
    procedure Notify(ASeverity: TNotifySeverity; const ATitle, ABody: string);
    function Count: Integer;
  end;

  TMemoryNotifier = class(TInterfacedObject, INotifier)
  private
    FMessages: IList<TNotifyMessage>;
  public
    constructor Create;
    procedure Notify(ASeverity: TNotifySeverity; const ATitle, ABody: string);
    function Count: Integer;
    function Messages: IList<TNotifyMessage>;
  end;

implementation

constructor TMemoryNotifier.Create;
begin
  inherited Create;
  FMessages := TCollections.CreateList<TNotifyMessage>;
end;

procedure TMemoryNotifier.Notify(ASeverity: TNotifySeverity; const ATitle, ABody: string);
var
  M: TNotifyMessage;
begin
  M.Severity := ASeverity;
  M.Title := ATitle;
  M.Body := ABody;
  FMessages.Add(M);
end;

function TMemoryNotifier.Count: Integer;
begin
  Result := FMessages.Count;
end;

function TMemoryNotifier.Messages: IList<TNotifyMessage>;
begin
  Result := FMessages;
end;

end.
