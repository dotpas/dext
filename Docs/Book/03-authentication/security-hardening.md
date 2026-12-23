# Security hardening

The native servers, DataAPI, JWT handler, and HTTP client ship with safer defaults. This page is the contract those defaults keep.

## Request framing and size

`TServerEngineOptions.MaxRequestBodySize` defaults to **16 MiB**. IOCP, HttpSys, and Epoll answer **413 Content Too Large** when the body exceeds that limit. Epoll uses the same strict parser as IOCP: it waits for the full `Content-Length` body, decodes `Transfer-Encoding: chunked`, rejects a non-digit `Content-Length`, and rejects `Content-Length` together with `Transfer-Encoding`.

A chunked body with a bare LF or a bare CR in the size line, the chunk extension, or a trailer is **400 Bad Request**, even when a later CRLF is present.

Query strings keep at most **64** pairs. A decoded key or value longer than **4096** characters is kept, and the pairs after it are still read.

Each response keeps its own `Set-Cookie` values. Concurrent responses that write a cookie do not share that storage.

## Response headers

A response header whose name or value contains CR, LF, or NUL is dropped. `SetStatus` removes CR, LF, and NUL from the reason phrase before the status line is written. Download names in `Content-Disposition` lose quotes and path separators. The WebSocket handshake omits `Sec-WebSocket-Protocol` when that value contains those characters.

Static files and `TFileResult` send `X-Content-Type-Options: nosniff`. `UseSecurityHeaders` remains opt-in and already includes nosniff when you add it to the pipeline.

Swagger UI HTML-encodes the page title and JavaScript-encodes the OpenAPI URL.

## DataAPI

`RequireAuthentication` defaults to **True**. Map a public DataAPI with `.RequireAuth(False)` only when that is intended.

`PUT /{id}` compares the URL id with the body key. A mismatch is **400**. A handler failure answers **500** with the text `Internal Server Error`. The exception message stays in the log.

Controller `[Authorize]` on a base class applies to the derived controller.

## JWT

The token header `alg` must match the configured algorithm. HS256 rejects a PEM or JWK string used as the HMAC secret. The HMAC signature comparison is constant-time. RS256, ES256, and PS256 verify a PEM or JWK public key through OpenSSL `libcrypto` on Windows and Linux. The same algorithms can issue a token when `PrivateKey` is a PEM private key. ES256 signatures use the raw 64-byte form. PS256 uses RSA-PSS with SHA-256 and a salt the size of the digest.

## HTTP client and gateway

The HTTP client does **not** follow redirects by default, so an `Authorization` header is not replayed to a 3xx target. Certificate errors are **not** ignored by default. Call `IgnoreCertificateErrors` only for a known development certificate.

Indy TLS allows **TLS 1.2** only. SSLv3, TLS 1.0, and TLS 1.1 are off.

Gateway Lite does **not** copy the inbound `Authorization` header upstream unless you call `.ForwardAuthorization`.

## Secrets, TLS info, accept hook

`Dext.Security.Csprng` (`RandomBytes`, `RandomString`, `FillRandomBytes`) uses the OS CSPRNG. UUID v7 random bits come from that source. `TUUID.NewV7` reads the clock once, so the 48-bit UTC timestamp does not step backward across a second boundary.

On Epoll HTTPS, IOCP with Schannel, and HttpSys, query `IDextTlsInfo` on the connection for the negotiated version, cipher, and group. HttpSys fills those fields when Windows reports `HttpRequestInfoTypeSslProtocol` or `HttpQueryRequestProperty` cipher info. A field stays empty when the OS does not report it. Schannel reports the key-exchange strength as the group when Windows does not name the group.

`OnAcceptConnection` can refuse a peer before TLS on IOCP and Epoll. HttpSys applies the same hook at dispatch and answers **403**.

## Timeouts

On Http.sys, `HeaderWaitTimeoutSec` and `EntityBodyTimeoutSec` stay **0**, which leaves the system default. On IOCP and Epoll, **0** uses the Kestrel defaults: a **30** second header wait, and `MinRequestBodyDataRate` **0** means **240** bytes per second after **5** seconds of grace. A positive header wait or `MinRequestBodyDataRate` raises that limit. A negative header wait or `MinRequestBodyDataRate` disables that check. A positive `EntityBodyTimeoutSec` is an absolute body deadline on the socket engines. `WithSocketRequestTimeouts` sets the four socket values together. `UseSecurityHeaders` stays opt-in. Static files and `TFileResult` still send `X-Content-Type-Options: nosniff`.

## Listen address

Each engine binds the single `BindAddress` (default `0.0.0.0`) and port you configure.

---

[← Claims Builder](claims-builder.md) | [Identity provider →](identity-provider.md)
