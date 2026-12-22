{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2025 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-12-12                                                      }
{                                                                           }
{  Deterministic async test scheduler (virtual clock + FIFO work).          }
{                                                                           }
{***************************************************************************}
unit Dext.Threading.Async.Scheduler;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  System.Threading,
  Dext.Collections;

type
  /// <summary>Schedules work for async helpers and tests.</summary>
  IAsyncScheduler = interface
    ['{A88C0101-2222-4333-8444-555566668801}']
    /// <summary>Queue work to run ASAP.</summary>
    procedure Post(const AWork: TProc);
    /// <summary>Queue work after <paramref name="ADelayMs"/> (virtual or wall).</summary>
    procedure PostDelayed(ADelayMs: Integer; const AWork: TProc);
    /// <summary>Drain ready work until idle (test schedulers).</summary>
    procedure RunUntilIdle;
    /// <summary>Number of pending (not yet executed) items.</summary>
    function PendingCount: Integer;
  end;

  /// <summary>Posts to the default thread pool (production default).</summary>
  TThreadPoolScheduler = class(TInterfacedObject, IAsyncScheduler)
  public
    procedure Post(const AWork: TProc);
    procedure PostDelayed(ADelayMs: Integer; const AWork: TProc);
    procedure RunUntilIdle;
    function PendingCount: Integer;
  end;

  /// <summary>
  ///   Deterministic FIFO scheduler with a virtual clock. Use
  ///   <see cref="AdvanceBy"/> / <see cref="RunUntilIdle"/> from tests.
  /// </summary>
  TTestScheduler = class(TInterfacedObject, IAsyncScheduler)
  private type
    TItem = record
      DueMs: Int64;
      Work: TProc;
    end;
  private
    FLock: TCriticalSection;
    FItems: IList<TItem>;
    FNowMs: Int64;
    procedure SortByDue;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Post(const AWork: TProc);
    procedure PostDelayed(ADelayMs: Integer; const AWork: TProc);
    /// <summary>Advances virtual time and runs due work.</summary>
    procedure AdvanceBy(AMs: Integer);
    /// <summary>Runs all items that are due at the current virtual time.</summary>
    procedure RunUntilIdle;
    function PendingCount: Integer;
    /// <summary>Current virtual clock in milliseconds.</summary>
    property NowMs: Int64 read FNowMs;
  end;

implementation

{ TThreadPoolScheduler }

procedure TThreadPoolScheduler.Post(const AWork: TProc);
begin
  if not Assigned(AWork) then
    Exit;
  TTask.Run(AWork);
end;

procedure TThreadPoolScheduler.PostDelayed(ADelayMs: Integer; const AWork: TProc);
begin
  if not Assigned(AWork) then
    Exit;
  TTask.Run(
    procedure
    begin
      if ADelayMs > 0 then
        Sleep(ADelayMs);
      AWork();
    end);
end;

procedure TThreadPoolScheduler.RunUntilIdle;
begin
  // Thread-pool work is not owned here; no-op.
end;

function TThreadPoolScheduler.PendingCount: Integer;
begin
  Result := 0;
end;

{ TTestScheduler }

constructor TTestScheduler.Create;
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FItems := TCollections.CreateList<TItem>;
  FNowMs := 0;
end;

destructor TTestScheduler.Destroy;
begin
  FreeAndNil(FLock);
  inherited Destroy;
end;

procedure TTestScheduler.SortByDue;
var
  I, J: Integer;
  Tmp: TItem;
begin
  for I := 0 to FItems.Count - 2 do
    for J := I + 1 to FItems.Count - 1 do
      if FItems[J].DueMs < FItems[I].DueMs then
      begin
        Tmp := FItems[I];
        FItems[I] := FItems[J];
        FItems[J] := Tmp;
      end;
end;

procedure TTestScheduler.Post(const AWork: TProc);
begin
  PostDelayed(0, AWork);
end;

procedure TTestScheduler.PostDelayed(ADelayMs: Integer; const AWork: TProc);
var
  Item: TItem;
begin
  if not Assigned(AWork) then
    Exit;
  if ADelayMs < 0 then
    ADelayMs := 0;
  FLock.Enter;
  try
    Item.DueMs := FNowMs + ADelayMs;
    Item.Work := AWork;
    FItems.Add(Item);
    SortByDue;
  finally
    FLock.Leave;
  end;
end;

procedure TTestScheduler.RunUntilIdle;
var
  Item: TItem;
  Work: TProc;
begin
  while True do
  begin
    Work := nil;
    FLock.Enter;
    try
      if FItems.Count = 0 then
        Exit;
      Item := FItems[0];
      if Item.DueMs > FNowMs then
        Exit;
      Work := Item.Work;
      FItems.Delete(0);
    finally
      FLock.Leave;
    end;
    if Assigned(Work) then
      Work();
  end;
end;

procedure TTestScheduler.AdvanceBy(AMs: Integer);
begin
  if AMs < 0 then
    AMs := 0;
  FLock.Enter;
  try
    Inc(FNowMs, AMs);
  finally
    FLock.Leave;
  end;
  RunUntilIdle;
end;

function TTestScheduler.PendingCount: Integer;
begin
  FLock.Enter;
  try
    Result := FItems.Count;
  finally
    FLock.Leave;
  end;
end;

end.
