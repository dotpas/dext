# Formatação rápida de inteiros (S29)

Writers Base-100 sem alocação para inteiros em UTF-8 decimal.

`pascal
uses Dext.Core.FastItoa, Dext.Core.Span;

var
  Buffer: array[0..31] of Byte;
  Span: TByteSpan;
  Written: Integer;
begin
  Span := TByteSpan.Create(@Buffer[0], Length(Buffer));
  Span.TryWriteInt64(1234567890, Written);
  // ou
  S := TFastItoa.Int64ToString(-42);
end;
`

TIntegerToStringConverter usa FastItoa. Lote: TDextSimd.FormatInt64Batch — em AVX2 usa pipeline FastItoa desenrolado 4-wide; em ARM/NEON usa 2-wide (packing SIMD de dígitos ainda reservado).

## Gate de benchmark

Tests/Core/Dext.Core.FastItoa.Bench (Win64 Release) compara preencher um buffer UTF-8 via IntToStr+TEncoding.UTF8.GetBytes vs TryWriteInt64 em TBytes pré-alocado. Gate: ≥**3×** de tempo de parede. Medido em host AVX2: ~**10×**, 0 allocs no hot path do FastItoa.

Ver [S29](../../Specs/S29-Simd-Fast-Itoa.md).
