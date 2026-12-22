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

Passe o mesmo diretório de store para cada processo que compartilha usuários e refresh tokens. Diretório vazio mantém o estado em memória.

## Login e segundo fator

`Login` confere a senha. Quando o TOTP foi ligado com `EnableTwoFactor`, a senha correta devolve `NeedsTwoFactor` e um `PendingTicket`. `AccessToken` e `RefreshToken` ficam vazios até `CompleteTwoFactor` aceitar o código atual.

Senha errada e código TOTP errado incrementam o mesmo contador. Depois de cinco falhas a conta trava por 15 minutos. Conta travada não termina o login só com a senha nem com um código posterior.

## Vínculo de conta

`LinkExternal` associa um subject externo a uma conta existente somente depois de `ConfirmEmail`. E-mail não confirmado não pode ser vinculado.

## Rotação de refresh

`RotateRefresh` consome o refresh apresentado e emite um par novo. O segundo uso do token consumido falha. Instâncias que compartilham o diretório tomam um lock exclusivo em volta desse consumo, então só uma rotação vence.

Refresh tokens e tickets pendentes vêm de `Dext.Security.Csprng`.

## Redirect URI e página de login

`RegisterClient` guarda as redirect URIs permitidas. `RedirectUriAllowed` exige igualdade exata da string.

`LoginPageHtml` escreve o formulário e codifica o texto de erro em HTML.

## Tokens de acesso

Os access tokens emitidos são JWT HS256 assinados com o segredo do provedor. Valide-os com as mesmas regras JWT do restante do Dext: algoritmo configurado, sem PEM como segredo HMAC.

---

[← Endurecimento de segurança](security-hardening.md) | [Recursos da API →](../04-recursos-api/README.md)
