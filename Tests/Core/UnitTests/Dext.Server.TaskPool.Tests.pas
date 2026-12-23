{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
unit Dext.Server.TaskPool.Tests;

interface

uses
  Dext.Testing.Attributes;

type
  /// <summary>Concurrent acquire and recycle must not share one task object.</summary>
  [TestFixture('Dext task pool')]
  TTaskPoolTests = class
  public
    [Test]
    procedure ConcurrentAcquireRecycle_KeepsEachTaskExclusive;
  end;

implementation

uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  Dext.Assertions,
  Dext.Server.TaskPool;

type
  TPoolProbe = class
  public
    InUse: Integer;
  end;

  TPoolWorker = class(TThread)
  public
    Pool: TDextTaskPool;
    Failed: string;
    procedure Execute; override;
  end;

function CreatePoolProbe: TObject;
begin
  Result := TPoolProbe.Create;
end;

procedure TPoolWorker.Execute;
var
  n: Integer;
  Probe: TPoolProbe;
begin
  try
    for n := 1 to 4000 do
    begin
      Probe := TPoolProbe(Pool.Acquire);
      if TInterlocked.CompareExchange(Probe.InUse, 1, 0) <> 0 then
        raise Exception.Create('task object was handed to two requests');
      Probe.InUse := 0;
      Pool.Recycle(Probe);
    end;
  except
    on E: Exception do
      Failed := E.ClassName + ': ' + E.Message;
  end;
end;

procedure TTaskPoolTests.ConcurrentAcquireRecycle_KeepsEachTaskExclusive;
var
  Pool: TDextTaskPool;
  Workers: array[0..7] of TPoolWorker;
  i: Integer;
begin
  Pool := TDextTaskPool.Create(CreatePoolProbe, 256);
  try
    for i := 0 to High(Workers) do
    begin
      Workers[i] := TPoolWorker.Create(True);
      Workers[i].FreeOnTerminate := False;
      Workers[i].Pool := Pool;
      Workers[i].Start;
    end;
    try
      for i := 0 to High(Workers) do
      begin
        Workers[i].WaitFor;
        Should(Workers[i].Failed).Be('');
      end;
    finally
      for i := 0 to High(Workers) do
        Workers[i].Free;
    end;
  finally
    Pool.Free;
  end;
end;

end.
