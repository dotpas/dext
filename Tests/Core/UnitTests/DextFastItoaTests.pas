{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
unit DextFastItoaTests;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  Dext.Assertions,
  Dext.Testing,
  Dext.Testing.Attributes,
  Dext.Core.FastItoa,
  Dext.Core.Span,
  Dext.Collections.Simd;

type
  [TestFixture('Dext FastItoa')]
  TDextFastItoaTests = class
  public
    [Test]
    procedure WritesZeroAndSmallValues;
    [Test]
    procedure WritesInt64Limits;
    [Test]
    procedure RejectsTooSmallBuffer;
    [Test]
    procedure ByteSpanTryWriteMatchesString;
    [Test]
    procedure FormatInt64Batch_WritesSeparatedDecimals;
  end;

implementation

function BytesToAscii(const ABuffer: array of Byte; ALen: Integer): string;
var
  Index: Integer;
begin
  SetLength(Result, ALen);
  for Index := 0 to ALen - 1 do
    Result[Index + 1] := Char(ABuffer[Index]);
end;

{ TDextFastItoaTests }

procedure TDextFastItoaTests.WritesZeroAndSmallValues;
begin
  Dext.Assertions.Should(TFastItoa.Int64ToString(0)).Be('0');
  Dext.Assertions.Should(TFastItoa.Int64ToString(1)).Be('1');
  Dext.Assertions.Should(TFastItoa.Int64ToString(-1)).Be('-1');
  Dext.Assertions.Should(TFastItoa.Int64ToString(42)).Be('42');
  Dext.Assertions.Should(TFastItoa.Int64ToString(100)).Be('100');
  Dext.Assertions.Should(TFastItoa.UInt64ToString(99)).Be('99');
  Dext.Assertions.Should(TFastItoa.UInt64ToString(123456789012345)).Be('123456789012345');
end;

procedure TDextFastItoaTests.WritesInt64Limits;
begin
  Dext.Assertions.Should(TFastItoa.Int64ToString(High(Int64))).Be(IntToStr(High(Int64)));
  Dext.Assertions.Should(TFastItoa.Int64ToString(Low(Int64))).Be(IntToStr(Low(Int64)));
  Dext.Assertions.Should(TFastItoa.UInt64ToString(High(UInt64))).Be(UIntToStr(High(UInt64)));
end;

procedure TDextFastItoaTests.RejectsTooSmallBuffer;
var
  Buffer: array[0..1] of Byte;
  Written: Integer;
begin
  Dext.Assertions.Should(
    TFastItoa.TryWriteInt64(12345, @Buffer[0], Length(Buffer), Written)).BeFalse;
  Dext.Assertions.Should(Written).Be(0);
end;

procedure TDextFastItoaTests.ByteSpanTryWriteMatchesString;
var
  Buffer: array[0..31] of Byte;
  Span: TByteSpan;
  Written: Integer;
begin
  Span := TByteSpan.Create(@Buffer[0], Length(Buffer));
  Dext.Assertions.Should(Span.TryWriteInt64(-9876543210, Written)).BeTrue;
  Dext.Assertions.Should(BytesToAscii(Buffer, Written)).Be('-9876543210');
  Dext.Assertions.Should(Span.TryWriteUInt64(42, Written)).BeTrue;
  Dext.Assertions.Should(BytesToAscii(Buffer, Written)).Be('42');
end;

procedure TDextFastItoaTests.FormatInt64Batch_WritesSeparatedDecimals;
var
  Values: array[0..4] of Int64;
  Dest: array[0..127] of Byte;
  Written: Integer;
begin
  Values[0] := 1;
  Values[1] := -2;
  Values[2] := 100;
  Values[3] := High(Int64);
  Values[4] := Low(Int64);
  TDextSimd.FormatInt64Batch(@Values[0], Length(Values), @Dest[0], Length(Dest),
    Ord(','), Written);
  Dext.Assertions.Should(Written > 0).BeTrue;
  Dext.Assertions.Should(BytesToAscii(Dest, Written)).Be(
    '1,-2,100,' + IntToStr(High(Int64)) + ',' + IntToStr(Low(Int64)));
end;

end.
