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

Passe o mesmo diretório de store para cada processo que compartilha usuários e refresh tokens. O caminho é normalizado, então `/var/idp` e `/var/idp/.` compartilham um lock. Diretório vazio mantém o estado em memória. No POSIX um diretório que este código cria nasce com modo 0700, inclusive os pais que ele cria num caminho aninhado. Diretório que já existia mantém o modo que tinha. Cada arquivo do store nasce com modo 0600.

## Login e segundo fator

`Login` confere a senha. Quando o TOTP foi ligado com `EnableTwoFactor`, a senha correta devolve `NeedsTwoFactor` e um `PendingTicket`. `AccessToken` e `RefreshToken` ficam vazios até `CompleteTwoFactor` aceitar o código atual.

Senha errada e código TOTP errado incrementam o mesmo contador. A senha correta não zera esse contador enquanto o TOTP ainda é exigido. O contador só zera depois que o segundo fator é aceito. Depois de cinco falhas a conta trava por 15 minutos. Conta travada não termina o login só com a senha nem com um código posterior. Um código TOTP que já concluiu um login não pode ser usado de novo. O login e o segundo fator tomam o mesmo lock de diretório da rotação de refresh, então duas instâncias não aceitam o mesmo código nem perdem uma tentativa falha. Eles esperam até 12 segundos por esse lock. Esses 12 segundos começam quando a requisição encontra o lock ocupado, então um login na fila responde 503 dentro desse prazo. Se o lock continuar preso, o resultado é `store_busy`, `/idp/login` responde 503 e o ticket pendente continua sem uso. No Epoll essa espera fica no mesmo manipulador e sobe uma thread reserva do executor, então o discovery continua respondendo, inclusive com mais de 66 requisições em espera. As threads reserva param depois que essas esperas acabam, e uma thread reserva que parou libera a pilha enquanto o servidor está no ar. O pipeline, o middleware, os contadores e os cookies rodam uma vez para essa requisição em espera. `Login`, `CompleteTwoFactor` e `RotateRefresh` não devolvem `store_deferred`. Depois do prazo de 12 segundos o resultado público é `store_busy`.

## Vínculo de conta

`LinkExternal` associa um subject externo a uma conta existente somente depois de `ConfirmEmail`. E-mail não confirmado não pode ser vinculado.

## Rotação de refresh

`RotateRefresh` consome o refresh apresentado e emite um par novo. O segundo uso do token consumido falha. Instâncias que compartilham o diretório tomam um lock do processo e um lock exclusivo de arquivo em volta desse consumo, então só uma rotação vence. Cada chamador espera até 12 segundos por um lock ocupado. Esses 12 segundos começam quando a requisição encontra o lock ocupado. Se o lock continuar preso depois disso, `RotateRefresh` devolve `store_busy` e `/token` responde 503 `temporarily_unavailable`. O refresh continua sem uso, então uma nova tentativa ainda pode valer. Refresh simultâneo de usuários diferentes espera a vez e conclui quando o lock fica livre. O 503 vale só quando o lock continua preso depois desses 12 segundos. No Epoll a espera fica no mesmo manipulador e sobe uma thread reserva do executor, então o discovery continua respondendo quando oito refreshes ou oito logins estão presos no lock, e também com mais de 66 requisições em espera. As threads reserva param depois que essas esperas acabam, o executor volta à quantidade original de threads, e uma thread reserva que parou libera a pilha enquanto o servidor está no ar. O pipeline roda uma vez para essa requisição em espera. Arquivo de lock que não abre, inclusive sem permissão de leitura, falha com erro em vez de tentar para sempre. Se o client desconecta enquanto o lock está preso, inclusive depois de um `close_notify` TLS, o refresh não é consumido. Um `close_notify` que chega com um refresh completo ainda deixa a conexão aberta o bastante para responder esse refresh quando o lock está livre. Se o client depois fecha com FIN ou RST enquanto o lock está preso, o refresh não é consumido. Um fechamento durante o manipulador conta como desconexão. Quando o login foi emitido para um cliente, passe o mesmo client id para `RotateRefresh`. Refresh ligado a um cliente falha para qualquer outro cliente.

`RegisterUser` recusa e-mail que contenha `|`, aspas, barra invertida ou outro caractere que quebraria o registro do store ou o JSON.

Refresh tokens e tickets pendentes vêm de `Dext.Security.Csprng`.

## Redirect URI e página de login

`RegisterClient` guarda as redirect URIs permitidas. `ClientRegistered` fica verdadeiro depois dessa chamada. Os arquivos em disco usam um hash do client id, então `secret-svc` não é tratado como o client `svc`. `RedirectUriAllowed` exige igualdade exata da string.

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

`GET /authorize` exige `response_type=code`, um `client_id` registrado, `redirect_uri` exata e `code_challenge_method=S256`. Cliente ausente ou redirect URI que não confere devolve 400 e não redireciona. Os outros erros de authorize redirecionam para essa URI com `error` e o `state` original. Um `state` de 1900 caracteres é aceito. Um `state` maior que 2048 caracteres, inclusive um `state` de query maior que 4096 caracteres, devolve 400 `invalid_request` e não entra em `Location`. Um parâmetro grande depois de um `state` válido não descarta esse `state`. `POST /idp/login` com `state` de 6000 caracteres devolve 400.

Um authorize válido devolve a página de login. Campos ocultos levam os parâmetros do authorize. `POST /idp/login` confere a senha e, quando o segundo fator está ligado, o código TOTP. Código TOTP errado permanece no formulário do código e mantém o mesmo ticket pendente. Store ocupado responde 503. O sucesso redireciona para a URI registrada com um `code` de uso único e o `state`. O código vale cinco minutos e fica preso ao client, à redirect URI e ao challenge PKCE. `CodeLifetimeSeconds` muda esse prazo. Códigos vencidos são descartados quando um login posterior emite um código, no máximo uma vez por prazo.

`POST /token` lê o corpo do formulário. `grant_type=authorization_code` exige o code, a mesma `redirect_uri`, o `client_id` e um `code_verifier` cujo hash S256 confere com o challenge. Verifier errado, code reutilizado ou redirect URI diferente devolve `invalid_grant`. O refresh emitido nesse login fica ligado ao client. `grant_type=refresh_token` chama `RotateRefresh` com esse `client_id`. O refresh apresentado é consumido, e outro client não consegue rotacioná-lo.

`grant_type=client_credentials` exige um client registrado e o segredo dele, enviado em `client_secret` no corpo do POST ou em HTTP Basic. `client_secret` na query string é recusado com `invalid_request`. A resposta traz um access token e não traz refresh token. Segredo ausente ou errado devolve `invalid_client`.

`POST /introspect` exige a mesma autenticação de client. Access token válido devolve `active` verdadeiro, com `sub` e o `client_id` que recebeu o token. Um token emitido para `web` continua com `client_id` `web` quando `svc` pergunta. Refresh ainda não usado fica ativo só para o client que o recebeu. Se `svc` pergunta sobre um refresh emitido para `web`, a resposta é `active` falso. Qualquer outro token devolve `active` falso. A introspection não consome o refresh token.

Um post em `/idp/login` sem parâmetros de authorize ainda autentica o usuário e devolve o JSON de tokens. Assim a página de login continua utilizável sozinha.

## Tokens de acesso

Os access tokens emitidos são JWT HS256 assinados com o segredo do provedor. Valide-os com as mesmas regras JWT do restante do Dext: algoritmo configurado, sem PEM como segredo HMAC.

---

[← Endurecimento de segurança](security-hardening.md) | [Recursos da API →](../04-recursos-api/README.md)
