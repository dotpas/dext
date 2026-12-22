# Security hardening

The native servers, DataAPI, JWT handler, and HTTP client ship with safer defaults. This page is the contract those defaults keep.

## Request framing and size

`TServerEngineOptions.MaxRequestBodySize` defaults to **16 MiB**. IOCP, HttpSys, and Epoll answer **413 Content Too Large** when the body exceeds that limit. Epoll uses the same strict parser as IOCP: it waits for the full `Content-Length` body, decodes `Transfer-Encoding: chunked`, rejects a non-digit `Content-Length`, and rejects `Content-Length` together with `Transfer-Encoding`.

A chunked body whose size line or trailer ends with a bare LF (no CR) is **400 Bad Request**.

Query strings keep at most **64** pairs. A decoded key or value longer than **4096** characters stops further pairs from being added.

## Response headers

A response header whose name or value contains CR, LF, or NUL is dropped. Download names in `Content-Disposition` lose quotes and path separators. The WebSocket handshake omits `Sec-WebSocket-Protocol` when that value contains those characters.

Static files and `TFileResult` send `X-Content-Type-Options: nosniff`. `UseSecurityHeaders` remains opt-in and already includes nosniff when you add it to the pipeline.

Swagger UI HTML-encodes the page title and JavaScript-encodes the OpenAPI URL.

## DataAPI

`RequireAuthentication` defaults to **True**. Map a public DataAPI with `.RequireAuth(False)` only when that is intended.

`PUT /{id}` compares the URL id with the body key. A mismatch is **400**. A handler failure answers **500** with the text `Internal Server Error`. The exception message stays in the log.

Controller `[Authorize]` on a base class applies to the derived controller.

## JWT

The token header `alg` must match the configured algorithm. HS256 rejects a PEM or JWK string used as the HMAC secret. The HMAC signature comparison is constant-time. RS256 accepts a PEM public key through OpenSSL `libcrypto` on Windows and Linux. JWK RS256 verification remains on Windows CNG.

## HTTP client and gateway

The HTTP client does **not** follow redirects by default, so an `Authorization` header is not replayed to a 3xx target. Certificate errors are **not** ignored by default. Call `IgnoreCertificateErrors` only for a known development certificate.

Indy TLS allows **TLS 1.2** only. SSLv3, TLS 1.0, and TLS 1.1 are off.

Gateway Lite does **not** copy the inbound `Authorization` header upstream unless you call `.ForwardAuthorization`.

## Secrets, TLS info, accept hook

`Dext.Security.Csprng` (`RandomBytes`, `RandomString`, `FillRandomBytes`) uses the OS CSPRNG. UUID v7 random bits come from that source.

On Epoll HTTPS, query `IDextTlsInfo` on the connection for the negotiated version, cipher, and group. HttpSys exposes the same interface with empty strings, because `HTTP_SSL_INFO` does not report those fields.

`OnAcceptConnection` can refuse a peer before TLS on IOCP and Epoll. HttpSys applies the same hook at dispatch and answers **403**.

## Timeouts

`HeaderWaitTimeoutSec` and `EntityBodyTimeoutSec` stay **0**, which keeps the previous wait behavior. Set a non-zero value on `TServerEngineOptions` when you want Http.sys to bound header and body waits.

## Listen address

Each engine binds the single `BindAddress` (default `0.0.0.0`) and port you configure.

---

[← Claims Builder](claims-builder.md) | [Web Framework →](../02-web-framework/README.md)
