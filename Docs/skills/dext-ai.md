---
name: dext-ai
description: Wire AddDextAI chat DX, SSE token streaming, and dext new ai-agent scaffolds. Use for Delphi LLM chat endpoints without manual provider factories.
---

# Dext AI (S79)

## Default chat DX

```pascal
uses Dext.AI;

TDextAIServiceExtensions.AddDextAI(Services, 'ollama:llama3.2');
TDextAIWebExtensions.MapAIChat(App);        // POST /ai/chat
TDextAIWebExtensions.MapAIChatStream(App);  // POST /ai/chat/stream (SSE)
```

Providers: `openai:…`, `anthropic:…`, `ollama:…`. Inject a custom `ILLMProvider` in tests — no cloud account required.

## Streaming

`IDextAIChat.ChatStream` emits word tokens after the completion. SSE events: `token`, then `done` (or `error`).

## Scaffold

```bash
dext new ai-agent MyAgent
dext new ai-agent MyAgent -p ollama:llama3.2
```

Also: `dext new web`, `dext new console`.

## Deferred

- `dext add mcp-tools`
- Hub streaming
- Native provider NDJSON streams
- RAG / embeddings (S82)
- MCP service bridge

For MCP servers see `dext-mcp`.
