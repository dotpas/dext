---
name: dext-ai
description: Wire AddDextAI chat DX, SSE/Hub token streaming, MCP bridge, embeddings/RAG, and dext new ai-agent scaffolds. Use for Delphi LLM chat without manual provider factories.
---

# Dext AI (S79)

## Default chat DX

```pascal
uses Dext.AI;

TDextAIServiceExtensions.AddDextAI(Services, 'ollama:llama3.2');
// or TDextAIServiceExtensions.AddDextAI(Services, TAgentConfig.OpenAI('gpt-4o'));
TDextAIWebExtensions.MapAIChat(App);        // POST /ai/chat
TDextAIWebExtensions.MapAIChatStream(App);  // POST /ai/chat/stream (SSE)
```

Providers: `openai:…`, `anthropic:…`, `ollama:…`. Inject a custom `ILLMProvider` in tests — no cloud account required.

## Streaming

`IDextAIChat.ChatStream` emits tokens. SSE events: `token`, then `done` (or `error`).

```pascal
uses Dext.AI.Hubs.Streaming;

Streamer := TDextAIHubStreamer.Create;
try
  Streamer.StreamChat(Chat, 'Explain DataAPI',
    procedure(const Ev: TAiHubStreamEvent)
    begin
      // Ev.Kind / Ev.Payload → Hub clients
    end);
finally
  Streamer.Free;
end;
```

## MCP bridge

```pascal
uses Dext.AI.MCP.Bridge;

Bridge := TMCPDomainBridge.Create(Server, TMCPAllowAllPolicy.Create);
Bridge.MapDomain('orders.list',
  function(const Args: TJsonObject; const Ctx: TMCPBridgeContext): string
  begin
    Result := ListOrdersJson;
  end);
```

Policies: `TMCPAllowAllPolicy`, `TMCPDenyAllPolicy`, `TMCPNamedAllowPolicy`.

```bash
dext add mcp-tools
dext add mcp-tools --output src\Mcp
```

## Embeddings / RAG

```pascal
uses Dext.AI.Embeddings, Dext.AI.Rag, Dext.Search.Vector;

TDextEmbeddingsExtensions.AddDextEmbeddings(Services); // THashEmbeddings

Rag := TDextRagRetriever.Create(Embeddings, VectorStore, TextSearch, smHybrid);
Rag.Index('docs', '1', 'DataAPI OData filters');
Hits := Rag.Retrieve('docs', 'odata filter', 5);
```

Hash embeddings + in-memory vector store are unit-path stubs. Atlas Vector Search → skill `dext-mongo`.

## Scaffold

```bash
dext new ai-agent MyAgent
dext new ai-agent MyAgent --provider ollama:llama3.2
```

For MCP server RTTI tools see `dext-mcp`.
