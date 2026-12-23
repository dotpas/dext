# Servidor Nativo (High-Performance)

O Dext Framework inclui um motor de servidor HTTP nativo e de alta performance. Este motor ignora adaptadores padrão e se integra diretamente com APIs de alto desempenho do sistema operacional:
- **Windows**: Utiliza a API HTTP do kernel do Windows (`http.sys`) com processamento assíncrono.
- **Linux**: Utiliza chamadas de sistema `epoll` do Linux para loops de eventos de E/S não-bloqueantes.

Ao selecionar o motor nativo, você minimiza a sobrecarga no user-space (espaço do usuário), reduz a troca de contexto e atinge taxas de transferência HTTP e eficiência de recursos próximas ao limite do hardware.

## Principais Benefícios
1. **Integração com Kernel do SO**: O `http.sys` gerencia conexões TCP, handshakes SSL e cache de respostas dentro do próprio kernel do Windows, poupando ciclos de CPU do espaço do usuário.
2. **Parser HTTP Zero-Allocation**: O Dext utiliza um parser incremental altamente otimizado (`TDextIocpHttpParser`) que extrai segmentos de rota e cabeçalhos sem alocações na heap.
3. **Loops de Eventos de Alta Concorrência**: No Linux, o loop epoll gerencia milhares de conexões por thread simultaneamente utilizando sockets não-bloqueantes.

## Configuração

Para ativar o servidor nativo, faça um typecast da sua instância de `IWebHost` para `IWebApplication` e chame `.UseNativeServer`:

```pascal
program MyProject;

{$APPTYPE CONSOLE}

uses
  Dext.WebHost,
  Dext.Web;

var
  Builder: IWebHostBuilder;
  Host: IWebHost;
begin
  Builder := TDextWebHost.CreateDefaultBuilder;

  Builder.Configure(
    procedure(App: IApplicationBuilder)
    begin
      App.MapGet('/',
        procedure(Context: IHttpContext)
        begin
          Context.Response.Write('Olá do Servidor Nativo!');
        end);
    end);

  Host := Builder.Build;

  // Configura o Dext para usar o motor de servidor nativo HTTP.sys / epoll
  (Host as IWebApplication).UseNativeServer;

  Host.Run;
end.
```

## Opções de Configuração

Você pode ajustar o comportamento do motor nativo usando a estrutura `TServerEngineOptions`:

```pascal
var
  Options: TServerEngineOptions;
begin
  Options := TServerEngineOptions.Create;
  Options.IoThreadCount := 4; // Número de threads de trabalho (padrão é o número de núcleos da CPU; Http.Sys: 4 por processador lógico)
  Options.QueueLimit := 1000;  // Limite da fila de requisições pendentes
  
  // Aplicar as opções ao inicializar o builder
  // ...
end;
```

### Workers e receives do Http.Sys

Por padrão o engine Http.Sys inicia **quatro threads de trabalho por processador lógico** e mantém **um receive por processador lógico** postado no kernel. Os handlers normalmente esperam bancos de dados e chamadas remotas: os workers extras atendem requisições enquanto os outros esperam, e só rodam nesse momento, enquanto mais receives postados só congestionariam a completion port.

Cada padrão pode ser alterado na inicialização:

```pascal
App.UseNativeServer(TServerEngineOptions.Default
  .WithIoThreads(2 * TThread.ProcessorCount)  // workers
  .WithOutstandingReceives(16));              // receives no total
```

Como os receives são decididos, em ordem:

| opções | receives |
|---|---|
| `OutstandingReceives` definido | exatamente esse número |
| `IoThreadCount` definido | workers x `OutstandingReceiveDepth` (padrão 2, de 1 a 8), como nas versões anteriores |
| nenhum dos dois (o padrão) | um por processador lógico; `OutstandingReceiveDepth` não é usado |

Assim uma aplicação que define `IoThreadCount` mantém os receives que tinha antes. Com os workers automáticos, a profundidade não tem efeito: para mudar os receives, use `WithOutstandingReceives`.

## Gerenciamento de Threads com epoll no Linux

No Linux, o Dext implementa uma **Arquitetura Multi-Reactor** de alta performance combinada com balanceamento de carga ao nível de socket.

Em vez de ter uma única thread aceitando conexões e distribuindo-as para threads de trabalho (o que geraria um gargalo de disputa), o Dext distribui os loops de eventos diretamente na camada do sistema operacional:

1. **Multi-Reactor com SO_REUSEPORT**:
   Ao iniciar o servidor, o Dext cria um pool de threads de trabalho (`TDextEpollWorker`) correspondente à contagem de núcleos de CPU do sistema por padrão. Cada thread de trabalho possui sua própria instância isolada do `epoll` (`epoll_create1`) e faz o bind na mesma porta/IP de escuta utilizando a opção de socket `SO_REUSEPORT`. O kernel do Linux se encarrega de balancear as conexões de entrada diretamente entre os loops epoll de cada thread, eliminando a contenção na chamada `accept`.

2. **Loop de Eventos Edge-Triggered e One-Shot**:
   Cada worker thread monitora suas conexões no modo Edge-Triggered (`EPOLLET`) e One-Shot (`EPOLLONESHOT`). Essa combinação garante:
   - Máxima eficiência em notificações do `epoll_wait`.
   - Segurança de threads absoluta: uma vez que um socket cliente dispara um evento e é capturado por um worker, ele não disparará em nenhum outro loop de trabalho até que seja explicitamente rearmado.

3. **Despacho Assíncrono de Requisições**:
   Quando a thread de trabalho termina de ler e fazer o parse completo da requisição HTTP, ela não executa o manipulador na thread de E/S. Ela coloca a requisição no executor limitado. `MaxExecutorThreads` 0 usa a quantidade de CPUs. Assim a thread de E/S continua aceitando e lendo outras conexões, inclusive o discovery, enquanto um manipulador espera. A espera pelo lock do store de identidade fica no mesmo manipulador e sobe uma thread reserva do executor, então o discovery continua respondendo quando todas as threads do executor estariam presas, inclusive com mais de 66 requisições em espera. As threads reserva param depois que essas esperas acabam, e o executor volta à quantidade original de threads. Quando uma thread reserva para, a pilha e o objeto da thread são liberados enquanto o servidor está no ar. O pipeline roda uma vez para essa requisição em espera. A thread de E/S e as threads do executor pegam e devolvem os objetos de tarefa da requisição sob um lock, então duas requisições não recebem o mesmo objeto. `Start` só retorna depois que cada worker fez o bind e está escutando.

4. **Escrita Assíncrona e Rearme da Conexão**:
   - A thread do pool processa a requisição e gera a resposta HTTP.
   - Caso a resposta não possa ser completamente transmitida em uma única chamada de sistema `writev` não-bloqueante, o restante dos dados é agendado no epoll do worker sob o evento `EPOLLOUT` para ser escrito de forma assíncrona.
   - Assim que a escrita é finalizada, a conexão é rearmada no loop epoll para novas requisições (Keep-Alive) ou é fechada de forma limpa.

5. **Otimizações Avançadas no Kernel do Linux**:
   - **Afinidade de Núcleo (CPU Pinning)**: Vincula cada thread `TDextEpollWorker` a um núcleo físico de CPU dedicado usando `pthread_setaffinity_np` para eliminar trocas de contexto e degradação de cache.
   - **TCP_DEFER_ACCEPT**: Adia o despertar de worker threads até que dados úteis do cliente cheguem, reduzindo desperdício com conexões vazias.
   - **TCP Fast Open (TFO)**: Permite que pacotes SYN iniciais tragam dados de requisição, economizando um RTT.
   - **Transmissão Zero-Copy (sendfile)**: Transmissão de arquivos via `sendfile()` transfere dados diretamente do descritor de arquivo para o descritor de rede no nível do kernel, sem alocar memória em espaço do usuário.
   - **Context Pooling**: Reutiliza instâncias de `TDextEpollContext` a partir de um pool local da thread de trabalho, mitigando fragmentação de heap.
   - **Gerenciamento de Timeouts & Keep-Alive**: A varredura fecha a requisição em andamento quando a espera de cabeçalho, a taxa do corpo ou o prazo do corpo expira, e fecha a conexão keep-alive ociosa depois de `KeepAliveTimeoutSec`. Uma conexão cujo manipulador ainda está rodando está em uso, então a varredura não a fecha como ociosa. Um manipulador com mais de 120 segundos ainda pode responder. Uma espera de cabeçalho negativa deixa o cliente silencioso aberto.
   - **SO_LINGER e Drenagem**: Encerramento controlado usando a opção `SO_LINGER` para garantir o envio total de pacotes pendentes antes do fechamento.

## Escalonamento de Windows Processor Groups

Em máquinas Windows com alta contagem de núcleos (mais de 64 processadores lógicos), o sistema operacional divide os núcleos da CPU em **Processor Groups** (máximo de 64 núcleos por grupo). Por padrão, um processo é atribuído a apenas um grupo inicial, fazendo com que todos os outros grupos de núcleos fiquem ociosos.

O motor de servidor nativo do Dext resolve esse gargalo implementando o **Agendamento Ciente de Grupos de Processadores** (através da unit `Dext.Threading.ProcessorGroups`):
1. **Descoberta de Topologia**: Detecta automaticamente todos os grupos ativos e o número total de núcleos do sistema através da função `GetSystemLogicalProcessorCount`.
2. **Provisionamento Dinâmico**: Dimensiona as threads de trabalho sobre o total real de núcleos da máquina (ex. em um sistema com 2 grupos de 48 cores, 96 workers IOCP, ou 384 workers Http.Sys com quatro por processador lógico) em vez de se limitar ao grupo inicial.
3. **Balanceamento de Afinidade**: Distribui as threads de trabalho de E/S uniformemente em modo Round-Robin entre os grupos e núcleos disponíveis por meio do `SetThreadGroupAffinity` antes do início do loop de processamento.

Isso garante linearidade de escalabilidade e 100% de uso de CPU em todos os grupos de processadores e nós NUMA da máquina.

## Configuração de HTTPS/SSL no Kernel do Windows (`http.sys`)

Ao utilizar o motor nativo `.UseNativeServer` no Windows (`http.sys`), o processamento de criptografia TLS/HTTPS é delegado diretamente para o Kernel do Windows (SChannel), garantindo zero-copy e performance máxima.

No `http.sys`, o Kernel do Windows gerencia os certificados através da loja de certificados do sistema (`LocalMachine\My`).

### Opção 1: Configuração Automatizada via Dext CLI (Recomendado)

Execute a CLI do Dext como Administrador para gerar os certificados, importar as chaves e realizar o binding no Kernel de forma 100% automatizada:

```bash
dext dev-certs https --trust
```

### Opção 2: Configuração Manual via Terminal Administrador

Caso deseje vincular um certificado manual existente à porta no Kernel:

1. **Importar o pacote PKCS#12 (`.pfx`) com Chave Privada:**
   ```powershell
   Import-PfxCertificate -FilePath "server.pfx" -CertStoreLocation Cert:\LocalMachine\My -Password (ConvertTo-SecureString "dba" -AsPlainText -Force)
   ```

2. **Vincular o Thumbprint do Certificado à Porta no Kernel via `netsh`:**
   ```cmd
   netsh http add sslcert ipport=0.0.0.0:8080 certhash=SEU_THUMBPRINT_SHA1 appid={4f3b2c10-8a9b-4d7e-8f12-3456789abcde}
   ```

3. **Verificar os bindings ativos no Kernel:**
   ```cmd
   netsh http show sslcert ipport=0.0.0.0:8080
   ```

---

> netsh http add urlacl url=https://+:8080/ user=Everyone
> ```

---

## 🔒 HTTPS e TLS Nativo no Linux (`epoll` + OpenSSL)

No Linux (WSL2, Ubuntu, Debian ou RHEL), o Dext utiliza o motor **`epoll`** combinado com o **OpenSSL 3.x Memory BIO Engine** de forma totalmente desacoplada, garantindo criptografia TLS zero-copy de alta performance sem depender de proxies reversos (Nginx/HAProxy). O HTTPS do Epoll oferece só `http/1.1` no ALPN do TLS, então um client que também oferece `h2` segue em HTTP/1.1. Um `close_notify` TLS conta como desconexão. Uma requisição que chega com o `close_notify` no mesmo pacote ainda é respondida. Uma requisição seguinte que chega enquanto o primeiro manipulador espera fica na conexão e é respondida depois da primeira resposta. `IsConnected` não consome esses bytes. Depois do `close_notify`, `IsConnected` ainda percebe um FIN ou RST TCP posterior. Um fechamento durante o manipulador conta como desconexão, e a thread de I/O para de ler essa conexão, então um client que fecha não deixa a CPU ocupada até o manipulador terminar. Bytes que chegam depois do `close_notify` são descartados, então eles não deixam a leitura armada. Cada resposta guarda os próprios valores de `Set-Cookie`. Cada requisição guarda o próprio objeto de tarefa até o manipulador devolvê-lo. A leitura da query guarda um par grande e segue com os pares seguintes, e ainda para em 64 pares. Os bytes que chegam enquanto o manipulador roda ficam limitados a `MaxRequestBodySize`, 16 MiB por padrão; a leitura para nesse limite. Os headers da resposta são montados em um buffer que cresce até 64 KiB. Um bloco maior recebe 500 e o texto `Response headers are too large.` O Epoll ignora `SIGPIPE` e envia com um flag que não o levanta, então um reset do client antes da resposta não derruba o processo.

> [!IMPORTANT]
> O OpenSSL nativo vem **desligado** por padrão (`{.$DEFINE DEXT_ENABLE_SSL}` em `Sources/Common/Dext.inc`). Sem essa diretiva a instalação Linux64 não pede `libssl` no SDK. Para HTTPS, descomente `{$DEFINE DEXT_ENABLE_SSL}`, instale `libssl-dev`, atualize o cache do SDK Manager e recompile. Detalhes: [cannot find -lcrypto](../../Articles/2026-08-28-dext-openssl-linux-sdk-cannot-find-lcrypto-pt-br.md).

### 1. Pacotes Necessários no Linux

Instale as bibliotecas de desenvolvimento do OpenSSL:

```bash
# Ubuntu / Debian / WSL2
sudo apt update
sudo apt install -y libssl-dev openssl

# RHEL / AlmaLinux / Rocky Linux
sudo dnf install -y openssl-devel openssl
```

### 2. Gerando Certificados de Desenvolvimento com OpenSSL

```bash
# 1. Gerar Chave Privada da CA e Certificado Raiz
openssl req -x509 -newkey rsa:4096 -nodes -keyout ca.key -out ca.crt -days 365 -subj "/CN=Dext Test CA"

# 2. Gerar Chave Privada do Servidor e CSR
openssl req -newkey rsa:2048 -nodes -keyout server.key -out server.csr -subj "/CN=localhost"

# 3. Assinar o Certificado com Extensão SAN (Subject Alternative Name)
openssl x509 -req -in server.csr -CA ca.crt -CAkey ca.key -CAcreateserial -out server.crt -days 365 \
  -extfile <(printf "subjectAltName=DNS:localhost,IP:127.0.0.1")
```

### 3. Código em Pascal (Servidor Nativo Linux)

```pascal
var
  App: IWebApplication;
begin
  App := TWebApplication.Create;

  // No Linux, o Dext ativa automaticamente o epoll com OpenSSL 3.x Memory BIOs
  App.UseNativeServer(
    ServerEngineOptions
      .WithHttps(True)
  );

  App.MapGet('/ping', function(Req: IHttpRequest; Res: IHttpResponse)
  begin
    Res.Send('PONG over HTTPS (Linux epoll)');
  end);

  App.Run(8443);
end.
```

### 4. Testando a Conexão com `curl`

```bash
curl --cacert ca.crt https://localhost:8443/ping
# Resposta esperada: PONG over HTTPS (Linux epoll)
```

## Limites da requisição e gancho de accept

IOCP, HttpSys e Epoll aplicam `MaxRequestBodySize` (padrão 16 MiB) e respondem 413 quando o corpo é maior. O Epoll espera o corpo inteiro, decodifica chunked e usa as mesmas regras estritas de `Content-Length` do IOCP. Corpo chunked com LF sozinho recebe 400.

No Http.sys, `HeaderWaitTimeoutSec` e `EntityBodyTimeoutSec` valem 0 por padrão, o que mantém o padrão do sistema. No IOCP e no Epoll, 0 usa espera de cabeçalho de 30 segundos. `MinRequestBodyDataRate` 0 usa 240 bytes por segundo depois de 5 segundos. Um valor negativo de espera de cabeçalho ou de `MinRequestBodyDataRate` desliga essa checagem. Um `EntityBodyTimeoutSec` positivo fecha a requisição de socket cujo corpo ainda está incompleto.

`OnAcceptConnection` pode recusar um peer antes do TLS no IOCP e no Epoll. O HttpSys aplica o gancho no despacho e responde 403. No HTTPS do Epoll, no IOCP com Schannel e no HttpSys, `IDextTlsInfo` informa versão, cipher e grupo TLS negociados quando o provedor ou o sistema informa esses valores.

Veja [Endurecimento de segurança](../03-autenticacao/security-hardening.md).
