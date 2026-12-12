{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-11-15                                                      }
{                                                                           }
{  S29 — Zero-allocation Base-100 integer → decimal UTF-8 writers.          }
{                                                                           }
{***************************************************************************}
unit Dext.Core.FastItoa;

{$I Dext.inc}

interface

uses
  System.SysUtils;

type
  /// <summary>
  ///   Fast scalar integer-to-decimal UTF-8 writers (Base-100 digit pairs).
  ///   Writes into caller buffers — no managed string allocation on the hot path.
  /// </summary>
  TFastItoa = class
  public
    /// <summary>
    ///   Writes <paramref name="AValue"/> as decimal ASCII/UTF-8 into
    ///   <paramref name="ADest"/>. Returns <c>False</c> if the buffer is too small.
    /// </summary>
    class function TryWriteUInt64(AValue: UInt64; ADest: PByte; ADestLen: Integer;
      out ABytesWritten: Integer): Boolean; static;
    /// <summary>Signed variant; prefixes <c>-</c> for negatives (incl. Int64.MinValue).</summary>
    class function TryWriteInt64(AValue: Int64; ADest: PByte; ADestLen: Integer;
      out ABytesWritten: Integer): Boolean; static;
    /// <summary>Convenience: returns a Delphi string (allocates once).</summary>
    class function UInt64ToString(AValue: UInt64): string; static;
    class function Int64ToString(AValue: Int64): string; static;
    /// <summary>
    ///   Reports SIMD gate for itoa pipelines (<c>avx2</c>/<c>neon</c>/<c>scalar</c>).
    ///   AVX2/NEON digit pipelines live in <c>Dext.Collections.Simd</c>; this is the
    ///   capability probe used by micro-benches.
    /// </summary>
    class function SimdBackendName: string; static;
    /// <summary>Same as TryWriteUInt64; reserved hook for future AVX2 digit emit.</summary>
    class function TryWriteUInt64Simd(AValue: UInt64; ADest: PByte; ADestLen: Integer;
      out ABytesWritten: Integer): Boolean; static;
  end;

implementation

const
  /// <summary>
  ///   Little-endian Word pairs for '00'..'99' (low byte = tens, high = ones).
  /// </summary>
  CDigits100: array[0..99] of Word = (
    $3030, $3130, $3230, $3330, $3430, $3530, $3630, $3730, $3830, $3930,
    $3031, $3131, $3231, $3331, $3431, $3531, $3631, $3731, $3831, $3931,
    $3032, $3132, $3232, $3332, $3432, $3532, $3632, $3732, $3832, $3932,
    $3033, $3133, $3233, $3333, $3433, $3533, $3633, $3733, $3833, $3933,
    $3034, $3134, $3234, $3334, $3434, $3534, $3634, $3734, $3834, $3934,
    $3035, $3135, $3235, $3335, $3435, $3535, $3635, $3735, $3835, $3935,
    $3036, $3136, $3236, $3336, $3436, $3536, $3636, $3736, $3836, $3936,
    $3037, $3137, $3237, $3337, $3437, $3537, $3637, $3737, $3837, $3937,
    $3038, $3138, $3238, $3338, $3438, $3538, $3638, $3738, $3838, $3938,
    $3039, $3139, $3239, $3339, $3439, $3539, $3639, $3739, $3839, $3939
  );

function DivU100(AValue: UInt64; out ARemainder: Integer): UInt64; inline;
begin
  { Compiler emits multiplicative inverse for div 100 on modern targets. }
  Result := AValue div 100;
  ARemainder := Integer(AValue - Result * 100);
end;

{ TFastItoa }

class function TFastItoa.TryWriteUInt64(AValue: UInt64; ADest: PByte; ADestLen: Integer;
  out ABytesWritten: Integer): Boolean;
var
  Buffer: array[0..19] of Byte;
  Index: Integer;
  Quotient: UInt64;
  Remainder: Integer;
  Digits: Integer;
  Src: PByte;
begin
  ABytesWritten := 0;
  if (ADest = nil) or (ADestLen <= 0) then
    Exit(False);

  if AValue = 0 then
  begin
    if ADestLen < 1 then
      Exit(False);
    ADest^ := Ord('0');
    ABytesWritten := 1;
    Exit(True);
  end;

  Index := 20;
  Quotient := AValue;
  while Quotient >= 100 do
  begin
    Quotient := DivU100(Quotient, Remainder);
    Dec(Index, 2);
    PWord(@Buffer[Index])^ := CDigits100[Remainder];
  end;

  if Quotient >= 10 then
  begin
    Dec(Index, 2);
    PWord(@Buffer[Index])^ := CDigits100[Integer(Quotient)];
  end
  else
  begin
    Dec(Index);
    Buffer[Index] := Byte(Ord('0') + Integer(Quotient));
  end;

  Digits := 20 - Index;
  if Digits > ADestLen then
    Exit(False);

  Src := @Buffer[Index];
  Move(Src^, ADest^, Digits);
  ABytesWritten := Digits;
  Result := True;
end;

class function TFastItoa.TryWriteInt64(AValue: Int64; ADest: PByte; ADestLen: Integer;
  out ABytesWritten: Integer): Boolean;
var
  Unsigned: UInt64;
  Written: Integer;
begin
  ABytesWritten := 0;
  if AValue < 0 then
  begin
    if (ADest = nil) or (ADestLen < 2) then
      Exit(False);
    { Int64.MinValue: -Value overflows; use two's-complement magnitude. }
    Unsigned := UInt64(-(AValue + 1)) + 1;
    ADest^ := Ord('-');
    if not TryWriteUInt64(Unsigned, ADest + 1, ADestLen - 1, Written) then
      Exit(False);
    ABytesWritten := Written + 1;
    Exit(True);
  end;
  Result := TryWriteUInt64(UInt64(AValue), ADest, ADestLen, ABytesWritten);
end;

class function TFastItoa.UInt64ToString(AValue: UInt64): string;
var
  Buffer: array[0..19] of Byte;
  Written: Integer;
  Index: Integer;
begin
  if not TryWriteUInt64(AValue, @Buffer[0], Length(Buffer), Written) then
    Exit(UIntToStr(AValue));
  SetLength(Result, Written);
  for Index := 0 to Written - 1 do
    Result[Index + 1] := Char(Buffer[Index]);
end;

class function TFastItoa.Int64ToString(AValue: Int64): string;
var
  Buffer: array[0..20] of Byte;
  Written: Integer;
  Index: Integer;
begin
  if not TryWriteInt64(AValue, @Buffer[0], Length(Buffer), Written) then
    Exit(IntToStr(AValue));
  SetLength(Result, Written);
  for Index := 0 to Written - 1 do
    Result[Index + 1] := Char(Buffer[Index]);
end;

class function TFastItoa.SimdBackendName: string;
begin
  { Batch AVX2/NEON digit pipelines live in Dext.Collections.Simd.FormatInt64Batch.
    Probe stays light here to avoid a circular unit dependency. }
{$IF defined(MSWINDOWS) and (defined(CPUX86) or defined(CPUX64))}
  Result := 'avx2-capable-host'; // actual gate evaluated in TDextSimd.Capability
{$ELSEIF defined(CPUARM) or defined(CPUARM64)}
  Result := 'neon-capable-host';
{$ELSE}
  Result := 'scalar';
{$ENDIF}
end;

class function TFastItoa.TryWriteUInt64Simd(AValue: UInt64; ADest: PByte;
  ADestLen: Integer; out ABytesWritten: Integer): Boolean;
begin
  // Digit emit remains scalar FastItoa; AVX2 accelerates batch Digits in Simd unit.
  Result := TryWriteUInt64(AValue, ADest, ADestLen, ABytesWritten);
end;

end.
