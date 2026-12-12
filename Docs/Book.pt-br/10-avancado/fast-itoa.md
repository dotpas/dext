# Formatação rápida de inteiros (S29)

Writers Base-100 sem alocação para inteiros em UTF-8 decimal.

```pascal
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
```

`TIntegerToStringConverter` usa FastItoa. Hook em lote: `TDextSimd.FormatInt64Batch` (escalar hoje; AVX2/NEON depois).

Ver [S29](../../Specs/S29-Simd-Fast-Itoa.md).
