{***************************************************************************}
{                                                                           }
{           Dext Framework - Test runner regressions                        }
{                                                                           }
{  Runs the runner against small fixtures and checks the outcome from the   }
{  outside: counts, success flag and exit code.                             }
{                                                                           }
{***************************************************************************}
program TestRunnerRegressions;

{$APPTYPE CONSOLE}

uses
  Dext.MM,
  Dext.Utils,
  System.SysUtils,
  System.IOUtils,
  System.TimeSpan,
  System.Diagnostics,
  System.Classes,
  System.SyncObjs,
  System.JSON,
  System.Rtti,
  Winapi.Windows,
  Dext.Testing,
  Dext.Mocks,
  Dext.Testing.Fluent,
  Dext.Testing.Integration,
  Dext.Testing.Report,
  Dext.Testing.Runner,
  Dext.Testing.StackTrace;

type
  [TestFixture('Liquidação')]
  [Category('unidade')]
  TLiquidacaoTests = class
  public
    [Test]
    procedure Liquidar_Fatura_Emitida;
    [Test]
    [Category('lenta')]
    procedure Liquidar_Lote;
  end;

type
  // [Fixture] with only Dext.Testing in the uses: the facade exports the alias
  [Fixture]
  [Category('alias-fixture')]
  TAliasFixtureTests = class
  public
    [Test]
    procedure Fixture_Alias_Is_Discovered;
  end;

procedure TAliasFixtureTests.Fixture_Alias_Is_Discovered;
begin
end;

function HasFixtureAttribute(AClass: TClass): Boolean;
var
  Ctx: TRttiContext;
  Attr: TCustomAttribute;
begin
  Result := False;
  for Attr in Ctx.GetType(AClass).GetAttributes do
    if Attr is TestFixtureAttribute then
      Exit(True);
end;

type
  [TestFixture('Tabela fiscal')]
  [Category('ciclo')]
  TTabelaFiscalTests = class
  private
    class var FTabela: string;
  public
    [BeforeAll]
    class procedure CarregaTabela;
    [AfterAll]
    class procedure LimpaTabela;
    [Test]
    procedure Tabela_Carregada_No_BeforeAll;
  end;

class procedure TTabelaFiscalTests.CarregaTabela;
begin
  FTabela := 'OK';
end;

class procedure TTabelaFiscalTests.LimpaTabela;
begin
  FTabela := '';
end;

procedure TTabelaFiscalTests.Tabela_Carregada_No_BeforeAll;
begin
  Should(FTabela).Be('OK');
end;

type
  [TestFixture('Timeout')]
  [Category('timeout')]
  TTimeoutTests = class
  private
    FRodando: Boolean;
    FContador: Int64;
  public
    [Test]
    [Timeout(200)]
    procedure Laco_Sem_Fim;
    [Test]
    [Timeout(200)]
    procedure Espera_No_Kernel;
    [Test]
    [Timeout(5000)]
    procedure Dentro_Do_Prazo;
  end;

  [TestFixture('Repeat')]
  [Category('repeat')]
  TRepeatTests = class
  private
    class var FExecucoes: Integer;
  public
    [Test]
    [&Repeat(3)]
    procedure Falha_Na_Segunda;
    [Test]
    [RepeatTest(2)]
    procedure Passa_Nas_Duas;
  end;

  [TestFixture('BeforeAll com falha')]
  [Category('beforeall-falha')]
  TBeforeAllFalhaTests = class
  public
    [BeforeAll]
    class procedure Prepara;
    [Test]
    procedure Nunca_Roda;
  end;

  [TestFixture('Gerados')]
  [Category('gerados')]
  TGeradosTests = class
  public
    class var Somas: string;
    class var Aleatorios: string;
    [Test]
    procedure Soma([Values(1, 2, 3)] A: Integer; [Range(10, 20, 10)] B: Integer);
    [Test]
    [Combinatorial]
    procedure Texto([Values('a', 'b')] S: string; [Values(True, False)] Flag: Boolean);
    [Test]
    procedure Aleatorio([Random(1, 100, 5)] N: Integer);
    [Test]
    procedure Moeda([Values(1, 2)] Valor: Currency);
    [Test]
    procedure Sem_Valores([Values(1, 2)] A: Integer; B: Integer);
  end;

  [TestFixture('Fontes de caso')]
  [Category('fontes')]
  TFontesDeCasoTests = class
  public
    class var Executados: string;
    class function FonteBoa: TArray<TArray<TValue>>;
    class function FonteTipoErrado: TArray<Integer>;
    class function FonteVazia: TArray<TArray<TValue>>;
    // [TestCase] without [Test] is a test, as in NUnit
    [TestCase(7)]
    procedure So_TestCase(N: Integer);
    [Test]
    [TestCaseSource('FonteBoa')]
    procedure Fonte_Boa(N: Integer);
    [Test]
    [TestCaseSource('FonteInexistente')]
    procedure Fonte_Inexistente(N: Integer);
    [Test]
    [TestCaseSource('FonteTipoErrado')]
    procedure Fonte_Tipo_Errado(N: Integer);
    [Test]
    [TestCaseSource('FonteVazia')]
    procedure Fonte_Vazia(N: Integer);
  end;

  [TestFixture('Construtor')]
  [Category('construtor')]
  TConstrutorTests = class
  private
    FPronto: Boolean;
  public
    constructor Create;
    [Test]
    procedure Construtor_Executou;
  end;

  [TestFixture('Construtor com falha')]
  [Category('construtor')]
  TConstrutorFalhaTests = class
  public
    constructor Create;
    [Test]
    procedure Nunca_Roda;
  end;

type
  TRegistro = class
  private
    class var FLock: TCriticalSection;
    class var FRelogio: TStopwatch;
    class var FLinhas: TStringList;
  public
    class procedure Reinicia;
    class procedure Anota(const Nome: string; Inicio, Fim: Int64);
    class function Linhas: TArray<string>;
    class destructor Destroy;
  end;

class destructor TRegistro.Destroy;
begin
  FLinhas.Free;
  FLock.Free;
end;

class procedure TRegistro.Reinicia;
begin
  if FLock = nil then
  begin
    FLock := TCriticalSection.Create;
    FLinhas := TStringList.Create;
  end;
  FLinhas.Clear;
  FRelogio := TStopwatch.StartNew;
end;

class procedure TRegistro.Anota(const Nome: string; Inicio, Fim: Int64);
begin
  FLock.Enter;
  try
    FLinhas.Add(Format('%s|%d|%d|%d', [Nome, TThread.CurrentThread.ThreadID, Inicio, Fim]));
  finally
    FLock.Leave;
  end;
end;

class function TRegistro.Linhas: TArray<string>;
begin
  FLock.Enter;
  try
    Result := FLinhas.ToStringArray;
  finally
    FLock.Leave;
  end;
end;

procedure Trabalha(const Nome: string; Ms: Integer);
var
  Inicio: Int64;
begin
  Inicio := TRegistro.FRelogio.ElapsedMilliseconds;
  Sleep(Ms);
  TRegistro.Anota(Nome, Inicio, TRegistro.FRelogio.ElapsedMilliseconds);
end;

type
  [TestFixture] [Category('paralelo')] [Parallelizable]
  TParaleloA = class
  public
    [Test] procedure Trabalha_A;
  end;

  [TestFixture] [Category('paralelo')] [Parallelizable]
  TParaleloB = class
  public
    [Test] procedure Trabalha_B;
  end;

  [TestFixture] [Category('paralelo')] [Parallelizable]
  TParaleloC = class
  public
    [Test] procedure Trabalha_C;
  end;

  [TestFixture] [Category('paralelo')] [Parallelizable]
  TParaleloD = class
  public
    [Test] procedure Sincroniza_Com_A_Thread_Principal;
  end;

  [TestFixture] [Category('paralelo')] [Parallelizable] [NonParallelizable]
  TSozinho = class
  public
    [Test] procedure Roda_Na_Thread_Principal;
  end;

  [TestFixture] [Category('grupo')] [Parallelizable('Banco')]
  TBancoUm = class
  public
    [Test] procedure Usa_O_Banco_Um;
  end;

  [TestFixture] [Category('grupo')] [Parallelizable('Banco')]
  TBancoDois = class
  public
    [Test] procedure Usa_O_Banco_Dois;
  end;

  [TestFixture] [Category('grupo')] [Parallelizable]
  TLivre = class
  public
    [Test] procedure Livre_Do_Grupo;
  end;

procedure TParaleloA.Trabalha_A; begin Trabalha('A', 400); end;
procedure TParaleloB.Trabalha_B; begin Trabalha('B', 400); end;
procedure TParaleloC.Trabalha_C; begin Trabalha('C', 400); end;

procedure TParaleloD.Sincroniza_Com_A_Thread_Principal;
var
  NaPrincipal: Boolean;
begin
  NaPrincipal := False;
  TThread.Synchronize(nil,
    procedure
    begin
      NaPrincipal := TThread.CurrentThread.ThreadID = MainThreadID;
    end);
  Trabalha('D', 400);
  Should(NaPrincipal).BeTrue;
end;

procedure TSozinho.Roda_Na_Thread_Principal;
begin
  Trabalha('S', 10);
  Should(TThread.CurrentThread.ThreadID = MainThreadID).BeTrue;
end;

procedure TBancoUm.Usa_O_Banco_Um; begin Trabalha('B1', 300); end;
procedure TBancoDois.Usa_O_Banco_Dois; begin Trabalha('B2', 300); end;
procedure TLivre.Livre_Do_Grupo; begin Trabalha('L', 300); end;

type
  TContador = class
  public
    Total: Integer;
    procedure Conta(const Info: TTestInfo);
  end;

procedure TContador.Conta(const Info: TTestInfo);
begin
  Inc(Total);
end;

type
  TColetorNomes = class
  public
    Nomes: string;
    Erros: string;
    procedure Coleta(const Info: TTestInfo);
  end;

procedure TColetorNomes.Coleta(const Info: TTestInfo);
begin
  Nomes := Nomes + Info.DisplayName + ';';
  if Info.Result <> trPassed then
    Erros := Erros + Info.DisplayName + ': ' + Info.ErrorMessage + ';';
end;

class function TFontesDeCasoTests.FonteBoa: TArray<TArray<TValue>>;
begin
  Result := [[TValue.From<Integer>(1)], [TValue.From<Integer>(2)], [TValue.From<Integer>(3)]];
end;

class function TFontesDeCasoTests.FonteTipoErrado: TArray<Integer>;
begin
  Result := [1, 2];
end;

class function TFontesDeCasoTests.FonteVazia: TArray<TArray<TValue>>;
begin
  Result := nil;
end;

procedure TFontesDeCasoTests.So_TestCase(N: Integer);
begin
  Executados := Executados + 'So_TestCase' + IntToStr(N) + ';';
end;

procedure TFontesDeCasoTests.Fonte_Boa(N: Integer);
begin
  Executados := Executados + 'Fonte_Boa' + IntToStr(N) + ';';
end;

procedure TFontesDeCasoTests.Fonte_Inexistente(N: Integer);
begin
end;

procedure TFontesDeCasoTests.Fonte_Tipo_Errado(N: Integer);
begin
end;

procedure TFontesDeCasoTests.Fonte_Vazia(N: Integer);
begin
end;

procedure TGeradosTests.Soma(A, B: Integer);
begin
  Somas := Somas + Format('%d+%d;', [A, B]);
end;

procedure TGeradosTests.Texto(S: string; Flag: Boolean);
begin
  Should(S <> '').BeTrue;
end;

procedure TGeradosTests.Aleatorio(N: Integer);
begin
  Aleatorios := Aleatorios + IntToStr(N) + ';';
  Should(N).BeInRange(1, 100);
end;

procedure TGeradosTests.Moeda(Valor: Currency);
begin
  Should((Valor = 1) or (Valor = 2)).BeTrue;
end;

procedure TGeradosTests.Sem_Valores(A, B: Integer);
begin
end;

constructor TConstrutorTests.Create;
begin
  inherited Create;
  FPronto := True;
end;

procedure TConstrutorTests.Construtor_Executou;
begin
  Should(FPronto).BeTrue;
end;

constructor TConstrutorFalhaTests.Create;
begin
  inherited Create;
  raise Exception.Create('configuracao ausente');
end;

procedure TConstrutorFalhaTests.Nunca_Roda;
begin
end;

type
  // A virtual getter without RTTI (protected): a class mock cannot intercept it
  TContadorSemRtti = class
  protected
    function GetTotal: Integer; virtual;
  public
    property Total: Integer read GetTotal;
  end;

  [TestFixture('Setup perdido')]
  [Category('setup-perdido')]
  TSetupPerdidoTests = class
  public
    [Test]
    procedure Setup_Perdido_Sem_Outro_Uso;
    [Test]
    procedure Setup_Perdido_E_Erro_Depois;
  end;

  TColetorFalhas = class
  public
    Mensagens: string;
    procedure Coleta(const Info: TTestInfo);
  end;

function TContadorSemRtti.GetTotal: Integer;
begin
  Result := 0;
end;

procedure TSetupPerdidoTests.Setup_Perdido_Sem_Outro_Uso;
var
  Contador: Mock<TContadorSemRtti>;
  Total: Integer;
begin
  Contador := Mock<TContadorSemRtti>.Create;
  Total := Contador.Setup.Returns(7).When.Total;
end;

procedure TSetupPerdidoTests.Setup_Perdido_E_Erro_Depois;
var
  Contador: Mock<TContadorSemRtti>;
  Total: Integer;
begin
  Contador := Mock<TContadorSemRtti>.Create;
  Total := Contador.Setup.Returns(7).When.Total;
  raise Exception.Create('erro longe da causa');
end;

procedure TColetorFalhas.Coleta(const Info: TTestInfo);
begin
  if Info.Result in [trFailed, trError] then
    Mensagens := Mensagens + Info.TestName + ': ' + Info.ErrorMessage + sLineBreak;
end;

type
  TColetorTimeout = class
  public
    Mensagens: string;
    procedure Coleta(const Info: TTestInfo);
  end;

type
  TColetorFixtures = class
  public
    Inicios: string;
    Fins: string;
    procedure Inicio(const FixtureName: string; TestCount: Integer);
    procedure Fim(const FixtureName: string);
  end;

procedure TColetorFixtures.Inicio(const FixtureName: string; TestCount: Integer);
begin
  Inicios := Inicios + FixtureName + ';';
end;

procedure TColetorFixtures.Fim(const FixtureName: string);
begin
  Fins := Fins + FixtureName + ';';
end;

procedure TColetorTimeout.Coleta(const Info: TTestInfo);
begin
  if Info.Result = trTimeout then
    Mensagens := Mensagens + Info.TestName + ': ' + Info.ErrorMessage + sLineBreak;
end;

procedure TTimeoutTests.Laco_Sem_Fim;
begin
  FRodando := True;
  while FRodando do
    Inc(FContador);
end;

procedure TTimeoutTests.Espera_No_Kernel;
begin
  Sleep(900);
end;

procedure TTimeoutTests.Dentro_Do_Prazo;
begin
  Should(2 + 2).Be(4);
end;

procedure TRepeatTests.Falha_Na_Segunda;
begin
  Inc(FExecucoes);
  Should(FExecucoes).NotBe(2);
end;

procedure TRepeatTests.Passa_Nas_Duas;
begin
  Should(1).Be(1);
end;

class procedure TBeforeAllFalhaTests.Prepara;
begin
  raise Exception.Create('banco indisponível');
end;

procedure TBeforeAllFalhaTests.Nunca_Roda;
begin
end;

procedure TLiquidacaoTests.Liquidar_Fatura_Emitida;
begin
  Should(1250).Be(1250);
end;

procedure TLiquidacaoTests.Liquidar_Lote;
begin
  Should(3).Be(3);
end;

var
  Failures: Integer = 0;

procedure Check(Condition: Boolean; const Name, Detail: string);
begin
  if Condition then
    WriteLn('PASS: ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('FAIL: ', Name, ' -> ', Detail);
  end;
end;

function MakeInfo(const TestName: string; Outcome: TTestResult; Seconds: Double;
  const Error: string = ''): TTestInfo;
begin
  Result.FixtureName := 'Liquidação';
  Result.UnitName := 'Testes.Liquidacao';
  Result.ClassName := 'TLiquidacaoTests';
  Result.TestName := TestName;
  Result.DisplayName := TestName;
  Result.Result := Outcome;
  Result.Duration := TTimeSpan.FromMilliseconds(Seconds * 1000);
  Result.ErrorMessage := Error;
end;

procedure CheckReports;
var
  Infos: TArray<TTestInfo>;
  Info: TTestInfo;
  Json: TJsonReporter;
  Trx: TTRXReporter;
  Sonar: TSonarQubeReporter;
  XUnit: TXUnitReporter;
  Text, Root: string;
  Saved: TFormatSettings;
begin
  Infos := [
    MakeInfo('Liquidar_Fatura_Emitida', trPassed, 1.5),
    MakeInfo('Liquidar_Fatura_Cancelada', trFailed, 0.25, 'Expected 0 but was 1250'),
    MakeInfo('Liquidar_Lote', trSkipped, 0)];

  Saved := FormatSettings;
  FormatSettings.DecimalSeparator := ',';
  FormatSettings.ThousandSeparator := '.';
  try
    Json := TJsonReporter.Create;
    try
      Json.BeginSuite('Liquidação');
      for Info in Infos do Json.AddTestCase(Info);
      Json.EndSuite;
      Text := Json.GenerateJson;
    finally
      Json.Free;
    end;
    Check(Text.Contains('"duration": 1.500') and not Text.Contains('1,500'),
      'JSON report uses "." as decimal separator under a pt-BR locale', Text);

    Trx := TTRXReporter.Create;
    try
      Trx.BeginRun('Dext Test Run');
      Trx.BeginSuite('Liquidação');
      for Info in Infos do Trx.AddTestCase(Info);
      Trx.EndSuite;
      Text := Trx.GenerateXml;
    finally
      Trx.Free;
    end;
    Check(Text.Contains('<TestRun ') and Text.Contains('<UnitTestResult ') and
      Text.Contains('outcome="Failed"') and Text.Contains('outcome="NotExecuted"') and
      Text.Contains('duration="00:00:01.5000000"') and
      Text.Contains('className="Testes.Liquidacao.TLiquidacaoTests"') and
      Text.Contains('<Message>Expected 0 but was 1250</Message>') and
      Text.Contains('total="3" executed="2" passed="1" failed="1"'),
      'TRX report is a real VS TestRun with results, definitions and counters', Text);

    XUnit := TXUnitReporter.Create;
    try
      XUnit.BeginSuite('Liquidação');
      for Info in Infos do XUnit.AddTestCase(Info);
      XUnit.EndSuite;
      Text := XUnit.GenerateXml;
    finally
      XUnit.Free;
    end;
    Check(Text.Contains('total="3" passed="1" failed="1" skipped="1"') and Text.Contains('result="Skip"'),
      'xUnit report does not count skipped tests as passed', Text);
  finally
    FormatSettings := Saved;
  end;

  Root := TPath.Combine(TPath.GetTempPath, 'dext-sonar-' + TPath.GetGUIDFileName);
  TDirectory.CreateDirectory(TPath.Combine(Root, 'Tests'));
  try
    TFile.WriteAllText(TPath.Combine(Root, 'Tests\Testes.Liquidacao.pas'), 'unit Testes.Liquidacao;');
    Sonar := TSonarQubeReporter.Create;
    try
      Sonar.SourceRoot := TPath.Combine(Root, 'Tests');
      Sonar.SetCurrentClassName('Liquidação');
      for Info in Infos do Sonar.AddTestCase(Info);
      Text := Sonar.GenerateXml;
    finally
      Sonar.Free;
    end;
    Check(Text.Contains('<file path="Testes.Liquidacao.pas">'),
      'SonarQube report points to the .pas file of the test unit', Text);
  finally
    TDirectory.Delete(Root, True);
  end;
end;

type
  TFaturaResumo = class
  private
    FStatus: string;
    FEmissao: TDateTime;
  published
    property Status: string read FStatus write FStatus;
    property Emissao: TDateTime read FEmissao write FEmissao;
  end;

procedure CheckFacadeAssertions;
var
  Fatura: TFaturaResumo;
  Message: string;
begin
  Fatura := TFaturaResumo.Create;
  try
    Fatura.Status := 'EMITIDA';
    Fatura.Emissao := Now;
    Message := '';
    try
      Should(TObject(Fatura)).HaveProperty('Status').WhichString.Be('EMITIDA');
      Should(Fatura.Emissao).BeToday;
      Should(Fatura.Emissao).BeSameDateAs(Date).BeAfter(Date - 1).BeGreaterThan(0);
      Should(1.5).Be(1.5);
      Should(Date - 1).BeLessThan(Date);
    except
      on E: Exception do
        Message := E.ClassName + ': ' + E.Message;
    end;
    Check(Message = '', 'HaveProperty and Should(TDateTime) work through the Dext.Testing facade', Message);

    Message := '';
    try
      Should(Fatura.Emissao).Be(EncodeDate(2000, 1, 1));
    except
      on E: Exception do
        Message := E.Message;
    end;
    Check(Message.Contains(DateTimeToStr(EncodeDate(2000, 1, 1))),
      'Should(TDateTime) failure message shows dates, not floating-point numbers', Message);
  finally
    Fatura.Free;
  end;
end;

procedure CheckWillRaiseWithoutClass;
var
  Message: string;
begin
  Message := '';
  try
    Assert.WillRaise(procedure begin end);
  except
    on E: Exception do
      Message := E.ClassName + ': ' + E.Message;
  end;
  Check(Message.StartsWith('EAssertionFailed') and Message.Contains('Expected an exception but none was thrown'),
    'Assert.WillRaise without a class reports a missing exception instead of an access violation', Message);
end;

procedure CheckGenerated;
var
  Ok: Boolean;
  Coletor: TColetorNomes;
  Primeira: string;
begin
  Coletor := TColetorNomes.Create;
  try
    TTestRunner.OnTestComplete := Coletor.Coleta;
    Ok := TTest.Configure
      .RegisterFixture(TGeradosTests)
      .FilterByCategory('gerados')
      .Run;
    TTestRunner.OnTestComplete := nil;

    Check(TGeradosTests.Somas = '1+10;1+20;2+10;2+20;3+10;3+20;',
      '[Values] and [Range] on parameters generate every combination, the last parameter varying fastest',
      TGeradosTests.Somas);
    Check(Coletor.Nomes.Contains('Soma(1, 10);') and Coletor.Nomes.Contains('Texto(b, False);'),
      'a generated case is named after its values', Coletor.Nomes);
    Check(Coletor.Erros.Contains('Sem_Valores: Parameter "B" of Sem_Valores has no [Values], [Range], [Random]'),
      'a parameter without values fails the test with a message that names it', Coletor.Erros);
    Check(not Ok and (TTestRunner.Summary.TotalTests = 6 + 4 + 5 + 2 + 1) and (TTestRunner.Summary.Failed = 1),
      '[Values] on a Currency parameter converts, and the generated cases are counted',
      Format('total=%d failed=%d errors=%s', [TTestRunner.Summary.TotalTests, TTestRunner.Summary.Failed, Coletor.Erros]));

    Primeira := TGeradosTests.Aleatorios;
    TGeradosTests.Aleatorios := '';
    TTest.Configure
      .RegisterFixture(TGeradosTests)
      .FilterByCategory('gerados')
      .Run;
    Check((Primeira <> '') and (Primeira = TGeradosTests.Aleatorios) and (Primeira.CountChar(';') = 5),
      '[Random] gives the same values in every run, so the test names stay stable',
      Primeira + ' / ' + TGeradosTests.Aleatorios);
  finally
    TTestRunner.OnTestComplete := nil;
    Coletor.Free;
  end;
end;

function Campo(const Linha: string; Indice: Integer): string;
begin
  Result := Linha.Split(['|'])[Indice];
end;

procedure CheckParallel;
var
  Ok: Boolean;
  Watch: TStopwatch;
  Linha, Threads, Arquivo, Json: string;
  Linhas: TArray<string>;
  Contador: TContador;
  B1, B2: TArray<string>;
begin
  TRegistro.Reinicia;
  Watch := TStopwatch.StartNew;
  Ok := TTest.Configure
    .RegisterFixtures([TParaleloA, TParaleloB, TParaleloC, TParaleloD, TSozinho])
    .FilterByCategory('paralelo')
    .Run;
  Watch.Stop;
  Check(Ok and (TTestRunner.Summary.TotalTests = 5) and (Watch.ElapsedMilliseconds >= 1600),
    'without MaxParallelism every fixture still runs one at a time',
    Format('ok=%s total=%d elapsed=%dms', [BoolToStr(Ok, True), TTestRunner.Summary.TotalTests, Watch.ElapsedMilliseconds]));

  TRegistro.Reinicia;
  Contador := TContador.Create;
  Arquivo := TPath.Combine(TPath.GetTempPath, 'dext-paralelo-' + TPath.GetGUIDFileName + '.json');
  try
    TTestRunner.OnTestComplete := Contador.Conta;
    Watch := TStopwatch.StartNew;
    Ok := TTest.Configure
      .FilterByCategory('paralelo')
      .MaxParallelism(4)
      .ExportToJson(Arquivo)
      .Run;
    Watch.Stop;
    TTestRunner.OnTestComplete := nil;
    Linhas := TRegistro.Linhas;
    Threads := '';
    for Linha in Linhas do
      if not Threads.Contains(Campo(Linha, 1) + ';') then
        Threads := Threads + Campo(Linha, 1) + ';';
    Check(Ok and (TTestRunner.Summary.TotalTests = 5) and (Watch.ElapsedMilliseconds < 1200) and
      (Threads.CountChar(';') >= 3),
      'MaxParallelism(4) runs [Parallelizable] fixtures at the same time on worker threads',
      Format('ok=%s total=%d elapsed=%dms threads=%s', [BoolToStr(Ok, True),
        TTestRunner.Summary.TotalTests, Watch.ElapsedMilliseconds, Threads]));
    Check(Ok, 'a test on a worker thread can TThread.Synchronize with the main thread, and [NonParallelizable] runs on the main thread',
      Format('passed=%d failed=%d', [TTestRunner.Summary.Passed, TTestRunner.Summary.Failed]));
    Check(Contador.Total = 5, 'OnTestComplete is raised once per test', IntToStr(Contador.Total));
    if TFile.Exists(Arquivo) then
      Json := TFile.ReadAllText(Arquivo)
    else
      Json := '';
    Check((Json.IndexOf('Trabalha_A') >= 0) and (Json.IndexOf('Trabalha_A') < Json.IndexOf('Trabalha_B')) and
      (Json.IndexOf('Trabalha_B') < Json.IndexOf('Trabalha_C')) and
      (Json.IndexOf('Trabalha_C') < Json.IndexOf('Sincroniza_Com_A_Thread_Principal')),
      'the report lists the tests in the order of a serial run', Json);
  finally
    TTestRunner.OnTestComplete := nil;
    Contador.Free;
    if TFile.Exists(Arquivo) then
      TFile.Delete(Arquivo);
  end;

  TRegistro.Reinicia;
  Ok := TTest.Configure
    .RegisterFixtures([TBancoUm, TBancoDois, TLivre])
    .FilterByCategory('grupo')
    .MaxParallelism(3)
    .Run;
  Linhas := TRegistro.Linhas;
  B1 := nil;
  B2 := nil;
  for Linha in Linhas do
    if Campo(Linha, 0) = 'B1' then
      B1 := Linha.Split(['|'])
    else if Campo(Linha, 0) = 'B2' then
      B2 := Linha.Split(['|']);
  Check(Ok and (Length(B1) = 4) and (Length(B2) = 4) and
    ((StrToInt64(B1[3]) <= StrToInt64(B2[2])) or (StrToInt64(B2[3]) <= StrToInt64(B1[2]))),
    'two fixtures of the same [Parallelizable] group never run at the same time',
    string.Join(' ', Linhas));
end;

procedure CheckConstructors;
var
  Ok: Boolean;
begin
  Ok := TTest.Configure
    .RegisterFixture(TConstrutorTests)
    .RegisterFixture(TConstrutorFalhaTests)
    .FilterByCategory('construtor')
    .Run;
  Check(not Ok and (TTestRunner.Summary.Passed = 1) and (TTestRunner.Summary.Failed = 1),
    'the fixture constructor runs, and one that raises fails only its own fixture',
    Format('passed=%d failed=%d', [TTestRunner.Summary.Passed, TTestRunner.Summary.Failed]));
end;

type
  // A cache filled on first use, with an object of its own inside
  TCacheDeTeste = class
  public
    Itens: TStringList;
    constructor Create;
    destructor Destroy; override;
  end;

var
  GCache: TCacheDeTeste;

constructor TCacheDeTeste.Create;
begin
  inherited Create;
  Itens := TStringList.Create;
  Itens.Add('primeiro uso');
end;

destructor TCacheDeTeste.Destroy;
begin
  Itens.Free;
  inherited;
end;

type
  [TestFixture('Vazamento')]
  [Category('vazamento')]
  TVazamentoTests = class
  private
    FLista: TStringList;
  public
    // A fixed array: growing a dynamic one would be a block of its own
    class var Vazados: array[0..15] of TObject;
    class var QtdVazados: Integer;
    class var Esperado: TObject;
    [Setup] procedure Prepara;
    [TearDown] procedure Limpa;
    [Test] procedure Vaza_Um_Objeto;
    [Test] procedure Libera_Tudo;
    [Test] [IgnoreMemoryLeaks] procedure Vaza_Mas_Ignora;
    [Test] procedure Excecao_Tratada;
    [Test] [Timeout(5000)] procedure Com_Timeout;
    [Test] [TestCase(1, 2)] procedure Com_Caso(A, B: Integer);
    [Test] [RepeatTest(2)] procedure Contexto_Silencioso(Context: ITestContext);
    [Test] [RepeatTest(2)] procedure Com_Contexto(Context: ITestContext);
    [Test] procedure Vazamento_Esperado;
    [Test] procedure Preenche_Um_Cache;
  end;

procedure TVazamentoTests.Preenche_Um_Cache;
begin
  if GCache = nil then
    GCache := TCacheDeTeste.Create;
end;

procedure TVazamentoTests.Prepara;
begin
  FLista := TStringList.Create;
  FLista.Add('preparado');
end;

procedure TVazamentoTests.Limpa;
begin
  FreeAndNil(FLista);
end;

procedure TVazamentoTests.Vaza_Um_Objeto;
begin
  // Kept in a class var only so the exe can free it after the check
  Vazados[QtdVazados] := TObject.Create;
  Inc(QtdVazados);
end;

procedure TVazamentoTests.Libera_Tudo;
var
  Lista: TStringList;
  Texto: string;
begin
  Lista := TStringList.Create;
  try
    Lista.Add('a');
    Texto := Lista.Text + IntToStr(Lista.Count);
    Should(Texto).NotBeEmpty;
  finally
    Lista.Free;
  end;
end;

procedure TVazamentoTests.Vaza_Mas_Ignora;
begin
  Vazados[QtdVazados] := TObject.Create;
  Inc(QtdVazados);
end;

procedure TVazamentoTests.Excecao_Tratada;
begin
  try
    raise EInvalidOpException.Create('tratada');
  except
    on E: EInvalidOpException do
      Should(E.Message).Be('tratada');
  end;
end;

procedure TVazamentoTests.Com_Timeout;
begin
  Should(FLista.Count).Be(1);
end;

procedure TVazamentoTests.Com_Caso(A, B: Integer);
begin
  Should(A + B).Be(3);
end;

procedure TVazamentoTests.Contexto_Silencioso(Context: ITestContext);
begin
  if Context = nil then
    raise Exception.Create('sem contexto');
end;

procedure TVazamentoTests.Com_Contexto(Context: ITestContext);
begin
  Context.WriteLine('com contexto');
end;

procedure TVazamentoTests.Vazamento_Esperado;
begin
  Esperado := TObject.Create;
  RegisterExpectedMemoryLeak(Esperado);
end;

procedure CheckLeaks;
var
  Ok: Boolean;
  Coletor: TColetorNomes;
  I: Integer;
begin
  Coletor := TColetorNomes.Create;
  try
    TTestRunner.OnTestComplete := Coletor.Coleta;
    Ok := TTest.Configure
      .RegisterFixture(TVazamentoTests)
      .FilterByCategory('vazamento')
      .DetectMemoryLeaks
      .IgnoreMemoryLeaksOf([TCacheDeTeste])
      .Run;
    TTestRunner.OnTestComplete := nil;
    Check(not Ok and (TTestRunner.Summary.TotalTests = 12) and (TTestRunner.Summary.Failed = 1) and
      Coletor.Erros.Contains('Vaza_Um_Objeto: Memory leak: 1 object(s) created by the test were not freed after [TearDown]: TObject x 1;'),
      'DetectMemoryLeaks fails only the test that leaves an object alive, and names its class; a cache from IgnoreMemoryLeaksOf and what it holds are not a leak',
      Format('total=%d failed=%d errors=%s', [TTestRunner.Summary.TotalTests,
        TTestRunner.Summary.Failed, Coletor.Erros]));

    Ok := TTest.Configure
      .FilterByCategory('vazamento')
      .Run;
    Check(Ok, 'without DetectMemoryLeaks the same tests pass', Format('failed=%d', [TTestRunner.Summary.Failed]));

    TRegistro.Reinicia;
    Ok := TTest.Configure
      .FilterByCategories(['vazamento', 'paralelo'])
      .DetectMemoryLeaks
      .MaxParallelism(4)
      .Run;
    Check(Ok, 'DetectMemoryLeaks is off in a parallel run', Format('failed=%d', [TTestRunner.Summary.Failed]));
  finally
    TTestRunner.OnTestComplete := nil;
    Coletor.Free;
    for I := 0 to TVazamentoTests.QtdVazados - 1 do
      TVazamentoTests.Vazados[I].Free;
    TVazamentoTests.QtdVazados := 0;
    FreeAndNil(GCache);
    if TVazamentoTests.Esperado <> nil then
    begin
      UnregisterExpectedMemoryLeak(TVazamentoTests.Esperado);
      TVazamentoTests.Esperado.Free;
    end;
  end;
end;

procedure CheckLinuxFrames;
const
  // A stack as Dext.Core.Debug writes it on Linux, with the symbolizer
  LINUX_STACK =
    '  [ 0] System.Sysutils.Exception.RaisingException' + sLineBreak +
    '  [ 1] System._InternalRaiseAtExcept' + sLineBreak +
    '  [ 2] System._RaiseExcept' + sLineBreak +
    '  [ 3] Linuxtests.TFatura.Liquidar (LinuxTests.dpr:28)' + sLineBreak +
    '  [ 4] Linuxtests.TFaturaTests.Liquidacao_Acima_Do_Saldo_Falha (LinuxTests.dpr:53)' + sLineBreak +
    '  [ 5] load_frame';
var
  Filtrada: string;
  Frames: TArray<TDextStackFrame>;
begin
  Filtrada := FilterStackTrace(LINUX_STACK);
  Check(not Filtrada.Contains('RaiseExcept') and not Filtrada.Contains('load_frame') and
    Filtrada.Contains('TFatura.Liquidar'),
    'FilterStackTrace drops the RTL raise routines and the RTTI invoke stub of a Linux stack', Filtrada);
  Frames := ParseStackFrames(Filtrada);
  Check((Length(Frames) = 2) and Frames[0].Resolved and (Frames[0].FileName = 'LinuxTests.dpr') and
    (Frames[0].Line = 28),
    'a Linux frame "Unit.Class.Method (File.pas:Line)" opens at its source line',
    Format('frames=%d', [Length(Frames)]));
end;

function LerLinhas(const Arquivo: string): TArray<string>;
var
  Linha: string;
begin
  Result := nil;
  if TFile.Exists(Arquivo) then
    for Linha in TFile.ReadAllLines(Arquivo, TEncoding.UTF8) do
      if Linha.Trim <> '' then
        Result := Result + [Linha];
end;

procedure CheckAgentOutput;
var
  Ok, Validas: Boolean;
  Filtro: TTestFilter;
  Lista: TArray<TTestListEntry>;
  Nomes, Arquivo, Eventos, Linha: string;
  Entrada: TTestListEntry;
  Valor: TJSONValue;
  Registro: TArray<string>;
begin
  // ListTests names every case and runs nothing
  TGeradosTests.Somas := '';
  Filtro := Default(TTestFilter);
  Filtro.Categories := ['gerados'];
  Lista := TTestRunner.ListTests(Filtro);
  Nomes := '';
  for Entrada in Lista do
    Nomes := Nomes + Entrada.FullName + ';';
  Check((Length(Lista) = 18) and Nomes.Contains('TestRunnerRegressions.TGeradosTests.Soma(1, 10);') and
    (TGeradosTests.Somas = ''),
    'ListTests names each case as Unit.Class.Test(args) without running it',
    Format('count=%d somas=%s %s', [Length(Lista), TGeradosTests.Somas, Nomes]));

  // -list:file writes a JSON array and the run counts as a success
  Arquivo := TPath.Combine(TPath.GetTempPath, 'dext-lista-' + TPath.GetGUIDFileName + '.json');
  try
    Ok := TTest.Configure
      .FilterByCategory('gerados')
      .ListOnly(Arquivo)
      .Run;
    Valor := nil;
    if TFile.Exists(Arquivo) then
      Valor := TJSONObject.ParseJSONValue(TFile.ReadAllText(Arquivo, TEncoding.UTF8));
    try
      Check(Ok and (Valor is TJSONArray) and (TJSONArray(Valor).Count = 18) and (TGeradosTests.Somas = ''),
        'ListOnly(file) writes the tests as a JSON array, runs none and succeeds',
        Format('ok=%s somas=%s', [BoolToStr(Ok, True), TGeradosTests.Somas]));
    finally
      Valor.Free;
    end;
  finally
    if TFile.Exists(Arquivo) then
      TFile.Delete(Arquivo);
  end;

  // -events:file streams NDJSON, including a fixture stage that failed
  Eventos := TPath.Combine(TPath.GetTempPath, 'dext-eventos-' + TPath.GetGUIDFileName + '.ndjson');
  try
    Ok := TTest.Configure
      .RegisterFixture(TConstrutorTests)
      .RegisterFixture(TConstrutorFalhaTests)
      .FilterByCategory('construtor')
      .ExportToEvents(Eventos)
      .Run;
    Registro := LerLinhas(Eventos);
    Validas := Length(Registro) > 0;
    for Linha in Registro do
    begin
      Valor := TJSONObject.ParseJSONValue(Linha);
      Validas := Validas and (Valor is TJSONObject);
      Valor.Free;
    end;
    Check(not Ok and Validas and (Length(Registro) >= 4) and
      Registro[0].Contains('"event":"run_start"') and
      Registro[High(Registro)].Contains('"event":"run_complete"') and
      Registro[High(Registro)].Contains('"failed":1') and
      string.Join(#10, Registro).Contains('"name":"Construtor_Executou","full_name":"TestRunnerRegressions.TConstrutorTests.Construtor_Executou","result":"passed"') and
      string.Join(#10, Registro).Contains('"stage":"Constructor"'),
      'ExportToEvents writes one JSON object per line, from run_start to run_complete, with the failed constructor',
      string.Join(sLineBreak, Registro));
  finally
    if TFile.Exists(Eventos) then
      TFile.Delete(Eventos);
  end;

  // The failures of the run are recorded, and RerunFailed runs only them
  Registro := LerLinhas(FailedTestsFileName);
  Check((Length(Registro) = 1) and (Registro[0] = 'TestRunnerRegressions.TConstrutorFalhaTests'),
    'a failed fixture stage is recorded as Unit.Class for -rerun-failed', string.Join(';', Registro));

  Ok := TTest.Configure
    .RerunFailed
    .Run;
  Check(not Ok and (TTestRunner.Summary.TotalTests = 1) and (TTestRunner.Summary.Failed = 1),
    'RerunFailed runs only what failed in the last run',
    Format('total=%d failed=%d', [TTestRunner.Summary.TotalTests, TTestRunner.Summary.Failed]));

  Ok := TTest.Configure
    .FilterByTest('TLiquidacaoTests.Liquidar_Lote')
    .Run;
  Check(Ok and (TTestRunner.Summary.TotalTests = 1) and not TFile.Exists(FailedTestsFileName),
    'FilterByTest runs one test by name, and a run without failures deletes the record',
    Format('ok=%s total=%d', [BoolToStr(Ok, True), TTestRunner.Summary.TotalTests]));

  Ok := TTest.Configure
    .FilterByCategory('unidade')
    .Run;
  Check(Ok and (TTestRunner.Summary.TotalTests = 2),
    'a selection by name does not stay for the next run',
    Format('ok=%s total=%d', [BoolToStr(Ok, True), TTestRunner.Summary.TotalTests]));

  Ok := TTest.Configure
    .RerunFailed
    .Run;
  Check(Ok, 'RerunFailed with nothing recorded runs nothing and succeeds', BoolToStr(Ok, True));
end;

procedure CheckCaseSources;
var
  Ok: Boolean;
  Coletor: TColetorNomes;
  Falhas: TArray<string>;
  Arquivo: string;
begin
  Coletor := TColetorNomes.Create;
  try
    TFontesDeCasoTests.Executados := '';
    TTestRunner.OnTestComplete := Coletor.Coleta;
    Ok := TTest.Configure
      .RegisterFixture(TFontesDeCasoTests)
      .FilterByCategory('fontes')
      .Run;
    TTestRunner.OnTestComplete := nil;
    Check(TFontesDeCasoTests.Executados.Contains('So_TestCase7;'),
      '[TestCase] without [Test] runs, as in NUnit', TFontesDeCasoTests.Executados);
    Check(Coletor.Erros.Contains('Fonte_Inexistente: [TestCaseSource(''FonteInexistente'')]') and
      Coletor.Erros.Contains('Check the name and the visibility'),
      'a [TestCaseSource] that names no class function fails the test with a message', Coletor.Erros);
    Check(Coletor.Erros.Contains('Fonte_Tipo_Errado: [TestCaseSource(''FonteTipoErrado'')]') and
      Coletor.Erros.Contains('must return TArray<TArray<TValue>>'),
      'a [TestCaseSource] with the wrong return type fails the test with a message', Coletor.Erros);
    Check(Coletor.Erros.Contains('Fonte_Vazia: [TestCaseSource(''FonteVazia'')]') and
      Coletor.Erros.Contains('returned no cases'),
      'a [TestCaseSource] that returns no cases fails the test', Coletor.Erros);
    Check(not Ok and (TTestRunner.Summary.TotalTests = 1 + 3 + 1 + 1 + 1) and (TTestRunner.Summary.Failed = 3),
      'the bad sources are counted as failures, and the good one still runs its cases',
      Format('total=%d failed=%d', [TTestRunner.Summary.TotalTests, TTestRunner.Summary.Failed]));

    // -test: with the arguments selects that case only
    TFontesDeCasoTests.Executados := '';
    Ok := TTest.Configure
      .FilterByTest('TFontesDeCasoTests.Fonte_Boa(2)')
      .Run;
    Check(Ok and (TTestRunner.Summary.TotalTests = 1) and (TFontesDeCasoTests.Executados = 'Fonte_Boa2;'),
      '-test: with the arguments runs that case alone',
      Format('total=%d executados=%s', [TTestRunner.Summary.TotalTests, TFontesDeCasoTests.Executados]));

    TFontesDeCasoTests.Executados := '';
    Ok := TTest.Configure
      .FilterByTest('TestRunnerRegressions.TFontesDeCasoTests.Fonte_Boa(1)')
      .FilterByTest('TFontesDeCasoTests.Fonte_Boa(3)')
      .Run;
    Check(Ok and (TTestRunner.Summary.TotalTests = 2) and (TFontesDeCasoTests.Executados = 'Fonte_Boa1;Fonte_Boa3;'),
      'two cases of the same method, one with the unit name, run those two',
      Format('total=%d executados=%s', [TTestRunner.Summary.TotalTests, TFontesDeCasoTests.Executados]));

    TFontesDeCasoTests.Executados := '';
    Ok := TTest.Configure
      .FilterByTest('TFontesDeCasoTests.Fonte_Boa')
      .Run;
    Check(Ok and (TTestRunner.Summary.TotalTests = 3),
      '-test: without arguments still runs every case of the method',
      Format('total=%d', [TTestRunner.Summary.TotalTests]));

    // A failed case is recorded with its arguments, and reruns alone
    Arquivo := FailedTestsFileName;
    TTest.Configure
      .RegisterFixture(TFontesDeCasoTests)
      .FilterByCategory('fontes')
      .Run;
    Falhas := LerLinhas(Arquivo);
    Check(string.Join(';', Falhas).Contains('TestRunnerRegressions.TFontesDeCasoTests.Fonte_Inexistente'),
      'the failures are recorded for -rerun-failed', string.Join(';', Falhas));
  finally
    TTestRunner.OnTestComplete := nil;
    Coletor.Free;
    if TFile.Exists(FailedTestsFileName) then
      TFile.Delete(FailedTestsFileName);
  end;
end;

var
  Ok: Boolean;
  Watch: TStopwatch;
  Coletor: TColetorTimeout;
  Falhas: TColetorFalhas;
  Fixtures: TColetorFixtures;
type
  [TestFixture('Instavel')]
  [Category('instavel')]
  TInstavelTests = class
  public
    class var Execucoes: Integer;
    [Test]
    procedure Alterna;
  end;

  [TestFixture('Valores')]
  [Category('valores')]
  TValoresTests = class
  public
    [Test]
    procedure Compara;
    [Test]
    procedure Sem_Valores;
  end;

  [TestFixture('Encolhe')]
  [Category('encolhe')]
  TEncolheTests = class
  public
    [Test]
    procedure Numero([Random(1, 1000, 5)] N: Integer);
    [Test]
    procedure Texto([RandomText(0, 40, 4)] S: string);
    [Test]
    procedure Data([RandomDate('2026-01-01', '2026-12-31', 4)] D: TDateTime);
  end;

  TColetorInfos = class
  public
    Infos: TArray<TTestInfo>;
    procedure Coleta(const Info: TTestInfo);
  end;

procedure TInstavelTests.Alterna;
begin
  Inc(Execucoes);
  if Odd(Execucoes) then
    raise Exception.Create('falha nas execuções ímpares');
end;

procedure TValoresTests.Compara;
begin
  Should(41).Be(42);
end;

procedure TValoresTests.Sem_Valores;
begin
  raise Exception.Create('sem comparação');
end;

procedure TEncolheTests.Numero(N: Integer);
begin
  Should(N).BeLessThan(100);
end;

procedure TEncolheTests.Texto(S: string);
begin
  Should(Length(S)).BeLessThan(10);
end;

procedure TEncolheTests.Data(D: TDateTime);
begin
  Should(Trunc(D)).BeLessThan(Trunc(EncodeDate(2026, 6, 1)));
end;

procedure TColetorInfos.Coleta(const Info: TTestInfo);
begin
  Infos := Infos + [Info];
end;

procedure CheckRepeatValuesShrink;
var
  Ok: Boolean;
  Coletor: TColetorInfos;
  Info: TTestInfo;
  Instaveis: TArray<string>;
  Arquivo, Eventos, Linha, Detalhe: string;
  ComValores, SemValores, Encolhidos, Falhas: Integer;
begin
  // -repeat:N: every test N times, and the summary names the unstable ones
  TInstavelTests.Execucoes := 0;
  Ok := TTest.Configure
    .RegisterFixture(TInstavelTests)
    .FilterByCategory('instavel')
    .RepeatEachTest(4)
    .Run;
  Instaveis := TTestRunner.UnstableTests;
  Check(not Ok and (TTestRunner.Summary.TotalTests = 4) and (TTestRunner.Summary.Passed = 2) and
    (TTestRunner.Summary.Failed = 2) and (Length(Instaveis) = 1) and
    Instaveis[0].EndsWith('TInstavelTests.Alterna'),
    'RepeatEachTest runs every test N times and names the unstable ones',
    Format('total=%d passed=%d failed=%d unstable=%s', [TTestRunner.Summary.TotalTests,
      TTestRunner.Summary.Passed, TTestRunner.Summary.Failed, string.Join(',', Instaveis)]));

  // expected and actual of a failed comparison, in TTestInfo and in the events
  Arquivo := TPath.Combine(TPath.GetTempPath, 'dext-valores.ndjson');
  Coletor := TColetorInfos.Create;
  try
    TTestRunner.OnTestComplete := Coletor.Coleta;
    TTest.Configure
      .RegisterFixture(TValoresTests)
      .FilterByCategory('valores')
      .ExportToEvents(Arquivo)
      .Run;
    TTestRunner.OnTestComplete := nil;
    ComValores := 0;
    SemValores := 0;
    for Info in Coletor.Infos do
      if Info.TestName = 'Compara' then
      begin
        if Info.HasValues and (Info.Expected = '42') and (Info.Actual = '41') then
          Inc(ComValores);
      end
      else if not Info.HasValues then
        Inc(SemValores);
  finally
    Coletor.Free;
  end;
  Eventos := '';
  for Linha in LerLinhas(Arquivo) do
    if Linha.Contains('"Compara"') then
      Eventos := Linha;
  Check((ComValores = 1) and (SemValores = 1) and Eventos.Contains('"expected":"42"') and
    Eventos.Contains('"actual":"41"'),
    'a failed Be reports expected and actual, in TTestInfo and in -events',
    Format('com=%d sem=%d evento=%s', [ComValores, SemValores, Eventos]));

  // A generated case that fails is shrunk to the smallest case that still fails
  Coletor := TColetorInfos.Create;
  try
    TTestRunner.OnTestComplete := Coletor.Coleta;
    TTest.Configure
      .RegisterFixture(TEncolheTests)
      .FilterByCategory('encolhe')
      .Run;
    TTestRunner.OnTestComplete := nil;
    Falhas := 0;
    Encolhidos := 0;
    Detalhe := '';
    for Info in Coletor.Infos do
      if Info.Result = trFailed then
      begin
        Inc(Falhas);
        Detalhe := Detalhe + Info.DisplayName + ' -> ' + Info.SmallestCase + '; ';
        if (Info.TestName = 'Numero') and
           ((Info.SmallestCase = '(100)') or (Info.DisplayName = 'Numero(100)')) then
          Inc(Encolhidos)
        else if (Info.TestName = 'Texto') and (Length(Info.SmallestCase) = 12) then
          Inc(Encolhidos)
        else if (Info.TestName = 'Data') and
           ((Info.SmallestCase = '(2026-06-01)') or (Info.DisplayName = 'Data(2026-06-01)')) then
          Inc(Encolhidos);
      end;
  finally
    Coletor.Free;
  end;
  Check((Falhas > 2) and (Encolhidos = Falhas),
    'a failing [Random], [RandomText] or [RandomDate] case is shrunk to the smallest failing one',
    Detalhe);
end;

begin
  SetConsoleCharSet;

  CheckReports;
  CheckWillRaiseWithoutClass;
  CheckFacadeAssertions;

  Ok := TTest.Configure
    .RegisterFixture(TTabelaFiscalTests)
    .RegisterFixture(TBeforeAllFalhaTests)
    .FilterByCategory('ciclo')
    .Run;
  Check(Ok and (TTestRunner.Summary.TotalTests = 1) and (TTestRunner.Summary.Passed = 1),
    '[BeforeAll] and [AfterAll] declared as class procedure run',
    Format('ok=%s total=%d passed=%d', [BoolToStr(Ok, True), TTestRunner.Summary.TotalTests, TTestRunner.Summary.Passed]));

  Ok := TTest.Configure
    .RegisterFixture(TLiquidacaoTests)
    .FilterByCategory('unidade')
    .Run;
  Check(Ok and (TTestRunner.Summary.TotalTests = 2),
    '[Category] on the fixture class applies to its tests',
    Format('ok=%s total=%d', [BoolToStr(Ok, True), TTestRunner.Summary.TotalTests]));

  Ok := TTest.Configure
    .FilterByCategory('lenta')
    .Run;
  Check(Ok and (TTestRunner.Summary.TotalTests = 1),
    '[Category] on the method still filters',
    Format('ok=%s total=%d', [BoolToStr(Ok, True), TTestRunner.Summary.TotalTests]));

  Fixtures := TColetorFixtures.Create;
  try
    TTestRunner.OnFixtureStart := Fixtures.Inicio;
    TTestRunner.OnFixtureComplete := Fixtures.Fim;
    Ok := TTest.Configure
      .FilterByCategory('ciclo')
      .Run;
    TTestRunner.OnFixtureStart := nil;
    TTestRunner.OnFixtureComplete := nil;
    Check(Ok and (Fixtures.Inicios = 'TTabelaFiscalTests;') and (Fixtures.Fins = Fixtures.Inicios),
      'a fixture the filter leaves empty is neither printed nor announced to listeners',
      'starts=' + Fixtures.Inicios + ' completes=' + Fixtures.Fins);
  finally
    Fixtures.Free;
  end;

  Ok := TTest.Configure
    .FilterByCategory('inexistente')
    .Run;
  Check(not Ok and (TTestRunner.Summary.TotalTests = 0),
    'a run that executes zero tests fails',
    Format('ok=%s total=%d', [BoolToStr(Ok, True), TTestRunner.Summary.TotalTests]));

  Ok := TTest.Configure
    .FilterByCategory('inexistente')
    .AllowEmptyRun
    .Run;
  Check(Ok, 'AllowEmptyRun accepts an empty run', Format('ok=%s', [BoolToStr(Ok, True)]));

  Ok := TTest.Configure
    .FilterByCategory('beforeall-falha')
    .Run;
  Check(not Ok and (TTestRunner.Summary.Failed = 1),
    'a failing [BeforeAll] fails the run',
    Format('ok=%s failed=%d', [BoolToStr(Ok, True), TTestRunner.Summary.Failed]));

  Ok := TTest.Configure
    .RegisterFixture(TRepeatTests)
    .FilterByCategory('repeat')
    .Run;
  Check(not Ok and (TTestRunner.Summary.TotalTests = 5) and (TTestRunner.Summary.Passed = 4) and
    (TTestRunner.Summary.Failed = 1),
    '[RepeatTest] and [&Repeat] count every repetition in the total',
    Format('total=%d passed=%d failed=%d', [TTestRunner.Summary.TotalTests,
      TTestRunner.Summary.Passed, TTestRunner.Summary.Failed]));

  Coletor := TColetorTimeout.Create;
  try
    TTestRunner.OnTestComplete := Coletor.Coleta;
    Watch := TStopwatch.StartNew;
    Ok := TTest.Configure
      .RegisterFixture(TTimeoutTests)
      .FilterByCategory('timeout')
      .Run;
    Watch.Stop;
    TTestRunner.OnTestComplete := nil;
    Check(Coletor.Mensagens.Contains('Laco_Sem_Fim') and Coletor.Mensagens.Contains('Espera_No_Kernel') and
      not Coletor.Mensagens.Contains('keeps running'),
      '[Timeout] interrupts the test thread instead of abandoning it', Coletor.Mensagens);
  finally
    Coletor.Free;
  end;
  Check(not Ok and (TTestRunner.Summary.TotalTests = 3) and (TTestRunner.Summary.Passed = 1) and
    (TTestRunner.Summary.Failed = 2) and (Watch.ElapsedMilliseconds < 4000),
    '[Timeout] stops a test that runs too long and fails it',
    Format('total=%d passed=%d failed=%d elapsed=%dms', [TTestRunner.Summary.TotalTests,
      TTestRunner.Summary.Passed, TTestRunner.Summary.Failed, Watch.ElapsedMilliseconds]));

  Falhas := TColetorFalhas.Create;
  try
    TTestRunner.OnTestComplete := Falhas.Coleta;
    Ok := TTest.Configure
      .RegisterFixture(TSetupPerdidoTests)
      .FilterByCategory('setup-perdido')
      .Run;
    TTestRunner.OnTestComplete := nil;
    Check(not Ok and (TTestRunner.Summary.Failed = 2) and
      Falhas.Mensagens.Contains('Setup_Perdido_Sem_Outro_Uso: The call after Setup...When was not intercepted') and
      Falhas.Mensagens.Contains('RTTI EXPLICIT METHODS') and
      Falhas.Mensagens.Contains('The test then raised Exception: erro longe da causa'),
      'a mock setup that was never intercepted fails the test and comes before the later error',
      Falhas.Mensagens);
  finally
    Falhas.Free;
  end;

  // [Fixture] with only Dext.Testing in the uses resolves to TestFixtureAttribute
  // (before the facade exported it, the compiler dropped it with W1074)
  Check(HasFixtureAttribute(TAliasFixtureTests),
    '[Fixture] from the Dext.Testing facade marks the class as a fixture', 'attribute missing');

  CheckGenerated;
  CheckCaseSources;
  CheckConstructors;
  CheckParallel;
  CheckAgentOutput;
  CheckLeaks;
  CheckLinuxFrames;
  CheckRepeatValuesShrink;

  WriteLn;
  WriteLn(Format('%d failures', [Failures]));
  if Failures > 0 then
    ExitCode := 1
  else
    ExitCode := 0;
end.
