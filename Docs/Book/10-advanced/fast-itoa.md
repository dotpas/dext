# Fast Integer Formatting (S29)

Zero-allocation Base-100 writers for decimal UTF-8 integers.

```pascal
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
```

`TIntegerToStringConverter` uses FastItoa. Batch hook: `TDextSimd.FormatInt64Batch` (scalar today; AVX2/NEON later).

See [S29](../../Specs/S29-Simd-Fast-Itoa.md).
