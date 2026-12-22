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

Pass the same store directory to every process that shares users and refresh tokens. An empty directory keeps state in memory. On POSIX the store files are written with mode 0600.

## Login and two-factor

`Login` checks the password. When TOTP is enabled with `EnableTwoFactor`, a correct password returns `NeedsTwoFactor` and a `PendingTicket`. `AccessToken` and `RefreshToken` stay empty until `CompleteTwoFactor` accepts the current code.

Wrong passwords and wrong TOTP codes increment the same failure counter. A correct password does not clear that counter while TOTP is still required. The counter clears only after the second factor succeeds. After five failures the account locks for 15 minutes. A locked account cannot finish login with the password alone or with a later code. A TOTP code that already completed a login cannot be used again.

## Account linking

`LinkExternal` attaches a provider subject to an existing account only after `ConfirmEmail`. An unconfirmed email cannot be linked.

## Refresh rotation

`RotateRefresh` consumes the presented refresh token and issues a new pair. A second use of the consumed token fails. Instances that share the store directory take a process-wide lock and an exclusive file lock around that consume-and-issue step, so only one rotation wins. A busy lock waits instead of raising. When login was issued for a client, pass that same client id to `RotateRefresh`. A refresh token bound to one client fails for any other client.

`RegisterUser` rejects an email that contains `|`, a quote, a backslash, or another character that would break the store record or JSON.

Refresh tokens and pending tickets come from `Dext.Security.Csprng`.

## Redirect URI and login page

`RegisterClient` stores the allowed redirect URIs. `RedirectUriAllowed` requires an exact string match.

`LoginPageHtml` writes the login form and HTML-encodes the error text.

## Access tokens

Issued access tokens are HS256 JWTs signed with the provider secret. Validate them with the same JWT rules as the rest of Dext: configured algorithm, no PEM as HMAC secret.

---

[← Security hardening](security-hardening.md) | [API Features →](../04-api-features/README.md)
