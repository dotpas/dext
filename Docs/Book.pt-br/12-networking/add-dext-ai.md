# AddDextAI

Caminho DX padrão para chat LLM. Os providers (OpenAI, Anthropic, Ollama) já existem; isto amarra DI, HTTP e um template de projeto opcional.

```pascal
uses Dext.AI;

TDextAIServiceExtensions.AddDextAI(Services, 'ollama:llama3.2');
// ou
TDextAIServiceExtensions.AddDextAI(Services, TAgentConfig.OpenAI('gpt-4o'));
// defina Config.ApiKey a partir de env / options no startup

TDextAIWebExtensions.MapAIChat(App);             // POST /ai/chat
TDextAIWebExtensions.MapAIChatStream(App);       // POST /ai/chat/stream (SSE)
```

## Chat JSON

```http
POST /ai/chat
{"message":"Explain DataAPI"}

{"answer":"...","success":true,"iterations":1}
```

## Streaming de tokens (SSE)

```http
POST /ai/chat/stream
{"message":"Explain DataAPI"}
```

Eventos:

```text
event: token
data: {"token":"Explain"}

event: token
data: {"token":" "}

event: done
data: {"answer":"...","success":true,"iterations":1}
```

Em código:

```pascal
var Chat: IDextAIChat := ...;
Chat.ChatStream('Hello',
  procedure(const Token: string)
  begin
    Write(Token);
  end);
```

## Streaming via Hub

`TDextAIHubStreamer` envia tokens para um sink no formato Hub (e guarda lista em memória para testes):

```pascal
uses Dext.AI.Hubs.Streaming;

Streamer := TDextAIHubStreamer.Create;
try
  Streamer.StreamChat(Chat, 'Explain DataAPI',
    procedure(const Ev: TAiHubStreamEvent)
    begin
      // Ev.Kind / Ev.Payload — encaminhe aos clientes Hub
    end);
finally
  Streamer.Free;
end;
```

## Bridge MCP + `dext add mcp-tools`

Ligue handlers de domínio e DataAPI a um servidor MCP com política de auth:

```pascal
uses Dext.AI.MCP.Bridge;

Bridge := TMCPDomainBridge.Create(Server, TMCPAllowAllPolicy.Create);
Bridge.MapDomain('orders.list',
  function(const Args: TJsonObject; const Ctx: TMCPBridgeContext): string
  begin
    Result := ListOrdersJson;
  end);
```

Políticas: `TMCPAllowAllPolicy`, `TMCPDenyAllPolicy`, `TMCPNamedAllowPolicy`. O contexto carrega `Principal` (`Anonymous` / `ForPrincipal`).

Scaffold no projeto:

```bash
dext add mcp-tools
dext add mcp-tools --output src\Mcp
```

## Embeddings e stubs RAG

```pascal
uses Dext.AI.Embeddings, Dext.AI.Rag, Dext.Search.Vector;

TDextEmbeddingsExtensions.AddDextEmbeddings(Services); // THashEmbeddings

Rag := TDextRagRetriever.Create(
  Embeddings, VectorStore, TextSearch, smHybrid);
Rag.Index('docs', '1', 'DataAPI OData filters');
Hits := Rag.Retrieve('docs', 'odata filter', 5);
```

Hash embeddings e o vector store em memória são stubs de unit path — troque o provider quando ligar modelo live ou Atlas Vector Search.

## Scaffold

```bash
dext new ai-agent MyAgent
dext new ai-agent MyAgent --provider ollama:llama3.2
```

Gera um host com `AddDextAI`, `MapAIChat` e `MapAIChatStream`. Ollama não precisa de API key; puxe um modelo local para smoke.

Ver [S79](../../Specs/S79-AddDextAI.md).
