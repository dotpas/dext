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

## Scaffold

```bash
dext new ai-agent MyAgent
dext new ai-agent MyAgent --provider ollama:llama3.2
```

Generates a host with `AddDextAI`, `MapAIChat`, and `MapAIChatStream`. Ollama needs no API key; pull a model locally for smoke tests.

MCP bridges, Hub streaming, and RAG embeddings remain deferred — see [S79](../../Specs/S79-AddDextAI.md).
