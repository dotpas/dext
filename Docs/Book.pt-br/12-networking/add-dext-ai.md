# AddDextAI

Caminho DX padrão para chat com LLM. Os providers (OpenAI, Anthropic, Ollama) já existem; isto liga DI, HTTP e um template de projeto opcional.

```pascal
uses Dext.AI;

TDextAIServiceExtensions.AddDextAI(Services, 'ollama:llama3.2');
// ou
TDextAIServiceExtensions.AddDextAI(Services, TAgentConfig.OpenAI('gpt-4o'));
// defina Config.ApiKey via env / options no startup

TDextAIWebExtensions.MapAIChat(App);             // POST /ai/chat
TDextAIWebExtensions.MapAIChatStream(App);       // POST /ai/chat/stream (SSE)
```

## Chat JSON

```http
POST /ai/chat
{"message":"Explique o DataAPI"}

{"answer":"...","success":true,"iterations":1}
```

## Streaming de tokens (SSE)

```http
POST /ai/chat/stream
{"message":"Explique o DataAPI"}
```

Eventos:

```text
event: token
data: {"token":"Explique"}

event: done
data: {"answer":"...","success":true,"iterations":1}
```

No código:

```pascal
var Chat: IDextAIChat := ...;
Chat.ChatStream('Olá',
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

Gera um host com `AddDextAI`, `MapAIChat` e `MapAIChatStream`. Ollama não pede API key; baixe um modelo local para smoke.

Pontes MCP, streaming via Hubs e embeddings RAG ficam adiados — ver [S79](../../Specs/S79-AddDextAI.md).
