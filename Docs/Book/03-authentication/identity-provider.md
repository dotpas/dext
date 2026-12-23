# Identity provider

`TIdentityProvider` issues login sessions for a Dext application. It keeps password checks, TOTP, lockout, confirmed-email linking, refresh rotation, and redirect URI checks in one unit.

```pascal
uses
  Dext.Identity.Provider;

var
  Idp: TIdentityProvider;
  Login: TIdentityLoginResult;
begin
  Idp := TIdentityProvider.Create('replace-with-a-long-secret', 'C:\ProgramData\MyApp\idp');
  try
    Idp.RegisterUser('ada@example.com', 'correct-horse');
    Idp.ConfirmEmail('ada@example.com');
    Login := Idp.Login('ada@example.com', 'correct-horse');
  finally
    Idp.Free;
  end;
end;
```

Pass the same store directory to every process that shares users and refresh tokens. The path is normalized, so `/var/idp` and `/var/idp/.` share one lock. An empty directory keeps state in memory. On POSIX a directory this code creates is mode 0700 from creation, including parents it creates for a nested path. An existing directory keeps the mode it already has. Each store file is created as 0600.

## Login and two-factor

`Login` checks the password. When TOTP is enabled with `EnableTwoFactor`, a correct password returns `NeedsTwoFactor` and a `PendingTicket`. `AccessToken` and `RefreshToken` stay empty until `CompleteTwoFactor` accepts the current code.

Wrong passwords and wrong TOTP codes increment the same failure counter. A correct password does not clear that counter while TOTP is still required. The counter clears only after the second factor succeeds. After five failures the account locks for 15 minutes. A locked account cannot finish login with the password alone or with a later code. A TOTP code that already completed a login cannot be used again. Login and the second factor take the same directory lock as refresh rotation, so two instances cannot accept the same code or lose a failed attempt. They wait up to 12 seconds for that lock. The 12 second bound starts when the request first finds the lock busy, so a queued login answers 503 within that bound. If the lock stays held, the result is `store_busy`, `/idp/login` answers 503, and the pending ticket stays unused. On Epoll that wait stays inside the same handler and starts a spare executor thread, so discovery still answers, including when more than 66 requests are waiting. Spare threads stop after those waits end, and a stopped spare releases its stack while the server is still running. The pipeline, middleware, counters, and cookies run once for that waiting request. `Login`, `CompleteTwoFactor`, and `RotateRefresh` do not return `store_deferred`. After the 12 second bound the public result is `store_busy`.

## Account linking

`LinkExternal` attaches a provider subject to an existing account only after `ConfirmEmail`. An unconfirmed email cannot be linked.

## Refresh rotation

`RotateRefresh` consumes the presented refresh token and issues a new pair. A second use of the consumed token fails. Instances that share the store directory take a process-wide lock and an exclusive file lock around that consume-and-issue step, so only one rotation wins. Every caller waits up to 12 seconds for a busy lock. The 12 second bound starts when the request first finds the lock busy. If the lock is still held after that, `RotateRefresh` returns `store_busy` and `/token` answers 503 `temporarily_unavailable`. The refresh token stays unused, so a later retry can still succeed. Concurrent refreshes for different users wait their turn and succeed when the lock is free. A 503 is only for a lock that stays held past those 12 seconds. On Epoll the wait stays inside the same handler and starts a spare executor thread, so discovery still answers when eight refreshes or eight logins are stuck on the lock, and also when more than 66 requests are waiting. Spare threads stop after those waits end, the executor returns to its original thread count, and a stopped spare releases its stack while the server is still running. The pipeline runs once for that waiting request. A lock file that cannot be opened, including when read permission is missing, fails with an error instead of retrying. If the client disconnects while the lock is held, including after a TLS `close_notify`, the refresh is not consumed. A `close_notify` that arrives with a complete refresh still leaves the connection open long enough to answer that refresh when the lock is free. If the client then closes with FIN or RST while the lock is held, the refresh is not consumed. A close that happens during the handler counts as disconnected. When login was issued for a client, pass that same client id to `RotateRefresh`. A refresh token bound to one client fails for any other client.

`RegisterUser` rejects an email that contains `|`, a quote, a backslash, or another character that would break the store record or JSON.

Refresh tokens and pending tickets come from `Dext.Security.Csprng`.

## Redirect URI and login page

`RegisterClient` stores the allowed redirect URIs. `ClientRegistered` is true after that call. Disk files use a hash of the client id, so `secret-svc` is not treated as the client `svc`. `RedirectUriAllowed` requires an exact string match.

`LoginPageHtml` writes the login form. The form posts to `/idp/login`. The page HTML-encodes the error text.

## Authorization code

`TIdentityOAuthServer` maps the authorization-code endpoints for one provider. The paths follow the usual OpenID Connect shape used by servers such as Duende and OpenIddict: discovery, authorize, token, PKCE, refresh, client credentials, and introspection. The provider still owns users, TOTP, lockout, and refresh rotation.

```pascal
uses
  Dext.Identity.OAuth,
  Dext.Identity.Provider;

var
  Idp: TIdentityProvider;
  Server: TIdentityOAuthServer;
begin
  Idp := TIdentityProvider.Create('replace-with-a-long-secret');
  Idp.RegisterClient('web', 'https://app.example/callback');
  Server := TIdentityOAuthServer.Create(Idp, 'https://login.example', 'replace-with-a-long-secret');
  Server.Map(App.Builder);
end;
```

`GET /.well-known/openid-configuration` returns the issuer, `/authorize`, `/token`, `/introspect`, `response_type=code`, the grants `authorization_code`, `refresh_token`, and `client_credentials`, PKCE `S256`, and `HS256`. The access token stays the provider HS256 JWT, with issuer `dext-idp` and audience `dext`. The ID token is issued when the scope contains `openid`. Its issuer is the issuer passed to the server, and its audience is the client id.

`GET /authorize` requires `response_type=code`, a registered `client_id`, an exact `redirect_uri`, and `code_challenge_method=S256`. A missing client or a redirect URI that does not match returns 400 and does not redirect. Other authorize errors redirect to that URI with `error` and the original `state`. A `state` of 1900 characters is accepted. A `state` longer than 2048 characters, including a query `state` longer than 4096 characters, returns 400 `invalid_request` and is not copied into `Location`. A later oversized query parameter does not drop an earlier valid `state`. `POST /idp/login` with a `state` of 6000 characters returns 400.

A valid authorize request returns the login page. Hidden fields carry the authorize parameters. `POST /idp/login` checks the password, and the TOTP code when two-factor is enabled. A wrong TOTP code stays on the code form and keeps the same pending ticket. A busy store answers 503. Success redirects to the registered URI with a single-use `code` and `state`. The code lasts five minutes and is bound to the client, the redirect URI, and the PKCE challenge. `CodeLifetimeSeconds` changes that lifetime. Expired codes are discarded when a later login issues a code, at most once per lifetime.

`POST /token` reads the form body. `grant_type=authorization_code` requires the code, the same `redirect_uri`, the `client_id`, and a `code_verifier` whose S256 hash matches the challenge. A wrong verifier, a reused code, or a redirect URI that does not match returns `invalid_grant`. The refresh token issued for that login is bound to the client. `grant_type=refresh_token` calls `RotateRefresh` with that `client_id`. The presented refresh token is consumed, and another client cannot rotate it.

`grant_type=client_credentials` requires a registered client and its secret, sent as `client_secret` in the POST body or as HTTP Basic. A `client_secret` in the query string is rejected with `invalid_request`. The response contains an access token and no refresh token. A missing or wrong secret returns `invalid_client`.

`POST /introspect` requires the same client authentication. A valid access token returns `active` true, with `sub` and the `client_id` that received the token. A token issued to `web` still reports `client_id` `web` when `svc` asks. An unused refresh token is active only for the client that received it. If `svc` asks about a refresh issued to `web`, the answer is `active` false. Any other token returns `active` false. Introspection does not consume a refresh token.

A post to `/idp/login` without authorize parameters still signs the user in and returns the token JSON. That keeps the login page usable on its own.

## Access tokens

Issued access tokens are HS256 JWTs signed with the provider secret. Validate them with the same JWT rules as the rest of Dext: configured algorithm, no PEM as HMAC secret.

---

[← Security hardening](security-hardening.md) | [API Features →](../04-api-features/README.md)
