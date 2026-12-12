{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
unit DextAsyncSchedulerTests;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  Dext.Assertions,
  Dext.Testing,
  Dext.Testing.Attributes,
  Dext.Threading.Async.Scheduler;

type
  [TestFixture('Async Test Scheduler')]
  TDextAsyncSchedulerTests = class
  public
    [Test]
    procedure TestScheduler_RunsPostedWorkInOrder;
    [Test]
    procedure TestScheduler_DelayedWorkNeedsAdvance;
  end;

implementation

{ TDextAsyncSchedulerTests }

procedure TDextAsyncSchedulerTests.TestScheduler_RunsPostedWorkInOrder;
var
  Sched: TTestScheduler;
  Log: string;
begin
  Sched := TTestScheduler.Create;
  try
    Log := '';
    Sched.Post(procedure begin Log := Log + 'A'; end);
    Sched.Post(procedure begin Log := Log + 'B'; end);
    Dext.Assertions.Should(Sched.PendingCount).Be(2);
    Sched.RunUntilIdle;
    Dext.Assertions.Should(Log).Be('AB');
    Dext.Assertions.Should(Sched.PendingCount).Be(0);
  finally
    Sched.Free;
  end;
end;

procedure TDextAsyncSchedulerTests.TestScheduler_DelayedWorkNeedsAdvance;
var
  Sched: TTestScheduler;
  Log: string;
begin
  Sched := TTestScheduler.Create;
  try
    Log := '';
    Sched.PostDelayed(100, procedure begin Log := Log + 'late'; end);
    Sched.Post(procedure begin Log := Log + 'now'; end);
    Sched.RunUntilIdle;
    Dext.Assertions.Should(Log).Be('now');
    Dext.Assertions.Should(Sched.PendingCount).Be(1);
    Sched.AdvanceBy(100);
    Dext.Assertions.Should(Log).Be('nowlate');
    Dext.Assertions.Should(Sched.PendingCount).Be(0);
  finally
    Sched.Free;
  end;
end;

end.
