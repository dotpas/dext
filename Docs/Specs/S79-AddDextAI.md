# S79: AddDextAI — Project DX for AI

**Status:** Draft  
**Depends on:** Existing `Dext.AI.Agent`, `Dext.AI.Graph`, `Dext.AI.MCP`; S82 (RAG stores)  
**Wave:** C  
**See also:** [EVOLUTION_2026.md](../roadmap/EVOLUTION_2026.md)

## Goal

Make AI integration a few lines in a Dext app — providers already exist; ergonomics do not.

## Scope

- `services.AddDextAI` / config (`openai:gpt-4o`, `anthropic:…`, `ollama:…`)
- `App.MapAIChat` (and optional tools endpoint)
- CLI: `dext new ai-agent`, `dext add mcp-tools`
- Token streaming via SSE/Hubs
- MCP bridge from application services / DataAPI with auth policy
- Embeddings registration plugs into `Dext.Search` vector mode (S82)

## Non-goals

- Replacing Agent/Graph engines
- Hosting models inside Dext

## Acceptance

- [ ] New project template runs chat against Ollama with no manual wiring beyond config
- [ ] Book chapter + skill files teach `AddDextAI` as the default path
