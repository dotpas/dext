{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
unit DextAsyncTimeoutTests;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  Dext.Assertions,
  Dext.Testing,
  Dext.Testing.Attributes,
  Dext.Threading.Async;

type
  [TestFixture('Async Timeout')]
  TDextAsyncTimeoutTests = class
  public
    [Test]
    procedure Timeout_RaisesWhenWorkExceedsBudget;
    [Test]
    procedure Timeout_AllowsWorkThatFinishesInTime;
  end;

implementation

{ TDextAsyncTimeoutTests }

procedure TDextAsyncTimeoutTests.Timeout_RaisesWhenWorkExceedsBudget;
var
  Raised: Boolean;
begin
  Raised := False;
  try
    TAsyncTask.Run(
      procedure
      begin
        Sleep(300);
      end)
      .Timeout(40)
      .Await;
  except
    on EAsyncTimeoutException do
      Raised := True;
  end;
  Dext.Assertions.Should(Raised).BeTrue;
end;

procedure TDextAsyncTimeoutTests.Timeout_AllowsWorkThatFinishesInTime;
var
  Value: Integer;
begin
  Value := TAsyncTask.Run<Integer>(
    function: Integer
    begin
      Result := 7;
    end)
    .Timeout(1000)
    .Await;
  Dext.Assertions.Should(Value).Be(7);
end;

end.
