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
  System.Classes,
  System.IOUtils,
  Dext.Assertions,
  Dext.Testing,
  Dext.Testing.Attributes,
  Dext.AI.Agent.Contracts,
  Dext.AI.Extensions,
  Dext.AI.Chat,
  Dext.AI.Streaming;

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
    [Test]
    procedure ChatStream_EmitsWordTokens;
    [Test]
    procedure Stream_FormatSseEvents;
    [Test]
    procedure AiAgentTemplate_OnDiskHasAddDextAIAndStream;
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
  Result.Content := 'echo: ' + LastUser;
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
  Dext.Assertions.Should(Result.FinalAnswer.Contains('echo: hello dext')).BeTrue;
end;

procedure TDextAITests.ChatStream_EmitsWordTokens;
var
  Chat: IDextAIChat;
  Result: TAgentResult;
  Tokens: TStringList;
  Joined: string;
begin
  Tokens := TStringList.Create;
  try
    Chat := TDextAIChat.Create(TEchoLLMProvider.Create, TAgentConfig.Ollama('llama3.2'));
    Result := Chat.ChatStream('one two',
      procedure(const AToken: string)
      begin
        Tokens.Add(AToken);
      end);
    Dext.Assertions.Should(Result.Success).BeTrue;
    Dext.Assertions.Should(Tokens.Count > 1).BeTrue;
    Joined := Tokens.Text.Replace(#13#10, '').Replace(#10, '');
    Dext.Assertions.Should(Joined.Contains('echo:')).BeTrue;
    Dext.Assertions.Should(Joined.Contains('one')).BeTrue;
    Dext.Assertions.Should(Joined.Contains('two')).BeTrue;
  finally
    Tokens.Free;
  end;
end;

procedure TDextAITests.Stream_FormatSseEvents;
var
  TokenEvt, DoneEvt, ErrEvt: string;
begin
  TokenEvt := TDextAIStream.FormatTokenEvent('Hi');
  Dext.Assertions.Should(TokenEvt.Contains('event: token')).BeTrue;
  Dext.Assertions.Should(TokenEvt.Contains('"token":"Hi"')).BeTrue;

  DoneEvt := TDextAIStream.FormatDoneEvent('Hi there', True, 1);
  Dext.Assertions.Should(DoneEvt.Contains('event: done')).BeTrue;
  Dext.Assertions.Should(DoneEvt.Contains('"success":true')).BeTrue;

  ErrEvt := TDextAIStream.FormatErrorEvent('boom');
  Dext.Assertions.Should(ErrEvt.Contains('event: error')).BeTrue;
  Dext.Assertions.Should(ErrEvt.Contains('boom')).BeTrue;
end;

procedure TDextAITests.AiAgentTemplate_OnDiskHasAddDextAIAndStream;
var
  RepoRoot, StartupPath, Startup: string;
  Dir: string;
begin
  // Resolve repo root from cwd or test exe (Tests\Output\…).
  Dir := GetCurrentDir;
  RepoRoot := '';
  while (Dir <> '') and DirectoryExists(Dir) do
  begin
    if TFile.Exists(TPath.Combine(Dir, 'Templates\Projects\ai-agent\Startup.pas.template')) then
    begin
      RepoRoot := Dir;
      Break;
    end;
    if SameText(TPath.GetPathRoot(Dir), Dir) then
      Break;
    Dir := TPath.GetDirectoryName(ExcludeTrailingPathDelimiter(Dir));
  end;
  if RepoRoot = '' then
  begin
    Dir := ExpandFileName(TPath.Combine(ExtractFilePath(ParamStr(0)), '..\..'));
    if TFile.Exists(TPath.Combine(Dir, 'Templates\Projects\ai-agent\Startup.pas.template')) then
      RepoRoot := Dir;
  end;
  Dext.Assertions.Should(RepoRoot <> '').BeTrue;
  StartupPath := TPath.Combine(RepoRoot, 'Templates\Projects\ai-agent\Startup.pas.template');
  Startup := TFile.ReadAllText(StartupPath, TEncoding.UTF8);
  Dext.Assertions.Should(Startup.Contains('AddDextAI')).BeTrue;
  Dext.Assertions.Should(Startup.Contains('@ProviderString')).BeTrue;
  Dext.Assertions.Should(Startup.Contains('MapAIChat')).BeTrue;
  Dext.Assertions.Should(Startup.Contains('MapAIChatStream')).BeTrue;
end;

end.
