# AddDextAI

Caminho DX padrão para chat com LLM. Os providers (OpenAI, Anthropic, Ollama) já existem; isto liga DI e um endpoint HTTP opcional.

```pascal
uses Dext.AI;

TDextAIServiceExtensions.AddDextAI(Services, 'ollama:llama3.2');
// ou
TDextAIServiceExtensions.AddDextAI(Services, TAgentConfig.OpenAI('gpt-4o'));

TDextAIWebExtensions.MapAIChat(App);           // POST /ai/chat
TDextAIWebExtensions.MapAIChat(App, '/v1/chat');
```

Requisição / resposta:

```http
POST /ai/chat
{"message":"Explique o DataAPI"}

{"answer":"...","success":true,"iterations":1}
```

No código:

```pascal
var Chat: IDextAIChat := ...;
Answer := Chat.Chat('Olá').FinalAnswer;
```

Streaming, pontes MCP e embeddings RAG ficam para depois — ver [S79](../../Specs/S79-AddDextAI.md).
