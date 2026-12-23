---
name: dext-auth
description: Secure Dext Web APIs with JWT authentication — setup, login endpoints, protecting routes, and working with claims.
---

# Dext Authentication (JWT)

## Core Import

```pascal
uses
  Dext.Web;      // JwtOptions helper
  Dext.Auth.JWT; // IJwtTokenHandler, TClaim, TClaimsBuilder, TJwtTokenHandler
```

## JWT Flow

1. Client sends credentials to `/api/auth/login`
2. Server validates and returns a JWT token
3. Client includes `Authorization: Bearer <token>` header on protected requests
4. Middleware validates the token automatically

## 1. Configure Authentication in Startup

```pascal
procedure TStartup.ConfigureServices(
  const Services: TDextServices;
  const Configuration: IConfiguration);
begin
  // 1. MANDATORY Registration of the Handler (Dext.Auth.JWT)
  Services.AddSingleton<IJwtTokenHandler, TJwtTokenHandler>(
    function(Provider: IServiceProvider): TObject
    begin
      Result := TJwtTokenHandler.Create(JWT_SECRET, JWT_ISSUER, JWT_AUDIENCE, 60);
    end);

  // 2. Recommended: Claims Builder for your project
  Services.AddTransient<IClaimsBuilder, TClaimsBuilder>;
end;

procedure TStartup.Configure(const App: IWebApplication);
begin
  App.Builder
    .UseExceptionHandler
    // 3. Activate Auth Middleware (Fluent Builder)
    .UseJwtAuthentication(
      JwtOptions(JWT_SECRET)
        .Issuer(JWT_ISSUER)
        .Audience(JWT_AUDIENCE)
    )
    .MapControllers
    .UseSwagger(Swagger.Title('My API').Version('v1'));
end;
```

> `UseJwtAuthentication` middleware **must be added before** route mapping.

## 3. Login Endpoint

### With Minimal API

```pascal
type
  TLoginRequest = record
    Username: string;
    Password: string;
  end;

  TLoginResponse = record
    Token: string;
  end;

Builder.MapPost<TLoginRequest, IAuthService, IJwtTokenHandler, IClaimsBuilder, IResult>('/api/auth/login',
  function(Req: TLoginRequest; Auth: IAuthService; Jwt: IJwtTokenHandler; Claims: IClaimsBuilder): IResult
  begin
    if not Auth.ValidateCredentials(Req.Username, Req.Password) then
      Exit(Results.StatusCode(401));

    var UserClaims := Claims.BuildClaims(Req.Username, 'user');
    
    // GenerateToken accepts TArray<TClaim>. Do NOT pass strings directly.
    var Token := Jwt.GenerateToken(UserClaims);

    var Response: TLoginResponse;
    Response.Token := Token;
    Result := Results.Ok(Response);
  end);
```

### With Controller

```pascal
type
  [ApiController('/api/auth')]
  TAuthController = class
  private
    FAuthService: IAuthService;
    FJwt: IJwtTokenHandler;
    FClaims: IClaimsBuilder;
  public
    constructor Create(AuthService: IAuthService; Jwt: IJwtTokenHandler; Claims: IClaimsBuilder);

    [HttpPost('/login')]
    function Login([Body] Request: TLoginRequest): IResult;
  end;

function TAuthController.Login(Request: TLoginRequest): IResult;
begin
  if not FAuthService.ValidateCredentials(Request.Username, Request.Password) then
    Exit(Results.StatusCode(401));

  var UserClaims := FClaims.BuildClaims(Request.Username, 'user');
  var Token := FJwt.GenerateToken(UserClaims);
  
  Result := Results.Ok(TLoginResponse.Create(Token));
end;
```

## 4. Claims Builder

`TClaimsBuilder` provides a fluent API for building JWT claims:

```pascal
var Claims := TClaimsBuilder.Create
  .AddSub('user-id-123')         // Subject — user's unique ID
  .AddName('Alice Smith')         // Full name
  .AddEmail('alice@example.com')  // Email
  .AddRole('user')                // Single role
  .AddRoles(['admin', 'editor'])  // Multiple roles
  .AddClaim('department', 'IT')   // Custom claim
  .AddClaim('tenant', 'acme')     // Another custom claim
  .Build;                         // Returns TArray<TClaim>
```

## 5. Protect Endpoints

### Minimal API — `.RequireAuthorization`

```pascal
Builder.MapGet<IOrderService, IResult>('/api/orders',
  function(Svc: IOrderService): IResult
  begin
    Result := Results.Ok(Svc.GetAll);
  end)
  .RequireAuthorization;  // Requires any authenticated user

Builder.MapDelete<IOrderService, Integer, IResult>('/api/orders/{id}',
  function(Svc: IOrderService; Id: Integer): IResult
  begin
    Svc.Delete(Id);
    Result := Results.NoContent;
  end)
  .RequireAuthorization('Admin');  // Requires 'Admin' role
```

### Controller — `[Authorize]` / `[AuthorizePolicy]` / `[AllowAnonymous]`

```pascal
type
  [ApiController('/api/orders')]
  [Authorize]                        // All actions require auth
  TOrdersController = class
  public
    [HttpGet]
    [AllowAnonymous]                 // Public — override class-level [Authorize]
    function GetPublicOrders: IResult;

    [HttpGet('/{id}')]
    function GetById(Id: Integer): IResult;  // Requires auth

    [HttpDelete('/{id}')]
    [Authorize('Admin')]             // Requires 'Admin' role
    function DeleteOrder(Id: Integer): IResult;

    [HttpPost('/{id}/approve')]
    [AuthorizePolicy('Over18')]      // Named policy — not [Authorize(Policy=...)]
    function ApproveOrder(Id: Integer): IResult;
  end;
```

## 6. Accessing Claims in Handlers

### Minimal API — via `IHttpContext`

Only use `IHttpContext` when you genuinely need it (e.g., to read claims):

```pascal
Builder.MapGet<IOrderService, IHttpContext, IResult>('/api/orders/my',
  function(Svc: IOrderService; Ctx: IHttpContext): IResult
  begin
    var UserId := Ctx.User.FindFirst('sub');
    Result := Results.Ok(Svc.GetByUserId(UserId));
  end)
  .RequireAuthorization;
```

### Controller — via `HttpContext`

```pascal
function TOrdersController.GetMyOrders: IResult;
begin
  var UserId := HttpContext.User.FindFirst('sub');
  var UserName := HttpContext.User.FindFirst('name');
  Result := Results.Ok(FOrderService.GetByUserId(UserId));
end;
```

### Claims API

```pascal
// Get single claim value
var UserId := Ctx.User.FindFirst('sub');
var Email := Ctx.User.FindFirst('email');
var Name := Ctx.User.FindFirst('name');

// Get all values for a claim type (e.g., multiple roles)
var Roles := Ctx.User.FindAll('role');

// Check role membership
if Ctx.User.IsInRole('admin') then
  // Admin logic...
```

## 6. Token Validation

`UseJwtAuthentication` middleware validates automatically:

- Signature (HMAC-SHA256 by default)
- Expiration (`exp` claim)
- Issuer (`iss`) — if `Options.Issuer` is set
- Audience (`aud`) — if `Options.Audience` is set

## Standard JWT Claim Names

| Custom Builder Method | Claim key |
|--------|-----------|
| `.AddSub('id')` | `sub` |
| `.AddName('name')` | `name` |
| `.AddEmail('email')` | `email` |
| `.AddRole('role')` | `role` |
| `.AddClaim('key', 'val')` | `key` (custom) |

## Common Mistakes

| Wrong | Correct |
|-------|---------|
| `Results.Unauthorized` | `Results.StatusCode(401)` |
| `UseJwtAuthentication` after routes | `UseJwtAuthentication` before routes |
| Secret key shorter than 32 chars | Must be at least 32 characters |
| Creating your own `IJwtTokenHandler` interface | Always use `Dext.Auth.JWT.IJwtTokenHandler` |
| `Jwt.GenerateToken(User, Role)` | Use `Jwt.GenerateToken(TArray<TClaim>)` |
| Not adding `.RequireAuthorization` | Endpoints are public by default |
| Calling `inherited Create(AName)` | Call `inherited Create;` or `inherited;` |

## 7. Policy-Based Authorization & Asymmetric Validation (RS256)

### Custom Policies
Register named authorization policies globally in `TAuthorizationPolicyRegistry`:

```pascal
TAuthorizationPolicyRegistry.RegisterPolicy('Over18',
  function(const Principal: IClaimsPrincipal): Boolean
  begin
    var AgeClaim := Principal.FindClaim('age');
    Result := (AgeClaim.Value <> '') and (StrToIntDef(AgeClaim.Value, 0) >= 18);
  end);
```

Then require it on controllers with a dedicated attribute (Delphi has no named arguments on attributes; do not use `[Authorize(Policy = '...')]`):

* Controllers: `[AuthorizePolicy('Over18')]`
* Evaluate in code: `TAuthorizationPolicyRegistry.Evaluate('Over18', Ctx.User)`

### Asymmetric Cryptography (RS256, ES256, PS256)
The token header `alg` must match `Options.Algorithm`. HS256 rejects a PEM or JWK used as `SecretKey`. HMAC comparison is constant-time.

When integrating with identity providers (Google, Azure AD, Keycloak), pin the algorithm the provider uses. RS256, ES256, and PS256 verify a PEM or JWK public key through OpenSSL `libcrypto` on Windows and Linux. Issue a token with the same algorithm only when `PrivateKey` holds the PEM private key.

```pascal
Services.AddAuthentication(procedure(Options: TAuthenticationOptions)
  begin
    Options.Algorithm := 'RS256';
    Options.PublicKey := '{"kty":"RSA", "n":"...", "e":"..."}'; // Modulus & Exponent
  end);
```

### Identity provider (`Dext.Identity.Provider`)
Use `TIdentityProvider` when the application itself issues the login. Password alone cannot skip TOTP: `Login` returns `NeedsTwoFactor` and a pending ticket. A correct password does not clear the failure counter until TOTP succeeds. A used TOTP code is rejected on the next login. Wrong passwords and wrong codes count toward lockout. Reject emails that contain `|` or JSON-breaking characters. `LinkExternal` requires `ConfirmEmail`. `Login` and `CompleteTwoFactor` take the directory lock, so the same TOTP code is accepted once across instances and parallel wrong passwords lock at the same threshold as one instance. They wait up to 12 seconds for that lock and return `store_busy` if it stays held. The 12 second bound starts when the request first finds the lock busy. `RotateRefresh` consumes the presented token; share `StoreDirectory` across instances and pass the same client id that received the token. The store path is normalized, so `/x` and `/x/.` share one lock. Every caller waits up to 12 seconds for a busy store lock. If it is still held after that, `RotateRefresh` returns `store_busy` and `/token` answers 503 `temporarily_unavailable` without consuming the refresh. Concurrent refreshes wait their turn. Login and TOTP use the same 12 second bound, and `/idp/login` answers 503 for `store_busy`. On Epoll the wait stays inside the handler and starts a spare executor thread, so discovery still answers when eight refreshes or eight logins are stuck, and also when more than 66 requests are waiting. Spare threads stop after those waits end, and a stopped spare releases its stack while the server is still running. The pipeline runs once, and the wait does not return `store_deferred`. A lock file that cannot be opened fails with an error. If the client disconnects while waiting, including after a TLS close_notify, the refresh is not consumed. A close_notify that arrives with a complete refresh still allows that refresh to be answered when the lock is free. If the client then closes with FIN or RST while the lock is held, the refresh is not consumed. `state` longer than 2048 characters returns 400 and is not copied into `Location`. A query `state` longer than 4096 characters also returns 400. POSIX store files are created as 0600. A directory this code creates is 0700 from creation; an existing directory is left as it is. Disk client files are named from a hash of the client id. `RedirectUriAllowed` is an exact match. Render login errors with `LoginPageHtml`, which HTML-encodes the text.

`TIdentityOAuthServer` maps `GET /.well-known/openid-configuration`, `GET /authorize`, `POST /token`, `POST /introspect`, and `GET`/`POST /idp/login`. Require `response_type=code` and PKCE `S256`. Reject a redirect URI that is not an exact registered match, and do not redirect in that case. Reject a `state` longer than 2048 characters with 400 and no redirect, including a query `state` longer than 4096 characters. Keep an earlier valid `state` when a later query parameter is oversized. Exchange the code only with the matching `code_verifier`. Bind the refresh token to the client that completed login, and pass that `client_id` to `RotateRefresh`. `grant_type=client_credentials` needs `RegisterClientSecret` and returns an access token without a refresh token. Send `client_secret` in the POST body or as HTTP Basic; a query-string secret is `invalid_request`. `POST /introspect` returns `active` for a valid access token and reports the client id stored on that token. An unused refresh token is active only for the client that received it. Introspection does not consume the refresh token. After a wrong TOTP code, `/idp/login` stays on the code form with the same pending ticket. A busy store answers 503 on `/idp/login`. The login page posts to `/idp/login`; keep the authorize fields, including `client_id`, on that post.

### External Identity Providers (OIDC / OAuth2)
Use plug-and-play middleware helpers:

```pascal
App.Builder
  .UseGoogleAuthentication('CLIENT_ID')
  // OR
  .UseEntraIdAuthentication('TENANT_ID', 'CLIENT_ID')
  // OR
  .UseKeycloakAuthentication('REALM_URL', 'CLIENT_ID')
```


