{***************************************************************************}
{                                                                           }
{           Dext Framework - Mocks, AutoMocker and Test DI regressions      }
{                                                                           }
{  Every check here sets a non-zero exit code when it fails, so the suite   }
{  breaks the build instead of printing FAIL and exiting green.             }
{                                                                           }
{***************************************************************************}
program TestMockRegressions;

{$APPTYPE CONSOLE}

uses
  Dext.MM,
  Dext.Utils,
  System.Classes,
  System.Rtti,
  System.SysUtils,
  System.SyncObjs,
  System.TypInfo,
  Dext.Events.Interfaces,
  Dext.Interception,
  Dext.Mocks,
  Dext.Mocks.Matching,
  Dext.Mocks.Auto,
  Dext.Testing.DI,
  Dext.DI.Interfaces,
  Dext.DI.Extensions;

type
  {$M+}
  IGatewayCobranca = interface
    ['{5B0C2E71-3A4D-4F7B-9C1E-8A2D6F4B1C30}']
    function Autorizar(const Documento: string; Valor: Integer): string;
    procedure Estornar(const Documento: string);
  end;

  ICalculo = interface
    ['{7D1E4A92-6B5C-4E8F-A2D3-1C9B8E7F6A41}']
    function Somar(A, B: Integer): Integer;
  end;

  ISaldo = interface
    ['{2F8A6C13-9D4E-4B7A-8E5F-3C1D2B4A6E52}']
    function Saldo: Currency;
    function Total: Int64;
  end;

  IServicoCobranca = interface
    ['{9E3B7D24-1F6A-4C8B-B4E7-5D2A3C1F8B63}']
    function Cobrar(const Documento: string; Valor: Integer): string;
  end;

  // Same name, same arity, different parameter types.
  IBusca = interface
    ['{6A2C9E41-3B7D-4F15-8C2A-9D4E1F7B3A86}']
    function Buscar(const Documento: string): Integer; overload;
    function Buscar(Numero: Integer): Integer; overload;
  end;
  {$M-}

  ISemRtti = interface
    ['{4C6D8E35-2A7B-4D9C-A5F8-6E3B4D2C9A74}']
    procedure Fazer;
  end;

  TServicoCobranca = class(TInterfacedObject, IServicoCobranca)
  private
    FGateway: IGatewayCobranca;
  public
    constructor Create(const Gateway: IGatewayCobranca);
    function Cobrar(const Documento: string; Valor: Integer): string;
  end;

  TCalculadoraTaxa = class
  public
    function Taxa: Currency; virtual;
    function Dobro(X: Integer): Integer; virtual;
  end;

  // The protected getter is virtual but has no RTTI (the default RTTI covers
  // only public and published methods), so a class mock cannot intercept it.
  TContadorSemRtti = class
  protected
    function GetTotal: Integer; virtual;
  public
    function Contar: Integer; virtual;
    property Total: Integer read GetTotal;
  end;

  TDependeSemRtti = class
  public
    constructor Create(const Dep: ISemRtti);
  end;

  TComNome = class
  private
    FGateway: IGatewayCobranca;
    FNome: string;
  public
    constructor Create(const Gateway: IGatewayCobranca; const Nome: string);
    property Gateway: IGatewayCobranca read FGateway;
    property Nome: string read FNome;
  end;

constructor TServicoCobranca.Create(const Gateway: IGatewayCobranca);
begin
  inherited Create;
  FGateway := Gateway;
end;

function TServicoCobranca.Cobrar(const Documento: string; Valor: Integer): string;
begin
  if FGateway = nil then
    raise Exception.Create('gateway ausente');
  Result := FGateway.Autorizar(Documento, Valor);
end;

function TCalculadoraTaxa.Taxa: Currency;
begin
  Result := 15;
end;

function TCalculadoraTaxa.Dobro(X: Integer): Integer;
begin
  Result := X * 2;
end;

function TContadorSemRtti.GetTotal: Integer;
begin
  Result := 0;
end;

function TContadorSemRtti.Contar: Integer;
begin
  Result := 0;
end;

constructor TDependeSemRtti.Create(const Dep: ISemRtti);
begin
  inherited Create;
end;

constructor TComNome.Create(const Gateway: IGatewayCobranca; const Nome: string);
begin
  inherited Create;
  FGateway := Gateway;
  FNome := Nome;
end;

var
  Failures: Integer = 0;
  Checks: Integer = 0;

procedure Check(Condition: Boolean; const Name: string; const Detail: string = '');
begin
  Inc(Checks);
  if Condition then
    WriteLn('  PASS: ', Name)
  else
  begin
    Inc(Failures);
    if Detail <> '' then
      WriteLn('  FAIL: ', Name, ' -> ', Detail)
    else
      WriteLn('  FAIL: ', Name);
  end;
end;

procedure CheckRaises(const Action: TProc; ExpectedClass: ExceptClass; const Name: string);
begin
  try
    Action();
    Check(False, Name, 'no exception was raised');
  except
    on E: Exception do
      Check(E.InheritsFrom(ExpectedClass), Name, E.ClassName + ': ' + E.Message);
  end;
end;

procedure CheckNoRaise(const Action: TProc; const Name: string);
begin
  try
    Action();
    Check(True, Name);
  except
    on E: Exception do
      Check(False, Name, E.ClassName + ': ' + E.Message);
  end;
end;

procedure TestSetupMixingLiteralAndMatcher;
var
  Gateway: Mock<IGatewayCobranca>;
begin
  WriteLn('Setup mixing a literal and an Arg matcher');
  Gateway := Mock<IGatewayCobranca>.Create;
  Gateway.Setup.Returns('AUT-1').When.Autorizar('12345678000199', Arg.Any<Integer>);
  Gateway.Setup.Returns('AUT-2').When.Autorizar(Arg.StartsWith('99'), 950);

  Check(Gateway.Instance.Autorizar('12345678000199', 950) = 'AUT-1', 'literal first, matcher second matches');
  Check(Gateway.Instance.Autorizar('00000000000100', 950) = '', 'literal first does not match another document');
  Check(Gateway.Instance.Autorizar('99000000000100', 950) = 'AUT-2', 'matcher first, literal second matches');
  Check(Gateway.Instance.Autorizar('99000000000100', 951) = '', 'matcher first does not match another value');
end;

procedure TestAmbiguousMatcherIsReported;
var
  Calculo: Mock<ICalculo>;
begin
  WriteLn('Ambiguous matcher position is reported');
  Calculo := Mock<ICalculo>.Create;
  CheckRaises(
    procedure
    begin
      Calculo.Setup.Returns(1).When.Somar(0, Arg.Any<Integer>);
    end, EMockException, 'literal default value next to a matcher of the same type raises');
  CheckNoRaise(
    procedure
    begin
      Calculo.Setup.Returns(7).When.Somar(Arg.IsEqual<Integer>(0), Arg.Any<Integer>);
    end, 'Arg.IsEqual(0) resolves the ambiguity');
  Check(Calculo.Instance.Somar(0, 5) = 7, 'disambiguated setup matches');
end;

procedure TestReceivedComparesLiteralArguments;
var
  Gateway: Mock<IGatewayCobranca>;
begin
  WriteLn('Received compares literal arguments');
  Gateway := Mock<IGatewayCobranca>.Create;
  Gateway.Instance.Autorizar('12345678000199', 950);

  CheckNoRaise(
    procedure
    begin
      Gateway.Received(Times.Once).Autorizar('12345678000199', 950);
    end, 'same literals are received');
  CheckRaises(
    procedure
    begin
      Gateway.Received.Autorizar('12345678000270', 950);
    end, EMockException, 'another document was not received');
  CheckRaises(
    procedure
    begin
      Gateway.Received.Autorizar('12345678000199', 951);
    end, EMockException, 'another value was not received');
  CheckNoRaise(
    procedure
    begin
      Gateway.Received(Times.Once).Autorizar('12345678000199', Arg.Any<Integer>);
    end, 'literal plus matcher is received');
  CheckRaises(
    procedure
    begin
      Gateway.Received.Autorizar('12345678000270', Arg.Any<Integer>);
    end, EMockException, 'literal plus matcher rejects another document');
  CheckNoRaise(
    procedure
    begin
      Gateway.DidNotReceive.Autorizar('12345678000270', 950);
    end, 'DidNotReceive with another document passes');
end;

procedure TestVerifyChecksEverySetup;
var
  Gateway: Mock<IGatewayCobranca>;
begin
  WriteLn('Verify checks that every setup was exercised');
  Gateway := Mock<IGatewayCobranca>.Create(TMockBehavior.Strict);
  Gateway.Setup.Returns('AUT').When.Autorizar(Arg.Any<string>, Arg.Any<Integer>);
  Gateway.Setup.Executes(procedure(Inv: IInvocation) begin end).When.Estornar(Arg.Any<string>);

  Gateway.Instance.Autorizar('105', 950);
  CheckRaises(
    procedure
    begin
      Gateway.Verify;
    end, EMockException, 'Verify fails while Estornar was never called');

  Gateway.Instance.Estornar('105');
  CheckNoRaise(
    procedure
    begin
      Gateway.Verify;
    end, 'Verify passes once every setup was exercised');

  // The Executes closure shares this routine's frame, which holds Gateway:
  // Reset drops the setup and breaks the reference cycle.
  Gateway.Reset;
end;

procedure TestCallsBaseForUnconfiguredMembers;
var
  Calculadora: Mock<TCalculadoraTaxa>;
begin
  WriteLn('CallsBaseForUnconfiguredMembers runs the original implementation');
  Calculadora := Mock<TCalculadoraTaxa>.Create.CallsBaseForUnconfiguredMembers;
  Calculadora.Setup.Returns(99).When.Dobro(Arg.Any<Integer>);

  Check(Calculadora.Instance.Taxa = 15, 'unconfigured member runs the base class',
    CurrToStr(Calculadora.Instance.Taxa));
  Check(Calculadora.Instance.Dobro(4) = 99, 'configured member returns the setup value');
end;

procedure TestReturnValueIsCoerced;
var
  Saldo: Mock<ISaldo>;
begin
  WriteLn('Return value is coerced to the method return type');
  Saldo := Mock<ISaldo>.Create;
  Saldo.Setup.Returns(1250.5).When.Saldo;
  Saldo.Setup.Returns(42).When.Total;

  CheckNoRaise(
    procedure
    begin
      Check(Saldo.Instance.Saldo = 1250.5, 'Double setup returns as Currency');
    end, 'Currency method with a Double setup does not raise');
  CheckNoRaise(
    procedure
    begin
      Check(Saldo.Instance.Total = 42, 'Integer setup returns as Int64');
    end, 'Int64 method with an Integer setup does not raise');
end;

type
  IDependenciaA = interface
    ['{0E7A3C51-6B2D-4F81-9A3E-5C1D7B2F4A10}']
  end;

  IDependenciaB = interface
    ['{0E7A3C51-6B2D-4F81-9A3E-5C1D7B2F4A11}']
  end;

  TDependenciaA = class(TInterfacedObject, IDependenciaA);
  TDependenciaB = class(TInterfacedObject, IDependenciaB);

  TPrecisaDeDuas = class
  public
    A: IDependenciaA;
    B: IDependenciaB;
    constructor Create(const DepA: IDependenciaA; const DepB: IDependenciaB);
  end;

  TSemConstrutor = class
  end;

constructor TPrecisaDeDuas.Create(const DepA: IDependenciaA; const DepB: IDependenciaB);
begin
  inherited Create;
  A := DepA;
  B := DepB;
end;

procedure TestContainerRefusesMissingDependency;
var
  Services: TDextServices;
  Provider: IServiceProvider;
  Obj: TPrecisaDeDuas;
  Livre: TSemConstrutor;
  Msg: string;
begin
  // Only IDependenciaA is registered: the constructor cannot be satisfied
  Services := TDextServices.New;
  Services.AddSingleton<IDependenciaA, TDependenciaA>;
  Services.AddTransient<TPrecisaDeDuas>;
  Services.AddTransient<TSemConstrutor>;
  Provider := Services.BuildServiceProvider;
  Msg := '';
  Obj := nil;
  try
    Obj := TDextServices.GetRequiredServiceObject<TPrecisaDeDuas>(Provider);
  except
    on E: Exception do
      Msg := E.Message;
  end;
  Check(Obj = nil, 'a missing dependency does not build an object with nil fields');
  Check(Pos('No satisfiable constructor', Msg) > 0, 'the container says the constructor cannot be satisfied', Msg);
  Obj.Free;

  // A class without constructors of its own is still built
  Livre := TDextServices.GetRequiredServiceObject<TSemConstrutor>(Provider);
  Check(Livre <> nil, 'a class without its own constructor is still created');
  Livre.Free;

  // With both registered, both are injected
  Services := TDextServices.New;
  Services.AddSingleton<IDependenciaA, TDependenciaA>;
  Services.AddSingleton<IDependenciaB, TDependenciaB>;
  Services.AddTransient<TPrecisaDeDuas>;
  Provider := Services.BuildServiceProvider;
  Obj := TDextServices.GetRequiredServiceObject<TPrecisaDeDuas>(Provider);
  try
    Check(Assigned(Obj.A) and Assigned(Obj.B), 'both dependencies are injected when registered');
  finally
    Obj.Free;
  end;
end;

procedure TestServiceProviderInjectsMocks;
var
  Provider: TTestServiceProvider;
  Gateway: Mock<IGatewayCobranca>;
  Servico: IServicoCobranca;
  Resultado: string;
begin
  WriteLn('TTestServiceProvider injects mocks into services built by the container');
  Gateway := Mock<IGatewayCobranca>.Create;
  Gateway.Setup.Returns('AUT-DI').When.Autorizar(Arg.Any<string>, Arg.Any<Integer>);

  Provider := TTestServiceProvider.Create;
  try
    Provider.AddTransient<IServicoCobranca, TServicoCobranca>;
    Provider.AddMock<IGatewayCobranca>(Gateway);
    Resultado := '';
    CheckNoRaise(
      procedure
      begin
        Servico := Provider.GetMockOrService<IServicoCobranca>;
        Resultado := Servico.Cobrar('105', 950);
      end, 'service built by the container receives the mock');
    Check(Resultado = 'AUT-DI', 'mock setup reaches the service', Resultado);
    Servico := nil;
  finally
    Provider.Free;
  end;
end;

procedure TestServiceProviderReplace;
var
  Provider: TTestServiceProvider;
  Real, Substituto: Mock<IGatewayCobranca>;
  Servico: IServicoCobranca;
begin
  WriteLn('TTestServiceProvider.Replace wins over an earlier registration');
  Real := Mock<IGatewayCobranca>.Create;
  Real.Setup.Returns('REAL').When.Autorizar(Arg.Any<string>, Arg.Any<Integer>);
  Substituto := Mock<IGatewayCobranca>.Create;
  Substituto.Setup.Returns('SUBSTITUTO').When.Autorizar(Arg.Any<string>, Arg.Any<Integer>);

  Provider := TTestServiceProvider.Create;
  try
    Provider.AddTransient<IServicoCobranca, TServicoCobranca>;
    Provider.AddMock<IGatewayCobranca>(Real);
    Provider.Replace<IGatewayCobranca>(Substituto);
    Servico := Provider.GetMockOrService<IServicoCobranca>;
    Check(Servico.Cobrar('105', 950) = 'SUBSTITUTO', 'replacement is the one injected');
    Servico := nil;
  finally
    Provider.Free;
  end;
end;

procedure TestAutoMockerWithoutRtti;
var
  Mocker: TAutoMocker;
begin
  WriteLn('TAutoMocker reports an interface without RTTI instead of crashing');
  Mocker := TAutoMocker.Create;
  try
    CheckRaises(
      procedure
      begin
        Mocker.CreateInstance<TDependeSemRtti>.Free;
      end, EMockException, 'interface without {$M+} raises EMockException');
  finally
    Mocker.Free;
  end;
end;

procedure TestAutoMockerNonOrdinalParameters;
var
  Mocker: TAutoMocker;
  Instancia: TComNome;
begin
  WriteLn('TAutoMocker fills non-ordinal constructor parameters with defaults');
  Mocker := TAutoMocker.Create;
  try
    Instancia := nil;
    CheckNoRaise(
      procedure
      begin
        Instancia := Mocker.CreateInstance<TComNome>;
      end, 'string parameter does not raise');
    if Instancia <> nil then
    try
      Check(Instancia.Gateway <> nil, 'interface parameter receives a mock');
      Check(Instancia.Nome = '', 'string parameter receives an empty string');
      Mocker.GetMock<IGatewayCobranca>.Setup.Returns('AUTO').When.Autorizar(Arg.Any<string>, Arg.Any<Integer>);
      Check(Instancia.Gateway.Autorizar('105', 950) = 'AUTO', 'GetMock configures the injected mock');
    finally
      Instancia.Free;
    end;
  finally
    Mocker.Free;
  end;
end;

procedure TestEventBusCanBeMocked;
var
  Bus: Mock<IEventBus>;
begin
  WriteLn('IEventBus can be mocked and verified');
  Bus := Mock<IEventBus>.Create;
  Bus.Instance.DispatchBackground(TypeInfo(Integer), TValue.From<Integer>(105));
  CheckNoRaise(
    procedure
    begin
      Bus.Received(Times.Once).DispatchBackground(Arg.Any<PTypeInfo>, Arg.Any<TValue>);
    end, 'DispatchBackground was received');
end;

var
  DependenciasLiberadas: Integer = 0;

type
  TDependenciaContada = class
  public
    destructor Destroy; override;
    function Valor: Integer; virtual;
  end;

  TUsaDependencia = class
  private
    FDep: TDependenciaContada;
  public
    constructor Create(Dep: TDependenciaContada);
    property Dep: TDependenciaContada read FDep;
  end;

  TDonoDaDependencia = class
  private
    FDep: TDependenciaContada;
  public
    constructor Create(Dep: TDependenciaContada);
    destructor Destroy; override;
  end;

destructor TDependenciaContada.Destroy;
begin
  Inc(DependenciasLiberadas);
  inherited;
end;

function TDependenciaContada.Valor: Integer;
begin
  Result := 1;
end;

constructor TUsaDependencia.Create(Dep: TDependenciaContada);
begin
  inherited Create;
  FDep := Dep;
end;

constructor TDonoDaDependencia.Create(Dep: TDependenciaContada);
begin
  inherited Create;
  FDep := Dep;
end;

destructor TDonoDaDependencia.Destroy;
begin
  FDep.Free;
  inherited;
end;

procedure TestAutoMockerFreesClassDependency;
var
  Mocker: TAutoMocker;
  Sut: TUsaDependencia;
begin
  DependenciasLiberadas := 0;
  Mocker := TAutoMocker.Create;
  Sut := Mocker.CreateInstance<TUsaDependencia>;
  Mocker.GetMock<TDependenciaContada>.Setup.Returns(7).When.Valor;
  Check(Sut.Dep.Valor = 7, 'class dependency is a mock');
  Sut.Free;
  Mocker.Free;
  Check(DependenciasLiberadas = 1, 'the mocker frees the class dependency',
    IntToStr(DependenciasLiberadas));
end;

procedure TestSutMayFreeItsMockedDependency;
var
  Mocker: TAutoMocker;
  Sut: TDonoDaDependencia;
begin
  DependenciasLiberadas := 0;
  Mocker := TAutoMocker.Create;
  Sut := Mocker.CreateInstance<TDonoDaDependencia>;
  Sut.Free;
  Check(DependenciasLiberadas = 1, 'Free on a mocked class runs its destructor',
    IntToStr(DependenciasLiberadas));
  CheckNoRaise(
    procedure
    begin
      Mocker.Free;
    end, 'the mocker does not free it a second time');
  Check(DependenciasLiberadas = 1, 'freed exactly once', IntToStr(DependenciasLiberadas));
end;

procedure TestOverloadsWithSameArityKeepTheirSetups;
var
  Busca: Mock<IBusca>;
begin
  Busca := Mock<IBusca>.Create;
  Busca.Setup.Returns(1).When.Buscar(Arg.Any<string>);
  Busca.Setup.Returns(2).When.Buscar(Arg.Any<Integer>);
  Check(Busca.Instance.Buscar('105') = 1, 'string overload keeps its setup');
  Check(Busca.Instance.Buscar(105) = 2, 'Integer overload keeps its setup');
  CheckNoRaise(
    procedure
    begin
      Busca.Received(Times.Once).Buscar(Arg.Any<string>);
      Busca.Received(Times.Once).Buscar(Arg.Any<Integer>);
    end, 'Received counts each overload separately');
end;

procedure TestMatchersAreKeptPerThread;
const
  Iteracoes = 20000;
var
  Erros: Integer;
  Pronto: TCountdownEvent;
  Trabalhar: TProc;
begin
  Erros := 0;
  Pronto := TCountdownEvent.Create(2);
  try
    Trabalhar :=
      procedure
      var
        I: Integer;
      begin
        try
          for I := 1 to Iteracoes do
          begin
            Arg.Any<Integer>;
            Arg.Any<string>;
            if Length(TMatcherFactory.GetMatcherEntries) <> 2 then
              TInterlocked.Increment(Erros);
          end;
        except
          TInterlocked.Increment(Erros);
        end;
        Pronto.Signal;
      end;
    TThread.CreateAnonymousThread(Trabalhar).Start;
    TThread.CreateAnonymousThread(Trabalhar).Start;
    Pronto.WaitFor;
  finally
    Pronto.Free;
  end;
  Check(Erros = 0, 'each thread sees only its own Arg matchers', IntToStr(Erros));
  Check(Length(TMatcherFactory.GetMatcherEntries) = 0,
    'the main thread has no matchers left from the workers');
end;

function RaisesWithText(const Action: TProc; const Text: string): Boolean;
begin
  Result := False;
  try
    Action();
  except
    on E: EMockException do
      Result := Pos(Text, E.Message) > 0;
  end;
end;

procedure TestSetupThatIsNotInterceptedIsReported;
var
  Contador: Mock<TContadorSemRtti>;
  Total: Integer;
begin
  WriteLn('Setup or Received on a call the mock cannot intercept');
  Contador := Mock<TContadorSemRtti>.Create;
  Total := Contador.Setup.Returns(7).When.Total;
  Check(Total = 0, 'the protected getter without RTTI runs the real code');
  Check(RaisesWithText(
    procedure
    begin
      Contador.Instance.Contar;
    end, 'RTTI EXPLICIT METHODS'),
    'using the instance after a lost setup raises, with the RTTI hint');

  Contador.Setup.Returns(3).When.Contar;
  Check(Contador.Instance.Contar = 3, 'the mock is usable again after the error');

  Total := Contador.Setup.Returns(7).When.Total;
  Check(RaisesWithText(
    procedure
    begin
      Contador.Setup.Returns(5).When.Contar;
    end, 'Setup...When was not intercepted'),
    'the next setup is not taken by the lost one');
  Check(Contador.Instance.Contar = 3, 'the earlier setup of Contar is untouched');

  Total := Contador.Received.Total;
  Check(RaisesWithText(
    procedure
    begin
      Contador.Verify;
    end, 'Received was not intercepted'),
    'a lost Received raises instead of verifying nothing');
end;

procedure Run(const Test: TProc; const Name: string);
begin
  try
    Test();
  except
    on E: Exception do
    begin
      Inc(Failures);
      WriteLn('  FAIL: ', Name, ' crashed -> ', E.ClassName, ': ', E.Message);
    end;
  end;
  WriteLn;
end;

begin
  SetConsoleCharSet;
  Run(TestSetupMixingLiteralAndMatcher, 'TestSetupMixingLiteralAndMatcher');
  Run(TestAmbiguousMatcherIsReported, 'TestAmbiguousMatcherIsReported');
  Run(TestReceivedComparesLiteralArguments, 'TestReceivedComparesLiteralArguments');
  Run(TestVerifyChecksEverySetup, 'TestVerifyChecksEverySetup');
  Run(TestCallsBaseForUnconfiguredMembers, 'TestCallsBaseForUnconfiguredMembers');
  Run(TestReturnValueIsCoerced, 'TestReturnValueIsCoerced');
  Run(TestServiceProviderInjectsMocks, 'TestServiceProviderInjectsMocks');
  Run(TestServiceProviderReplace, 'TestServiceProviderReplace');
  Run(TestAutoMockerWithoutRtti, 'TestAutoMockerWithoutRtti');
  Run(TestAutoMockerNonOrdinalParameters, 'TestAutoMockerNonOrdinalParameters');
  Run(TestEventBusCanBeMocked, 'TestEventBusCanBeMocked');
  Run(TestOverloadsWithSameArityKeepTheirSetups, 'TestOverloadsWithSameArityKeepTheirSetups');
  Run(TestAutoMockerFreesClassDependency, 'TestAutoMockerFreesClassDependency');
  Run(TestSutMayFreeItsMockedDependency, 'TestSutMayFreeItsMockedDependency');
  Run(TestMatchersAreKeptPerThread, 'TestMatchersAreKeptPerThread');
  Run(TestContainerRefusesMissingDependency, 'TestContainerRefusesMissingDependency');
  Run(TestSetupThatIsNotInterceptedIsReported, 'TestSetupThatIsNotInterceptedIsReported');

  WriteLn(Format('%d checks, %d failures', [Checks, Failures]));
  if Failures > 0 then
    ExitCode := 1;
end.
