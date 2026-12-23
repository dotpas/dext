# Endurecimento de segurança

Os servidores nativos, o DataAPI, o handler JWT e o cliente HTTP passam a nascer com padrões mais seguros. Esta página descreve o contrato desses padrões.

## Enquadramento e tamanho da requisição

`TServerEngineOptions.MaxRequestBodySize` vale **16 MiB** por padrão. IOCP, HttpSys e Epoll respondem **413 Content Too Large** quando o corpo passa desse limite. O Epoll usa o mesmo parser estrito do IOCP: espera o corpo inteiro do `Content-Length`, decodifica `Transfer-Encoding: chunked`, rejeita `Content-Length` com letra e rejeita `Content-Length` junto com `Transfer-Encoding`.

Um corpo chunked com LF sozinho ou CR sozinho na linha de tamanho, na extensão do chunk ou num trailer recebe **400 Bad Request**, mesmo quando um CRLF aparece depois.

A query string guarda no máximo **64** pares. Uma chave ou valor decodificado com mais de **4096** caracteres é guardado, e os pares seguintes continuam sendo lidos.

Cada resposta guarda os próprios valores de `Set-Cookie`. Respostas simultâneas que escrevem um cookie não compartilham esse armazenamento.

## Cabeçalhos de resposta

Um cabeçalho de resposta cujo nome ou valor contém CR, LF ou NUL é descartado. `SetStatus` remove CR, LF e NUL da frase de motivo antes de escrever a linha de status. O nome de download em `Content-Disposition` perde aspas e separadores de caminho. O handshake WebSocket omite `Sec-WebSocket-Protocol` quando esse valor contém esses caracteres.

Arquivos estáticos e `TFileResult` enviam `X-Content-Type-Options: nosniff`. `UseSecurityHeaders` continua opt-in e já inclui nosniff quando você o coloca no pipeline.

O Swagger UI codifica o título da página em HTML e a URL do OpenAPI em JavaScript.

## DataAPI

`RequireAuthentication` vale **True** por padrão. Mapeie um DataAPI público com `.RequireAuth(False)` somente quando isso for a intenção.

`PUT /{id}` compara o id da URL com a chave do corpo. Divergência responde **400**. Falha no handler responde **500** com o texto `Internal Server Error`. A mensagem da exceção fica no log.

O `[Authorize]` de uma classe base vale para o controller derivado.

## JWT

O `alg` do cabeçalho do token precisa coincidir com o algoritmo configurado. HS256 rejeita PEM ou JWK usado como segredo HMAC. A comparação da assinatura HMAC é em tempo constante. RS256, ES256 e PS256 verificam chave pública PEM ou JWK via OpenSSL `libcrypto` no Windows e no Linux. Os mesmos algoritmos emitem token quando `PrivateKey` é uma chave privada PEM. A assinatura ES256 usa o formato bruto de 64 bytes. PS256 usa RSA-PSS com SHA-256 e salt do tamanho do digest.

## Cliente HTTP e gateway

O cliente HTTP **não** segue redirects por padrão, então o cabeçalho `Authorization` não é reenviado ao destino de um 3xx. Erros de certificado **não** são ignorados por padrão. Chame `IgnoreCertificateErrors` só para um certificado de desenvolvimento conhecido.

O TLS do Indy aceita apenas **TLS 1.2**. SSLv3, TLS 1.0 e TLS 1.1 ficam de fora.

O Gateway Lite **não** copia o `Authorization` de entrada para o upstream, a menos que você chame `.ForwardAuthorization`.

## Segredos, informação TLS e gancho de accept

`Dext.Security.Csprng` (`RandomBytes`, `RandomString`, `FillRandomBytes`) usa o CSPRNG do sistema. Os bits aleatórios do UUID v7 vêm dessa fonte. `TUUID.NewV7` lê o relógio uma vez, então o timestamp UTC de 48 bits não volta atrás na virada do segundo.

No HTTPS do Epoll, no IOCP com Schannel e no HttpSys, consulte `IDextTlsInfo` na conexão para versão, cipher e grupo negociados. O HttpSys preenche esses campos quando o Windows informa `HttpRequestInfoTypeSslProtocol` ou a cipher de `HttpQueryRequestProperty`. Um campo fica vazio quando o sistema não informa o valor. O Schannel informa a força da troca de chaves como grupo quando o Windows não nomeia o grupo.

`OnAcceptConnection` pode recusar um peer antes do TLS no IOCP e no Epoll. O HttpSys aplica o mesmo gancho no despacho e responde **403**.

## Timeouts

No Http.sys, `HeaderWaitTimeoutSec` e `EntityBodyTimeoutSec` permanecem **0**, o que mantém o padrão do sistema. No IOCP e no Epoll, **0** usa os padrões do Kestrel: espera de cabeçalho de **30** segundos e `MinRequestBodyDataRate` **0** vale **240** bytes por segundo depois de **5** segundos de graça. Um valor positivo de espera de cabeçalho ou de `MinRequestBodyDataRate` aumenta esse limite. Um valor negativo desliga essa checagem. Um `EntityBodyTimeoutSec` positivo é um prazo absoluto do corpo nos motores de socket. `WithSocketRequestTimeouts` define os quatro valores de socket juntos. `UseSecurityHeaders` continua opt-in. Arquivos estáticos e `TFileResult` continuam enviando `X-Content-Type-Options: nosniff`.

## Endereço de escuta

Cada motor faz bind no único `BindAddress` (padrão `0.0.0.0`) e na porta que você configurar.

---

[← Claims Builder](claims-builder.md) | [Provedor de identidade →](identity-provider.md)
