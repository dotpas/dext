{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
unit DextAITests;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  Dext.Assertions,
  Dext.Testing,
  Dext.Testing.Attributes,
  Dext.AI.Agent.Contracts,
  Dext.AI.Extensions,
  Dext.AI.Chat;

type
  /// <summary>Deterministic provider for unit tests (no network).</summary>
  TEchoLLMProvider = class(TInterfacedObject, ILLMProvider)
  public
    function Complete(const AMessages: TArray<TLLMMessage>;
      const ATools: TArray<TToolSchema>): TLLMResponse;
    function ProviderName: string;
    function ModelName: string;
  end;

  [TestFixture('Dext AI AddDextAI')]
  TDextAITests = class
  public
    [Test]
    procedure Config_FromProviderString_ParsesOpenAIAndOllama;
    [Test]
    procedure Config_UnknownProvider_Raises;
    [Test]
    procedure Chat_WithEchoProvider_ReturnsAnswer;
  end;

implementation

{ TEchoLLMProvider }

function TEchoLLMProvider.Complete(const AMessages: TArray<TLLMMessage>;
  const ATools: TArray<TToolSchema>): TLLMResponse;
var
  Index: Integer;
  LastUser: string;
begin
  Result := Default(TLLMResponse);
  Result.StopReason := srEndTurn;
  LastUser := '';
  for Index := High(AMessages) downto Low(AMessages) do
    if AMessages[Index].Role = lrUser then
    begin
      LastUser := AMessages[Index].Content;
      Break;
    end;
  Result.Content := 'echo:' + LastUser;
end;

function TEchoLLMProvider.ProviderName: string;
begin
  Result := 'echo';
end;

function TEchoLLMProvider.ModelName: string;
begin
  Result := 'echo-1';
end;

{ TDextAITests }

procedure TDextAITests.Config_FromProviderString_ParsesOpenAIAndOllama;
var
  Config: TAgentConfig;
begin
  Config := TDextAIConfig.FromProviderString('openai:gpt-4o', 'sk-test');
  Dext.Assertions.Should(Config.ProviderString).Be('openai:gpt-4o');
  Dext.Assertions.Should(Config.ApiKey).Be('sk-test');

  Config := TDextAIConfig.FromProviderString('ollama:llama3.2');
  Dext.Assertions.Should(Config.BaseUrl.Contains('11434')).BeTrue;
end;

procedure TDextAITests.Config_UnknownProvider_Raises;
var
  Raised: Boolean;
begin
  Raised := False;
  try
    TDextAIConfig.FromProviderString('acme:widget');
  except
    on E: ELLMProviderError do
      Raised := True;
  end;
  Dext.Assertions.Should(Raised).BeTrue;
end;

procedure TDextAITests.Chat_WithEchoProvider_ReturnsAnswer;
var
  Chat: IDextAIChat;
  Result: TAgentResult;
begin
  Chat := TDextAIChat.Create(TEchoLLMProvider.Create, TAgentConfig.Ollama('llama3.2'));
  Result := Chat.Chat('hello dext');
  Dext.Assertions.Should(Result.Success).BeTrue;
  Dext.Assertions.Should(Result.FinalAnswer.Contains('echo:hello dext')).BeTrue;
end;

end.
