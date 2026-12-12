# S79: AddDextAI — Project DX for AI

**Status:** Implementing (local MVP)  
**Depends on:** Existing `Dext.AI.Agent`, `Dext.AI.Graph`, `Dext.AI.MCP`; S82 (RAG stores later)  
**Wave:** C  
**See also:** [EVOLUTION_2026.md](../roadmap/EVOLUTION_2026.md)

## Goal

Make AI integration a few lines in a Dext app — providers already exist; ergonomics do not.

## Scope (shipped)

- `AddDextAI` / `provider:model` config (`openai:…`, `anthropic:…`, `ollama:…`)
- `IDextAIChat` façade over `TAgentRunner` (+ `ChatStream` token callback)
- `MapAIChat` POST JSON + `MapAIChatStream` POST SSE (`token` / `done` / `error`)
- Inject custom `ILLMProvider` for tests (no cloud account)
- CLI: `dext new ai-agent` (also `web` / `console` templates)

## Local stubs (this wave)

- MCP domain/DataAPI bridge with auth policy (`Dext.AI.MCP.Bridge`)
- Embeddings + RAG stub (`Dext.AI.Embeddings`, `Dext.Search.Vector`, `Dext.AI.Rag`)

## Deferred

- `dext add mcp-tools`
- Hub-based token streaming (SSE shipped)
- Native provider token streams (Ollama/OpenAI NDJSON) — MVP chunks the completed answer
- Live embedding providers / Atlas Vector Search

## Non-goals

- Replacing Agent/Graph engines
- Hosting models inside Dext

## Acceptance

- [x] `AddDextAI('ollama:llama3.2')` registers chat without manual factory wiring
- [x] `MapAIChat` exposes POST `/ai/chat` with JSON message/answer
- [x] `MapAIChatStream` exposes POST `/ai/chat/stream` SSE token + done events
- [x] `dext new ai-agent` scaffolds chat + stream endpoints (Ollama default)
- [x] Book chapter + skill files teach `AddDextAI` as the default path
