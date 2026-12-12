# S79: AddDextAI — Project DX for AI

**Status:** Implementing (MVP sketch)  
**Depends on:** Existing `Dext.AI.Agent`, `Dext.AI.Graph`, `Dext.AI.MCP`; S82 (RAG stores later)  
**Wave:** C  
**See also:** [EVOLUTION_2026.md](../roadmap/EVOLUTION_2026.md)

## Goal

Make AI integration a few lines in a Dext app — providers already exist; ergonomics do not.

## Scope (sketch / done)

- `AddDextAI` / `provider:model` config (`openai:…`, `anthropic:…`, `ollama:…`) — done
- `IDextAIChat` façade over `TAgentRunner` — done
- `MapAIChat` POST endpoint helper — done
- Inject custom `ILLMProvider` for tests — done

## Deferred

- CLI: `dext new ai-agent`, `dext add mcp-tools`
- Token streaming via SSE/Hubs
- MCP bridge from application services / DataAPI with auth policy
- Embeddings registration into `Dext.Search` vector mode (S82)

## Non-goals

- Replacing Agent/Graph engines
- Hosting models inside Dext

## Acceptance

- [x] `AddDextAI('ollama:llama3.2')` registers chat without manual factory wiring
- [x] `MapAIChat` exposes POST `/ai/chat` with JSON message/answer
- [ ] New project template runs chat against Ollama with no manual wiring beyond config
- [x] Book chapter + skill files teach `AddDextAI` as the default path
