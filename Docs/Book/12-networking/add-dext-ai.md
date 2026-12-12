# AddDextAI

Default DX path for LLM chat. Providers (OpenAI, Anthropic, Ollama) already exist; this wires them through DI, HTTP, and an optional project template.

```pascal
uses Dext.AI;

TDextAIServiceExtensions.AddDextAI(Services, 'ollama:llama3.2');
// or
TDextAIServiceExtensions.AddDextAI(Services, TAgentConfig.OpenAI('gpt-4o'));
// set Config.ApiKey from env / options in your startup

TDextAIWebExtensions.MapAIChat(App);             // POST /ai/chat
TDextAIWebExtensions.MapAIChatStream(App);       // POST /ai/chat/stream (SSE)
```

## JSON chat

```http
POST /ai/chat
{"message":"Explain DataAPI"}

{"answer":"...","success":true,"iterations":1}
```

## Token streaming (SSE)

```http
POST /ai/chat/stream
{"message":"Explain DataAPI"}
```

Events:

```text
event: token
data: {"token":"Explain"}

event: token
data: {"token":" "}

event: done
data: {"answer":"...","success":true,"iterations":1}
```

In code:

```pascal
var Chat: IDextAIChat := ...;
Chat.ChatStream('Hello',
  procedure(const Token: string)
  begin
    Write(Token);
  end);
```

## Hub token streaming

`TDextAIHubStreamer` fans tokens into a Hub-shaped sink (and keeps an in-memory event list for tests):

```pascal
uses Dext.AI.Hubs.Streaming;

Streamer := TDextAIHubStreamer.Create;
try
  Streamer.StreamChat(Chat, 'Explain DataAPI',
    procedure(const Ev: TAiHubStreamEvent)
    begin
      // Ev.Kind / Ev.Payload — forward to Hub clients
    end);
finally
  Streamer.Free;
end;
```

## MCP bridge + `dext add mcp-tools`

Bridge domain and DataAPI handlers onto an MCP server with an auth policy:

```pascal
uses Dext.AI.MCP.Bridge;

Bridge := TMCPDomainBridge.Create(Server, TMCPAllowAllPolicy.Create);
Bridge.MapDomain('orders.list',
  function(const Args: TJsonObject; const Ctx: TMCPBridgeContext): string
  begin
    Result := ListOrdersJson;
  end);
```

Policies: `TMCPAllowAllPolicy`, `TMCPDenyAllPolicy`, `TMCPNamedAllowPolicy`. Context carries `Principal` (`Anonymous` / `ForPrincipal`).

Scaffold stubs into a project:

```bash
dext add mcp-tools
dext add mcp-tools --output src\Mcp
```

## Embeddings and RAG stubs

```pascal
uses Dext.AI.Embeddings, Dext.AI.Rag, Dext.Search.Vector;

TDextEmbeddingsExtensions.AddDextEmbeddings(Services); // THashEmbeddings

Rag := TDextRagRetriever.Create(
  Embeddings, VectorStore, TextSearch, smHybrid);
Rag.Index('docs', '1', 'DataAPI OData filters');
Hits := Rag.Retrieve('docs', 'odata filter', 5);
```

Hash embeddings and the in-memory vector store are unit-path stubs — swap providers when you wire a live model or Atlas Vector Search.

## Scaffold

```bash
dext new ai-agent MyAgent
dext new ai-agent MyAgent --provider ollama:llama3.2
```

Generates a host with `AddDextAI`, `MapAIChat`, and `MapAIChatStream`. Ollama needs no API key; pull a model locally for smoke tests.

See [S79](../../Specs/S79-AddDextAI.md).
