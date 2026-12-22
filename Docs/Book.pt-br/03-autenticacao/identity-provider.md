# Provedor de identidade

`TIdentityProvider` emite sessões de login para uma aplicação Dext. A unit concentra conferência de senha, TOTP, lockout, vínculo por e-mail confirmado, rotação de refresh e checagem de redirect URI.

```pascal
uses
  Dext.Identity.Provider;

var
  Idp: TIdentityProvider;
  Login: TIdentityLoginResult;
begin
  Idp := TIdentityProvider.Create('troque-por-um-segredo-longo', 'C:\ProgramData\MyApp\idp');
  try
    Idp.RegisterUser('ada@example.com', 'correct-horse');
    Idp.ConfirmEmail('ada@example.com');
    Login := Idp.Login('ada@example.com', 'correct-horse');
  finally
    Idp.Free;
  end;
end;
```

Passe o mesmo diretório de store para cada processo que compartilha usuários e refresh tokens. Diretório vazio mantém o estado em memória. No POSIX os arquivos do store são gravados com modo 0600.

## Login e segundo fator

`Login` confere a senha. Quando o TOTP foi ligado com `EnableTwoFactor`, a senha correta devolve `NeedsTwoFactor` e um `PendingTicket`. `AccessToken` e `RefreshToken` ficam vazios até `CompleteTwoFactor` aceitar o código atual.

Senha errada e código TOTP errado incrementam o mesmo contador. A senha correta não zera esse contador enquanto o TOTP ainda é exigido. O contador só zera depois que o segundo fator é aceito. Depois de cinco falhas a conta trava por 15 minutos. Conta travada não termina o login só com a senha nem com um código posterior. Um código TOTP que já concluiu um login não pode ser usado de novo.

## Vínculo de conta

`LinkExternal` associa um subject externo a uma conta existente somente depois de `ConfirmEmail`. E-mail não confirmado não pode ser vinculado.

## Rotação de refresh

`RotateRefresh` consome o refresh apresentado e emite um par novo. O segundo uso do token consumido falha. Instâncias que compartilham o diretório tomam um lock do processo e um lock exclusivo de arquivo em volta desse consumo, então só uma rotação vence. Lock ocupado espera, sem levantar exceção. Quando o login foi emitido para um cliente, passe o mesmo client id para `RotateRefresh`. Refresh ligado a um cliente falha para qualquer outro cliente.

`RegisterUser` recusa e-mail que contenha `|`, aspas, barra invertida ou outro caractere que quebraria o registro do store ou o JSON.

Refresh tokens e tickets pendentes vêm de `Dext.Security.Csprng`.

## Redirect URI e página de login

`RegisterClient` guarda as redirect URIs permitidas. `ClientRegistered` fica verdadeiro depois dessa chamada. `RedirectUriAllowed` exige igualdade exata da string.

`LoginPageHtml` escreve o formulário. O formulário posta em `/idp/login`. A página codifica o texto de erro em HTML.

## Código de autorização

`TIdentityOAuthServer` mapeia os endpoints de authorization code para um provedor. Os caminhos seguem o formato OpenID Connect usado por servidores como Duende e OpenIddict: discovery, authorize, token, PKCE, refresh, client credentials e introspection. O provedor continua dono de usuários, TOTP, lockout e rotação de refresh.

```pascal
uses
  Dext.Identity.OAuth,
  Dext.Identity.Provider;

var
  Idp: TIdentityProvider;
  Server: TIdentityOAuthServer;
begin
  Idp := TIdentityProvider.Create('troque-por-um-segredo-longo');
  Idp.RegisterClient('web', 'https://app.example/callback');
  Server := TIdentityOAuthServer.Create(Idp, 'https://login.example', 'troque-por-um-segredo-longo');
  Server.Map(App.Builder);
end;
```

`GET /.well-known/openid-configuration` devolve o issuer, `/authorize`, `/token`, `/introspect`, `response_type=code`, os grants `authorization_code`, `refresh_token` e `client_credentials`, PKCE `S256` e `HS256`. O access token continua sendo o JWT HS256 do provedor, com issuer `dext-idp` e audience `dext`. O ID token sai quando o scope contém `openid`. O issuer dele é o issuer passado ao servidor, e a audience é o client id.

`GET /authorize` exige `response_type=code`, um `client_id` registrado, `redirect_uri` exata e `code_challenge_method=S256`. Cliente ausente ou redirect URI que não confere devolve 400 e não redireciona. Os outros erros de authorize redirecionam para essa URI com `error` e o `state` original.

Um authorize válido devolve a página de login. Campos ocultos levam os parâmetros do authorize. `POST /idp/login` confere a senha e, quando o segundo fator está ligado, o código TOTP. O sucesso redireciona para a URI registrada com um `code` de uso único e o `state`. O código vale cinco minutos e fica preso ao client, à redirect URI e ao challenge PKCE.

`POST /token` lê o corpo do formulário. `grant_type=authorization_code` exige o code, a mesma `redirect_uri`, o `client_id` e um `code_verifier` cujo hash S256 confere com o challenge. Verifier errado, code reutilizado ou redirect URI diferente devolve `invalid_grant`. O refresh emitido nesse login fica ligado ao client. `grant_type=refresh_token` chama `RotateRefresh` com esse `client_id`. O refresh apresentado é consumido, e outro client não consegue rotacioná-lo.

`grant_type=client_credentials` exige um client registrado e o segredo dele, enviado em `client_secret` ou em HTTP Basic. A resposta traz um access token e não traz refresh token. Segredo ausente ou errado devolve `invalid_client`.

`POST /introspect` exige a mesma autenticação de client. Access token válido ou refresh ainda não usado devolve `active` verdadeiro, com `sub` e `client_id`. Qualquer outro token devolve `active` falso. A introspection não consome o refresh token.

Um post em `/idp/login` sem parâmetros de authorize ainda autentica o usuário e devolve o JSON de tokens. Assim a página de login continua utilizável sozinha.

## Tokens de acesso

Os access tokens emitidos são JWT HS256 assinados com o segredo do provedor. Valide-os com as mesmas regras JWT do restante do Dext: algoritmo configurado, sem PEM como segredo HMAC.

---

[← Endurecimento de segurança](security-hardening.md) | [Recursos da API →](../04-recursos-api/README.md)
