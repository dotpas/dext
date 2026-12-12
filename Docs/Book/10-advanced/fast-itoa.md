# Fast Integer Formatting (S29)

Zero-allocation Base-100 writers for decimal UTF-8 integers.

`pascal
uses Dext.Core.FastItoa, Dext.Core.Span;

var
  Buffer: array[0..31] of Byte;
  Span: TByteSpan;
  Written: Integer;
begin
  Span := TByteSpan.Create(@Buffer[0], Length(Buffer));
  Span.TryWriteInt64(1234567890, Written);
  // or
  S := TFastItoa.Int64ToString(-42);
end;
`

TIntegerToStringConverter uses FastItoa. Batch: TDextSimd.FormatInt64Batch — AVX2 hosts use a 4-wide unrolled FastItoa pipeline; ARM/NEON uses a 2-wide unroll (full SIMD digit packing still reserved).

## Benchmark gate

Tests/Core/Dext.Core.FastItoa.Bench (Win64 Release) compares filling a UTF-8 buffer via IntToStr+TEncoding.UTF8.GetBytes vs TryWriteInt64 into pre-sized TBytes. Gate: ≥**3×** wall time. Measured on an AVX2 host: ~**10×**, 0 hot-path allocs for FastItoa.

Note: a lone IntToStr call on modern Delphi RTL is already very fast (~8 ns); the win is avoiding the allocating encode/append path used in JSON and CSV writers.

See [S29](../../Specs/S29-Simd-Fast-Itoa.md).
