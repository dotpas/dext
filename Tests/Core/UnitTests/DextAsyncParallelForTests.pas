{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
unit DextAsyncParallelForTests;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.SyncObjs,
  Dext.Assertions,
  Dext.Testing,
  Dext.Testing.Attributes,
  Dext.Threading.Async;

type
  [TestFixture('Async Parallel For')]
  TDextAsyncParallelForTests = class
  public
    [Test]
    procedure ParallelFor_VisitsEveryIndex;
    [Test]
    procedure ParallelFor_EmptyRangeIsNoOp;
    [Test]
    procedure ParallelFor_MaxDegreeOne_IsSequential;
    [Test]
    procedure ParallelFor_MaxDegreeTwo_VisitsEveryIndex;
  end;

implementation

{ TDextAsyncParallelForTests }

procedure TDextAsyncParallelForTests.ParallelFor_VisitsEveryIndex;
var
  Hits: array[0..99] of Integer;
  I: Integer;
  Total: Integer;
begin
  for I := Low(Hits) to High(Hits) do
    Hits[I] := 0;
  TAsyncTask.&For(0, 100)
    .Process(
      procedure(Index: Integer)
      begin
        TInterlocked.Increment(Hits[Index]);
      end)
    .Await;
  Total := 0;
  for I := Low(Hits) to High(Hits) do
  begin
    Dext.Assertions.Should(Hits[I]).Be(1);
    Inc(Total, Hits[I]);
  end;
  Dext.Assertions.Should(Total).Be(100);
end;

procedure TDextAsyncParallelForTests.ParallelFor_EmptyRangeIsNoOp;
var
  Calls: Integer;
begin
  Calls := 0;
  TAsyncTask.&For(5, 5)
    .Process(
      procedure(Index: Integer)
      begin
        TInterlocked.Increment(Calls);
      end)
    .Await;
  Dext.Assertions.Should(Calls).Be(0);
end;

procedure TDextAsyncParallelForTests.ParallelFor_MaxDegreeOne_IsSequential;
var
  Last: Integer;
  Ok: Boolean;
begin
  Last := -1;
  Ok := True;
  TAsyncTask.&For(0, 50)
    .MaxDegreeOfParallelism(1)
    .Process(
      procedure(Index: Integer)
      begin
        if Index <> Last + 1 then
          Ok := False;
        Last := Index;
      end)
    .Await;
  Dext.Assertions.Should(Ok).BeTrue;
  Dext.Assertions.Should(Last).Be(49);
end;

procedure TDextAsyncParallelForTests.ParallelFor_MaxDegreeTwo_VisitsEveryIndex;
var
  Hits: array[0..39] of Integer;
  I: Integer;
begin
  for I := Low(Hits) to High(Hits) do
    Hits[I] := 0;
  TAsyncTask.&For(0, 40)
    .MaxDegreeOfParallelism(2)
    .Process(
      procedure(Index: Integer)
      begin
        TInterlocked.Increment(Hits[Index]);
      end)
    .Await;
  for I := Low(Hits) to High(Hits) do
    Dext.Assertions.Should(Hits[I]).Be(1);
end;

end.
