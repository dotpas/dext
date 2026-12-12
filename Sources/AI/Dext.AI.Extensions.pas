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
{  S79 — AddDextAI DI registration.                                         }
{                                                                           }
{***************************************************************************}
unit Dext.AI.Extensions;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.TypInfo,
  Dext.DI.Interfaces,
  Dext.DI.Core,
  Dext.AI.Agent.Contracts,
  Dext.AI.Agent.Factory,
  Dext.AI.Chat;

type
  /// <summary>Parses <c>provider:model</c> strings into <see cref="TAgentConfig"/>.</summary>
  TDextAIConfig = class
  public
    /// <summary>
    ///   Examples: <c>openai:gpt-4o</c>, <c>anthropic:claude-sonnet-4-6</c>,
    ///   <c>ollama:llama3.2</c>.
    /// </summary>
    class function FromProviderString(const AProviderString: string;
      const AApiKey: string = ''; const ABaseUrl: string = ''): TAgentConfig; static;
  end;

  /// <summary>Service collection helpers for Dext AI.</summary>
  TDextAIServiceExtensions = class
  public
    /// <summary>Registers <see cref="ILLMProvider"/> and <see cref="IDextAIChat"/> from config.</summary>
    class function AddDextAI(const AServices: IServiceCollection;
      const AConfig: TAgentConfig): IServiceCollection; overload; static;
    /// <summary>Registers from a <c>provider:model</c> string.</summary>
    class function AddDextAI(const AServices: IServiceCollection;
      const AProviderString: string; const AApiKey: string = '';
      const ABaseUrl: string = ''): IServiceCollection; overload; static;
    /// <summary>Registers a pre-built provider (tests / custom backends).</summary>
    class function AddDextAI(const AServices: IServiceCollection;
      const AProvider: ILLMProvider; const AConfig: TAgentConfig): IServiceCollection; overload; static;
  end;

implementation

{ TDextAIConfig }

class function TDextAIConfig.FromProviderString(const AProviderString: string;
  const AApiKey, ABaseUrl: string): TAgentConfig;
var
  ProviderName, ModelName: string;
begin
  TLLMFactory.ParseProviderString(AProviderString, ProviderName, ModelName);
  if SameText(ProviderName, 'openai') then
  begin
    if ModelName = '' then
      ModelName := 'gpt-4o';
    Result := TAgentConfig.OpenAI(ModelName);
  end
  else if SameText(ProviderName, 'anthropic') then
  begin
    if ModelName = '' then
      ModelName := 'claude-sonnet-4-6';
    Result := TAgentConfig.Anthropic(ModelName);
  end
  else if SameText(ProviderName, 'ollama') then
  begin
    if ModelName = '' then
      ModelName := 'llama3.2';
    Result := TAgentConfig.Ollama(ModelName);
  end
  else
    raise ELLMProviderError.CreateFmt(
      'Unknown AI provider "%s". Use openai, anthropic, or ollama.', [ProviderName]);

  Result.ProviderString := AProviderString;
  Result.ApiKey := AApiKey;
  if ABaseUrl <> '' then
    Result.BaseUrl := ABaseUrl;
end;

{ TDextAIServiceExtensions }

class function TDextAIServiceExtensions.AddDextAI(const AServices: IServiceCollection;
  const AProvider: ILLMProvider; const AConfig: TAgentConfig): IServiceCollection;
begin
  if AServices = nil then
    raise EArgumentNilException.Create('AServices');
  if AProvider = nil then
    raise EArgumentNilException.Create('AProvider');

  // Provider is reachable via IDextAIChat.Provider
  AServices.AddSingleton(
    TServiceType.FromInterface(TypeInfo(IDextAIChat)),
    TDextAIChat.Create(AProvider, AConfig));
  Result := AServices;
end;

class function TDextAIServiceExtensions.AddDextAI(const AServices: IServiceCollection;
  const AConfig: TAgentConfig): IServiceCollection;
begin
  Result := AddDextAI(AServices, TLLMFactory.CreateProvider(AConfig), AConfig);
end;

class function TDextAIServiceExtensions.AddDextAI(const AServices: IServiceCollection;
  const AProviderString, AApiKey, ABaseUrl: string): IServiceCollection;
begin
  Result := AddDextAI(AServices, TDextAIConfig.FromProviderString(AProviderString, AApiKey, ABaseUrl));
end;

end.
