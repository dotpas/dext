# Cliente REST

O módulo `Dext.Net` fornece um cliente HTTP moderno, fluente e de alto desempenho para Delphi. Ele é construído sobre o `THttpClient` nativo, mas adiciona pool de conexões robusto, serialização automática e uma API amigável inspirada em frameworks modernos como Refit e RestSharp.

## Instalação

O Cliente REST faz parte do pacote `Dext.Net`. Certifique-se de que seu projeto referencie as seguintes units:

```pascal
uses
  Dext.Net.RestClient,
  Dext.Net.RestRequest,
  Dext.Threading.Async;
```

## Uso Básico

O record `TRestClient` fornece uma interface fluente para fazer requisições HTTP. Use `Create` para inicializá-lo com uma URL base e, em seguida, encadeie métodos para construir e executar a requisição.

```pascal
var
  LClient: TRestClient;
begin
  LClient := TRestClient.Create('https://api.example.com');
  
  LClient.Get('/users/1')
    .OnComplete(
      procedure(Res: IRestResponse)
      begin
        Writeln('Status: ', Res.StatusCode); // 200
        Writeln('Body: ', Res.ContentString);
      end)
    .Start;
end;
```

> [!NOTE]
> `TRestClient` é um record leve. Ele usa um pool de conexões compartilhado e thread-safe internamente, então você pode criar instâncias de forma econômica sem se preocupar com exaustão de sockets.

## Fazendo Requisições

### Build de Requisições

A API fluente suporta todos os verbos HTTP padrão:

```pascal
Client.Get('/resource');
Client.Post('/resource');
Client.Put('/resource');
Client.Delete('/resource');
Client.Patch('/resource');
```

#### Modo Builder (`Request`)

Enquanto os métodos diretos `Get`, `Post`, etc., são ideais para disparar requisições rápidas, o Dext fornece o portal `.Request` para construções complexas. Isso separa a *intenção de execução* da *configuração da requisição*.

```pascal
Client.Request
  .Post('/users')
  .Header('X-Custom', 'Value')
  .QueryParam('debug', 'true')
  .Body(LMyDto)
  .Execute<TResponse>
  .OnComplete(...)
  .Start;
```

### Adicionando Headers e Query Parameters

Você pode adicionar headers e parâmetros de consulta facilmente usando o padrão builder:

```pascal
Client.Get('/search')
  .Header('Authorization', 'Bearer my-token')
  .Header('X-Custom-Header', 'Value')
  .QueryParam('q', 'delphi')
  .QueryParam('page', '1')
  .Start;
```

### Parâmetros de Consulta Condicionais (Conditional Query Parameters)

Ao construir URLs dinâmicas, muitas vezes você precisa omitir parâmetros opcionais (como filtros ou buscas) ou aplicar valores padrão. O Dext fornece três helpers altamente ergonômicos e com **zero alocação de memória** no heap para lidar com isso de forma fluente:

#### `QueryParamIfNotEmpty(const AName, AValue: string)`
Adiciona o parâmetro de consulta apenas quando o valor não estiver vazio e não for composto unicamente por espaços em branco. Ele valida a string in-place para evitar alocações desnecessárias.

```pascal
Client.Request.Get('/v1/products')
  .QueryParamIfNotEmpty('search', SearchStr) // Ignorado se SearchStr for '' ou '   '
  .Start;
```

#### `QueryParam(const AName, AValue, ADefault: string)` (Sobreposição/Overload)
Usa `AValue` se não estiver vazio/blank. Se `AValue` estiver vazio/blank, recorre ao `ADefault` (higienizado com Trim). Se ambos estiverem em branco, o parâmetro é totalmente omitido da URL.

```pascal
Client.Request.Get('/v1/users')
  .QueryParam('page', PageStr, '1') // Usa '1' se PageStr for vazio/blank
  .Start;
```

#### `QueryParamIf(const AName, AValue: string; AInclude: Boolean)`
Adiciona o parâmetro apenas se a condição booleana `AInclude` for `True`.

```pascal
Client.Request.Get('/v1/reports')
  .QueryParamIf('deleted', 'true', ShowDeleted) // Adicionado apenas se ShowDeleted for True
  .Start;
```

#### `QueryParam(const AName, AValue: string; AInclude: Boolean)` (Sobreposição/Overload)
Como alternativa, você pode usar a sobreposição de `QueryParam` com um terceiro argumento booleano para uma sintaxe compacta semelhante à do RestSharp (.NET). O parâmetro é adicionado apenas se `AInclude` for `True`.

```pascal
Client.Request.Get('/v1/reports')
  .QueryParam('deleted', 'true', ShowDeleted) // Adicionado apenas se ShowDeleted for True
  .Start;
```


### Corpo da Requisição (Body)

Para requisições `POST` e `PUT`, você pode fornecer um corpo:

**Corpo JSON (Serialização Automática)**
```pascal
var
  LUser: TUser;
begin
  LUser := TUser.Create('John Doe');
  try
    Client.Post('/users')
      .Body(LUser) // Automaticamente serializado para JSON
      .Start;
  finally
    LUser.Free;
  end;
end;
```

**Corpo String (Raw)**
```pascal
Client.Post('/data')
  .JsonBody('{"name": "test"}')
  .Start;
```

**Corpo Stream**
```pascal
Client.Post('/upload')
  .Body(LFileStream)
  .Start;
```

#### Configurando o Content-Type

Por padrão, quando você envia uma requisição com corpo, o cliente define automaticamente o Content-Type como JSON (`application/json`). Você pode personalizar o cabeçalho `Content-Type` usando o método fluente `ContentType` passando o enum `TDextContentType` ou usando um dos métodos de atalho integrados:

```pascal
// Usando o enum
Client.Post('/data', BodyStream)
  .ContentType(TDextContentType.ctFormUrlEncoded)
  .Start;

// Usando os métodos de atalho
Client.Post('/data', BodyStream)
  .ContentTypeForm // application/x-www-form-urlencoded
  .Start;
```

Os tipos de conteúdo suportados e seus respectivos métodos de atalho são:

| Valor do Enum | Método de Atalho | Valor do Cabeçalho |
| :--- | :--- | :--- |
| `ctJson` | `ContentTypeJson` | `application/json` |
| `ctXml` | `ContentTypeXml` | `application/xml` |
| `ctFormUrlEncoded` | `ContentTypeForm` | `application/x-www-form-urlencoded` |
| `ctMultipartFormData` | `ContentTypeMultipart` | `multipart/form-data` |
| `ctBinary` | `ContentTypeBinary` | `application/octet-stream` |
| `ctText` | `ContentTypePlainText` | `text/plain` |

#### Dados Multipart / Form Data

Para enviar arquivos ou campos em uma requisição `multipart/form-data`, use os helpers fluentes de form-data. Se a API de destino exigir tipos MIME específicos para campos individuais (como `application/json` para um payload de configurações), você pode passar um parâmetro opcional de tipo de conteúdo para `AddFormField`:

```pascal
Client.Request
  .Post('/submit')
  // Adiciona campos de formulário padrão
  .AddFormField('name', 'John Doe')
  // Adiciona um campo com um Content-Type específico
  .AddFormField('query', '{"IsTrue":true}', 'application/json')
  // Adiciona arquivos
  .AddFile('avatar', 'C:\path\to\avatar.png', 'image/png')
  .Execute
  .Start;
```

#### Suporte a Records e Coleções

O Dext REST Client suporta nativamente **records** e **arrays de records** como DTOs, eliminando a necessidade de gerenciar memória manualmente para objetos simples.

```pascal
type
  TUserRecord = record
    Id: Integer;
    Name: string;
  end;

var
  LUser: TUserRecord;
begin
  // Enviar um record
  Client.Post<TUserRecord>('/users', LUser).Start;
  
  // Enviar uma lista de records (TArray)
  var LUsers: TArray<TUserRecord>;
  Client.Request.Post('/users/batch')
    .BodyArray<TUserRecord>(LUsers)
    .Execute
    .Start;
end;
```

## Manipulando Respostas

Você pode manipular respostas como strings brutas, streams ou objetos tipados. 

### Verificação de Sucesso

O `IRestResponse` fornece a propriedade `IsSuccess` para verificar rapidamente se o status code está na faixa de sucesso (200-299).

```pascal
Client.Get('/users/1')
  .OnComplete(
    procedure(Res: IRestResponse)
    begin
      if Res.IsSuccess then
        Writeln('Operação realizada com sucesso!')
      else
        Writeln('Falha: ', Res.StatusCode);
    end)
  .Start;
```

### Respostas Tipadas (Deserialização)

Use `Get<T>`, `Post<T>`, etc., ou `.Execute<T>` para deserializar automaticamente a resposta JSON em um objeto ou record Delphi.

```pascal
  .Get<TUser>('/users/1') // Retorna TAsyncBuilder<TUser>
  .OnComplete(
    procedure(User: TUser)
    begin
      Writeln('User: ', User.Name);
    end)
  .Start;
```

## Assincronismo e Cancelamento

O cliente é totalmente integrado com `Dext.Threading.Async`.

### Execução Síncrona

Se você precisar bloquear a thread atual e esperar pelo resultado (ex: em uma aplicação console ou worker em background), use `.Await`.

```pascal
var Res := Client.Get<TUser>('/users/1')
  .Await; // Bloqueia a thread até completar
```

### Encadeamento de Operações

```pascal
Client.Get<TToken>('/auth/token')
  .ThenBy<TUser>(
    function(Token: TToken): TUser
    begin
      // Usa o token para obter o perfil do usuário
      Result := Client.Get('/profile')
        .Header('Authorization', Token.AccessToken)
        .Execute<TUser> // Ou use Get<TUser> diretamente se não precisar de headers
        .Await; // Espera síncrona dentro da task async
    end)
  .OnComplete(procedure(User: TUser) ... )
  .Start;
```

### Cancelamento

Passe um `ICancellationToken` para cancelar requisições de longa duração.

```pascal
var
  LTokenSource: ICancellationTokenSource;
begin
  LTokenSource := TCancellationTokenSource.Create;
  
  Client.Get('/long-process')
    .Cancellation(LTokenSource.Token)
    .Start;
    
  // ... depois ...
  LTokenSource.Cancel;
end;
```

## Connection Pooling

O cliente `Dext.Net` usa um pool de conexões de alto desempenho e thread-safe (`TConnectionPool`). 

- **Reutilização Eficiente**: Instâncias nativas de `THttpClient` são reutilizadas, evitando o overhead de criar novas conexões TCP e handshakes SSL para cada requisição.
- **Thread Safety**: O pool é totalmente thread-safe. Você pode compartilhar instâncias de `TRestClient` ou criar novas em múltiplas threads sem bloqueios manuais.
- **Limpeza Automática**: Conexões obsoletas são gerenciadas automaticamente.

## Autenticação

## Redirects e certificados

O cliente não segue redirects HTTP por padrão. Erros de certificado são rejeitados, a menos que você chame `IgnoreCertificateErrors`. O TLS do Indy aceita apenas TLS 1.2.

O cliente suporta provedores de autenticação plugáveis via `IAuthenticationProvider`.

```pascal
// Bearer Token
Client.Auth(TBearerAuthProvider.Create('my-jwt-token'));

// Basic Auth
Client.Auth(TBasicAuthProvider.Create('user', 'password'));

// API Key
Client.Auth(TApiKeyAuthProvider.Create('X-API-Key', '12345'));
```

## Suporte a Versões Legadas do Delphi e Fallback Indy

Para garantir compatibilidade com versões antigas do Delphi (Delphi XE2 a XE7), que não possuem o framework nativo `System.Net.HttpClient` (introduzido apenas no XE8), o `Dext.Net` oferece um mecanismo de **Fallback Automático usando Indy** (`TIdHTTP`).

### Como Funciona

O framework detecta em tempo de compilação a versão do Delphi e a presença da biblioteca nativa `System.Net`.
- Em **Delphi XE8 ou superior**, o motor padrão de HTTP é o `TDextNetHttpEngine` (baseado em `System.Net.HttpClient`).
- Em **Delphi XE2 até XE7**, o motor é configurado automaticamente para `TDextIndyHttpEngine` (baseado no componente Indy `TIdHTTP`).

Você também pode forçar o uso do Indy mesmo em versões modernas do Delphi definindo a diretiva de compilação global `DEXT_FORCE_INDY`.

### Dependência do OpenSSL

Ao utilizar o fallback com Indy (seja em versões legadas ou ao forçar via diretiva), as requisições HTTPS (TLS/SSL) necessitam das bibliotecas dinâmicas do OpenSSL presentes no diretório do executável ou no path do sistema:

- **Windows**: `ssleay32.dll` e `libeay32.dll`
- **Linux/Android/macOS**: As bibliotecas nativas de OpenSSL instaladas no sistema.

> [!WARNING]
> Sem as DLLs corretas do OpenSSL em conjunto com o Indy, qualquer requisição HTTPS resultará em uma exceção de SSL no runtime. Certifique-se de implantar estas dependências junto ao seu executável ao direcionar IDEs legadas.

