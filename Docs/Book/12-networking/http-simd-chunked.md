# SIMD HTTP helpers & IOCP chunked TE

## SIMD helpers

```pascal
uses Dext.Server.Http.Simd;

Ok := TDextHttpSimd.IsValidUtf8Bytes(BodyBytes);
Ok := TDextHttpSimd.IsValidHeaderNameBytes(NameBytes, 0, Len);
Cr := TDextHttpSimd.IndexOfByte(Data, Count, $0D); // SIMD IndexOfByte when beneficial
```

`TDextHttpSimd` validates UTF-8 (rejects overlong/surrogate), RFC 9110 header tokens (`tchar`), and scans for a byte via `TDextSimd.IndexOfByte`. Related parser helpers: `TDextHttpParserCommon.FindByte` / `TDextIocpHttpParser.FindByte`.

Integer formatting SIMD batch lives under [FastItoa](../10-advanced/fast-itoa.md) (`TDextSimd.FormatInt64Batch` — AVX2 4-wide / NEON 2-wide unroll).

## IOCP chunked Transfer-Encoding

The IOCP HTTP parser accepts pure `Transfer-Encoding: chunked` request bodies (RFC 9112 §7.1). It decodes the entity into the session buffer, rejects coding lists other than `chunked` with 501, and rejects Content-Length combined with Transfer-Encoding (request smuggling).

HttpSys response paths can emit chunked framing after flush when the handler does not set Content-Length. Details stay in the server units — this page documents the Evolution surface that tests already exercise.
