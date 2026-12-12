{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-11-15                                                      }
{                                                                           }
{  S79 — Facade for AddDextAI / MapAIChat / streaming.                      }
{                                                                           }
{***************************************************************************}
unit Dext.AI;

{$I Dext.inc}

interface

uses
  Dext.AI.Agent.Contracts,
  Dext.AI.Agent.Factory,
  Dext.AI.Agent.Runner,
  Dext.AI.Chat,
  Dext.AI.Streaming,
  Dext.AI.Embeddings,
  Dext.AI.Extensions,
  Dext.AI.Web;

type
  ILLMProvider = Dext.AI.Agent.Contracts.ILLMProvider;
  TAgentConfig = Dext.AI.Agent.Contracts.TAgentConfig;
  TAgentResult = Dext.AI.Agent.Contracts.TAgentResult;
  TLLMMessage = Dext.AI.Agent.Contracts.TLLMMessage;
  TLLMResponse = Dext.AI.Agent.Contracts.TLLMResponse;
  ELLMProviderError = Dext.AI.Agent.Contracts.ELLMProviderError;

  TLLMFactory = Dext.AI.Agent.Factory.TLLMFactory;
  TAgentRunner = Dext.AI.Agent.Runner.TAgentRunner;

  IDextAIChat = Dext.AI.Chat.IDextAIChat;
  TDextAIChat = Dext.AI.Chat.TDextAIChat;

  TAITokenCallback = Dext.AI.Streaming.TAITokenCallback;
  TDextAIStream = Dext.AI.Streaming.TDextAIStream;

  IDextEmbeddings = Dext.AI.Embeddings.IDextEmbeddings;
  THashEmbeddings = Dext.AI.Embeddings.THashEmbeddings;
  TDextEmbeddingsExtensions = Dext.AI.Embeddings.TDextEmbeddingsExtensions;

  TDextAIConfig = Dext.AI.Extensions.TDextAIConfig;
  TDextAIServiceExtensions = Dext.AI.Extensions.TDextAIServiceExtensions;
  TDextAIWebExtensions = Dext.AI.Web.TDextAIWebExtensions;

implementation

end.
