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
{  S79 — Thin chat façade over TAgentRunner / ILLMProvider.                 }
{                                                                           }
{***************************************************************************}
unit Dext.AI.Chat;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  Dext.AI.Agent.Contracts,
  Dext.AI.Agent.Runner,
  Dext.AI.Streaming;

type
  /// <summary>Application-facing chat entry point registered by AddDextAI.</summary>
  IDextAIChat = interface
    ['{A8A27901-7900-4B11-9C01-ABCDEF000079}']
    function Chat(const AUserMessage: string): TAgentResult;
    /// <summary>
    ///   Runs chat then emits answer tokens via <paramref name="AOnToken"/>
    ///   (word chunks). Unit path needs no network — inject a fake provider.
    /// </summary>
    function ChatStream(const AUserMessage: string;
      const AOnToken: TAITokenCallback): TAgentResult;
    function GetProvider: ILLMProvider;
    function GetConfig: TAgentConfig;
    property Provider: ILLMProvider read GetProvider;
    property Config: TAgentConfig read GetConfig;
  end;

  /// <summary>Default <see cref="IDextAIChat"/> backed by <see cref="TAgentRunner"/>.</summary>
  TDextAIChat = class(TInterfacedObject, IDextAIChat)
  private
    FProvider: ILLMProvider;
    FConfig: TAgentConfig;
  public
    constructor Create(const AProvider: ILLMProvider; const AConfig: TAgentConfig);
    function Chat(const AUserMessage: string): TAgentResult;
    function ChatStream(const AUserMessage: string;
      const AOnToken: TAITokenCallback): TAgentResult;
    function GetProvider: ILLMProvider;
    function GetConfig: TAgentConfig;
  end;

implementation

{ TDextAIChat }

constructor TDextAIChat.Create(const AProvider: ILLMProvider; const AConfig: TAgentConfig);
begin
  inherited Create;
  if AProvider = nil then
    raise EArgumentNilException.Create('AProvider');
  FProvider := AProvider;
  FConfig := AConfig;
end;

function TDextAIChat.Chat(const AUserMessage: string): TAgentResult;
var
  Runner: TAgentRunner;
begin
  Runner := TAgentRunner.Create(FProvider, FConfig);
  try
    Result := Runner.Run(AUserMessage);
  finally
    Runner.Free;
  end;
end;

function TDextAIChat.ChatStream(const AUserMessage: string;
  const AOnToken: TAITokenCallback): TAgentResult;
begin
  Result := Chat(AUserMessage);
  if Result.Success then
    TDextAIStream.EmitTokens(Result.FinalAnswer, AOnToken);
end;

function TDextAIChat.GetProvider: ILLMProvider;
begin
  Result := FProvider;
end;

function TDextAIChat.GetConfig: TAgentConfig;
begin
  Result := FConfig;
end;

end.
