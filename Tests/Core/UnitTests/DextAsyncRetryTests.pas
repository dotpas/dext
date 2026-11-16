{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
unit DextAsyncRetryTests;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  Dext.Assertions,
  Dext.Testing,
  Dext.Testing.Attributes,
  Dext.Threading.Async;

type
  [TestFixture('Async Retry')]
  TDextAsyncRetryTests = class
  public
    [Test]
    procedure Retry_SucceedsAfterTransientFailures;
    [Test]
    procedure Retry_ExhaustsAttemptsAndRaises;
  end;

implementation

{ TDextAsyncRetryTests }

procedure TDextAsyncRetryTests.Retry_SucceedsAfterTransientFailures;
var
  Attempts: Integer;
  Value: Integer;
begin
  Attempts := 0;
  Value := TAsyncTask.Run<Integer>(
    function: Integer
    begin
      Inc(Attempts);
      if Attempts < 3 then
        raise EInvalidOpException.Create('transient');
      Result := 42;
    end)
    .Retry(5, 1)
    .Await;
  Dext.Assertions.Should(Value).Be(42);
  Dext.Assertions.Should(Attempts).Be(3);
end;

procedure TDextAsyncRetryTests.Retry_ExhaustsAttemptsAndRaises;
var
  Attempts: Integer;
  Raised: Boolean;
begin
  Attempts := 0;
  Raised := False;
  try
    TAsyncTask.Run(
      procedure
      begin
        Inc(Attempts);
        raise EInvalidOpException.Create('always');
      end)
      .Retry(3, 0)
      .Await;
  except
    on EInvalidOpException do
      Raised := True;
  end;
  Dext.Assertions.Should(Raised).BeTrue;
  Dext.Assertions.Should(Attempts).Be(3);
end;

end.
