# Helpers HTTP SIMD e TE chunked no IOCP

## Helpers SIMD

```pascal
uses Dext.Server.Http.Simd;

Ok := TDextHttpSimd.IsValidUtf8Bytes(BodyBytes);
Ok := TDextHttpSimd.IsValidHeaderNameBytes(NameBytes, 0, Len);
Cr := TDextHttpSimd.IndexOfByte(Data, Count, $0D); // IndexOfByte SIMD quando vale a pena
```

`TDextHttpSimd` valida UTF-8 (rejeita overlong/surrogate), tokens de header RFC 9110 (`tchar`) e varre um byte via `TDextSimd.IndexOfByte`. Helpers relacionados no parser: `TDextHttpParserCommon.FindByte` / `TDextIocpHttpParser.FindByte`.

Batch SIMD de formatação de inteiros fica em [FastItoa](../10-avancado/fast-itoa.md) (`TDextSimd.FormatInt64Batch` — AVX2 4-wide / NEON 2-wide).

## Transfer-Encoding chunked no IOCP

O parser HTTP do IOCP aceita bodies de request com `Transfer-Encoding: chunked` puro (RFC 9112 §7.1). Decodifica a entidade no buffer da sessão, rejeita listas de coding diferentes de `chunked` com 501 e rejeita Content-Length combinado com Transfer-Encoding (smuggling).

Caminhos de resposta HttpSys podem emitir framing chunked após flush quando o handler não define Content-Length. Os detalhes ficam nas units do server — esta página documenta a superfície Evolution que os testes já exercitam.
