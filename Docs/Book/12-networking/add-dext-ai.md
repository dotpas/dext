# AddDextAI

Default DX path for LLM chat. Providers (OpenAI, Anthropic, Ollama) already exist; this wires them through DI and an optional HTTP endpoint.

```pascal
uses Dext.AI;

TDextAIServiceExtensions.AddDextAI(Services, 'ollama:llama3.2');
// or
TDextAIServiceExtensions.AddDextAI(Services, TAgentConfig.OpenAI('gpt-4o'));
// set Config.ApiKey from env / options in your startup

TDextAIWebExtensions.MapAIChat(App);           // POST /ai/chat
TDextAIWebExtensions.MapAIChat(App, '/v1/chat');
```

Request / response:

```http
POST /ai/chat
{"message":"Explain DataAPI"}

{"answer":"...","success":true,"iterations":1}
```

Resolve in code:

```pascal
var Chat: IDextAIChat := ...;
Answer := Chat.Chat('Hello').FinalAnswer;
```

Streaming, MCP bridges, and RAG embeddings are deferred — see [S79](../../Specs/S79-AddDextAI.md).
