{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
unit Dext.Server.TaskPool;

interface

uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs;

type
  /// <summary>Creates one object when the idle pool is empty.</summary>
  TDextTaskPoolCreate = function: TObject;

  /// <summary>
  ///   Idle object pool shared by the I/O thread and the executor threads.
  ///   Acquire and Recycle take the same lock, so one object cannot be handed
  ///   to two requests at the same time.
  /// </summary>
  TDextTaskPool = class
  private
    FItems: TList;
    FLock: TCriticalSection;
    FCreate: TDextTaskPoolCreate;
    FMaxIdle: Integer;
  public
    constructor Create(ACreate: TDextTaskPoolCreate; AMaxIdle: Integer);
    destructor Destroy; override;
    function Acquire: TObject;
    procedure Recycle(AItem: TObject);
    function IdleCount: Integer;
  end;

implementation

constructor TDextTaskPool.Create(ACreate: TDextTaskPoolCreate; AMaxIdle: Integer);
begin
  inherited Create;
  FCreate := ACreate;
  FMaxIdle := AMaxIdle;
  FItems := TList.Create;
  FLock := TCriticalSection.Create;
end;

destructor TDextTaskPool.Destroy;
var
  i: Integer;
begin
  if FItems <> nil then
  begin
    FLock.Enter;
    try
      for i := 0 to FItems.Count - 1 do
        TObject(FItems[i]).Free;
      FItems.Clear;
    finally
      FLock.Leave;
    end;
    FItems.Free;
  end;
  FLock.Free;
  inherited Destroy;
end;

function TDextTaskPool.Acquire: TObject;
begin
  FLock.Enter;
  try
    if FItems.Count > 0 then
    begin
      Result := TObject(FItems.Last);
      FItems.Delete(FItems.Count - 1);
    end
    else
      Result := nil;
  finally
    FLock.Leave;
  end;
  if Result = nil then
    Result := FCreate();
end;

procedure TDextTaskPool.Recycle(AItem: TObject);
var
  Keep: Boolean;
begin
  if AItem = nil then
    Exit;
  Keep := False;
  FLock.Enter;
  try
    if FItems.Count < FMaxIdle then
    begin
      FItems.Add(AItem);
      Keep := True;
    end;
  finally
    FLock.Leave;
  end;
  if not Keep then
    AItem.Free;
end;

function TDextTaskPool.IdleCount: Integer;
begin
  FLock.Enter;
  try
    Result := FItems.Count;
  finally
    FLock.Leave;
  end;
end;

end.
