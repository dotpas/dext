{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
unit DextAsyncWhenAllTests;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.SyncObjs,
  System.Threading,
  Dext.Assertions,
  Dext.Testing,
  Dext.Testing.Attributes,
  Dext.Threading.Async;

type
  [TestFixture('Async WhenAll / WhenAny')]
  TDextAsyncWhenAllTests = class
  public
    [Test]
    procedure WhenAll_WaitsForEveryTask;
    [Test]
    procedure WhenAny_CompletesOnFirstFinisher;
    [Test]
    procedure WhenAll_EmptyCompletesImmediately;
    [Test]
    procedure WhenAllT_AggregatesResults;
    [Test]
    procedure WhenAllT_EmptyReturnsEmptyArray;
  end;

implementation

{ TDextAsyncWhenAllTests }

procedure TDextAsyncWhenAllTests.WhenAll_WaitsForEveryTask;
var
  Gate: TEvent;
  SlowDone, FastDone: Boolean;
  Slow, Fast, All: IAsyncTask;
begin
  Gate := TEvent.Create(nil, True, False, '');
  try
    SlowDone := False;
    FastDone := False;
    Slow := TAsyncTask.Run(
      procedure
      begin
        Gate.WaitFor(5000);
        SlowDone := True;
      end).Start;
    Fast := TAsyncTask.Run(
      procedure
      begin
        FastDone := True;
      end).Start;
    All := TAsyncTask.WhenAll([Fast, Slow]);
    Sleep(30);
    Dext.Assertions.Should(FastDone).BeTrue;
    Dext.Assertions.Should(SlowDone).BeFalse;
    Gate.SetEvent;
    Dext.Assertions.Should(TAsyncTask.WaitPumping(All, 5000)).BeTrue;
    Dext.Assertions.Should(SlowDone).BeTrue;
  finally
    Gate.Free;
  end;
end;

procedure TDextAsyncWhenAllTests.WhenAny_CompletesOnFirstFinisher;
var
  Gate: TEvent;
  Fast, Slow, Any: IAsyncTask;
begin
  Gate := TEvent.Create(nil, True, False, '');
  try
    Slow := TAsyncTask.Run(
      procedure
      begin
        Gate.WaitFor(5000);
      end).Start;
    Fast := TAsyncTask.Run(
      procedure
      begin
        // finishes immediately
      end).Start;
    Any := TAsyncTask.WhenAny([Slow, Fast]);
    Dext.Assertions.Should(TAsyncTask.WaitPumping(Any, 5000)).BeTrue;
    Gate.SetEvent;
    TAsyncTask.WaitPumping(Slow, 5000);
  finally
    Gate.Free;
  end;
end;

procedure TDextAsyncWhenAllTests.WhenAll_EmptyCompletesImmediately;
var
  All: IAsyncTask;
begin
  All := TAsyncTask.WhenAll([]);
  Dext.Assertions.Should(TAsyncTask.WaitPumping(All, 2000)).BeTrue;
end;

procedure TDextAsyncWhenAllTests.WhenAllT_AggregatesResults;
var
  Values: TArray<Integer>;
begin
  Values := TAsyncTask.WhenAll<Integer>([
    function: Integer begin Result := 10; end,
    function: Integer begin Result := 20; end,
    function: Integer begin Result := 30; end
  ]).Await;
  Dext.Assertions.Should(Length(Values)).Be(3);
  Dext.Assertions.Should(Values[0] + Values[1] + Values[2]).Be(60);
end;

procedure TDextAsyncWhenAllTests.WhenAllT_EmptyReturnsEmptyArray;
var
  Values: TArray<Integer>;
begin
  Values := TAsyncTask.WhenAll<Integer>([]).Await;
  Dext.Assertions.Should(Length(Values)).Be(0);
end;

end.
