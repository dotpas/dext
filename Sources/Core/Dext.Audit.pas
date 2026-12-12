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
{  Tier 2 MVP — structured audit log sink (memory).                         }
{                                                                           }
{***************************************************************************}
unit Dext.Audit;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.Classes,
  Dext.Collections;

type
  TAuditEntry = record
    TimestampUtc: TDateTime;
    Actor: string;
    Action: string;
    Resource: string;
    Detail: string;
  end;

  IAuditLogger = interface
    ['{7C050501-50E5-4B11-9C01-ABCDEF007C05}']
    procedure Write(const AActor, AAction, AResource, ADetail: string);
    function Count: Integer;
  end;

  TMemoryAuditLogger = class(TInterfacedObject, IAuditLogger)
  private
    FEntries: IList<TAuditEntry>;
  public
    constructor Create;
    procedure Write(const AActor, AAction, AResource, ADetail: string);
    function Count: Integer;
    function Entries: IList<TAuditEntry>;
  end;

implementation

constructor TMemoryAuditLogger.Create;
begin
  inherited Create;
  FEntries := TCollections.CreateList<TAuditEntry>;
end;

procedure TMemoryAuditLogger.Write(const AActor, AAction, AResource, ADetail: string);
var
  E: TAuditEntry;
begin
  E.TimestampUtc := Now;
  E.Actor := AActor;
  E.Action := AAction;
  E.Resource := AResource;
  E.Detail := ADetail;
  FEntries.Add(E);
end;

function TMemoryAuditLogger.Count: Integer;
begin
  Result := FEntries.Count;
end;

function TMemoryAuditLogger.Entries: IList<TAuditEntry>;
begin
  Result := FEntries;
end;

end.
