# 8. Testes

O Dext inclui um framework de testes poderoso inspirado no NUnit/xUnit, com mocking, assertions fluentes e test runner integrado.

## Capítulos

1. [Mocking](mocking.md) - `Mock<T>` para interfaces
2. [Assertions](assertions.md) - Sintaxe fluente `Should()`
3. [Snapshots](snapshots.md) - Testes de snapshot JSON
4. [Projetos não-Dext](projetos-nao-dext.md) - DUnit / DUnitX / DUnit2 no Explorer sem reescrever
5. [Test Explorer](test-explorer.md) - Compilar a DLL, instalar, DUnit, Google Test e cobertura só no Win64x
6. [Testcontainers-like](test-containers.md) - Runtime em memória + presets Postgres/Redis/MinIO/Mongo

## Estrutura do Projeto de Testes (.dpr)

Crie um projeto Console Application separado para os testes:

```pascal
program MeuProjeto.Testes;

{$APPTYPE CONSOLE}

uses
  Dext.MM,             // Opcional: Wrapper FastMM5
  Dext.Utils,          // SetConsoleCharSet, ConsolePause
  System.SysUtils,
  Dext.Testing,        // Facade principal (Assert, TTest, Should)
  MeusTestes in 'MeusTestes.pas';

begin
  try
    // Novo Runner Fluente Simplificado
    RunTests(ConfigureTests
      .Verbose             // Saída detalhada
      // .UseTestInsight   // Opcional: Força TestInsight mesmo fora da IDE
      // .UseDashboard     // Opcional: Inicia o Dashboard Web
      .RegisterFixtures([
        TDiscountServiceTests,
        TUsuarioServiceTests
      ])
    );
  except
    on E: Exception do
      Writeln('ERRO FATAL: ', E.ClassName, ': ', E.Message);
  end;
end.
```

## Escrevendo Testes (Atributos)

```pascal
uses
  Dext.Testing; // Facade única

type
  [TestFixture]
  TDiscountServiceTests = class
  public
    [Setup]
    procedure Setup;

    [TearDown]
    procedure TearDown;

    [Test]
    procedure Deve_Nao_Dar_Desconto_Para_Padrao;

    [Test]
    [TestCase(100.0, False, '', 0.0)]
    [TestCase(100.0, True, '', 10.0)]
    [TestCase(200.0, False, 'BLACKFRIDAY', 30.0)]
    procedure Deve_Calcular_Regras_Desconto(const Subtotal: Double; const IsVip: Boolean; const Coupon: string; const ExpectedDiscount: Double);
  end;
```

`[TestCase]` e `[TestCaseSource]` já fazem do método um teste; o `[Test]` ao
lado deles é opcional. `[TestCaseSource('Nome')]` pede uma `class function`
pública, sem parâmetros, que devolve `TArray<TArray<TValue>>`, na fixture ou na
classe passada como primeiro argumento (`[TestCaseSource(TFonte, 'Nome')]`). Se o nome, a visibilidade ou o tipo de
retorno estiverem errados, ou se a fonte não devolver nenhum caso, o teste
falha com uma mensagem que diz qual; ele nunca fica fora da execução.

### Casos gerados

Quando a pergunta é uma combinação de valores, e não uma tabela de linhas,
coloque `[Values]`, `[Range]` ou `[Random]` nos parâmetros. O runner gera
todas as combinações e dá a cada caso o nome com os seus valores:

```pascal
[Test]
procedure Desconto_E_Aceito(
  [Values(1250, 5000)] Valor: Integer;
  [Range(0, 15, 5)] Percentual: Integer);   // 8 casos: (1250, 0) ... (5000, 15)
```

O `[Random(Min, Max, Quantidade)]` usa uma semente tirada do nome do teste, e
por isso os mesmos valores voltam em toda execução. O
`[RandomText(TamanhoMin, TamanhoMax, Quantidade)]` faz o mesmo para um parâmetro
string (letras, dígitos, espaços, acentos, aspas e separadores), e o
`[RandomDate('2026-01-01', '2026-12-31', Quantidade)]` para um parâmetro
`TDateTime`; a data entra no nome do teste em formato ISO. O `[Combinatorial]` é
opcional.

Quando um caso gerado falha, o runner procura um caso menor que também falhe:
um inteiro em direção a zero (ou ao limite mais próximo), uma string em direção
a um prefixo mais curto, uma data em direção à primeira. A mensagem termina com
`Smallest failing case found: Desconto_E_Aceito(100, 0)`, e o evento `test` traz
o caso em `smallest_case`. Cada tentativa executa o `[Setup]`, o teste e o
`[TearDown]`; um teste com `[Timeout]` não é reduzido.

> [!NOTE]
> O runner cria uma instância por classe de fixture e executa todos os testes
> dela nessa instância. O construtor sem parâmetros da fixture é executado uma
> vez; o estado de cada teste vai no `[Setup]`. Um construtor que levanta
> exceção reprova só aquela fixture.

### Fixtures em paralelo

Marque a fixture com `[Parallelizable]` e permita mais de uma ao mesmo tempo
com `TTest.Configure.MaxParallelism(4)` (ou `-parallel:4`). Cada fixture é
executada numa thread de trabalho, e os testes dela continuam um de cada vez.
Fixtures que dividem um recurso recebem o mesmo grupo,
`[Parallelizable('Banco')]`, e nunca se sobrepõem. Sem o atributo, a fixture é
executada sozinha, como antes. Os relatórios mantêm a ordem de uma execução
serial. Os mocks funcionam em fixtures paralelas: cada thread guarda os próprios
matchers `Arg`, e o `Setup` ou o `Received` que os consome roda na mesma thread.

### Vazamento de memória por teste

`TTest.Configure.DetectMemoryLeaks` (ou `-leaks`) reprova o teste que passa mas
deixa objetos vivos depois do `[TearDown]`. A mensagem diz as classes:
`Memory leak: 1 object(s) created by the test were not freed after [TearDown]:
TFatura x 1`. Uma camada fina sobre o gerenciador de memória em uso (o da RTL, o
FastMM5 ou o mimalloc) anota os blocos alocados entre o `[Setup]` e o
`[TearDown]`; não há dependência nem pilha da alocação.

Um cache preenchido no primeiro uso não é vazamento: objetos de RTTI, os
comparadores e encodings padrão da RTL e os caches de metadados do Dext ficam de
fora, com todos os blocos a que apontam. Para um cache seu,
`IgnoreMemoryLeaksOf([TMeuCache])`. Um cache cujo contêiner já existia antes do
teste não aparece assim; aqueça-o no `[BeforeAll]`, que fica fora da
verificação, ou marque o teste ou a fixture com `[IgnoreMemoryLeaks]`. Um bloco
que o código registra com `RegisterExpectedMemoryLeak` também fica de fora.
Strings e buffers sozinhos não são apontados: uma string vazada pende de um
objeto vazado, e o objeto é apontado.

Os objetos de primeiro uso do próprio Dext são conhecidos da verificação: o pool
de nós JSON é esvaziado antes de cada contagem, o primeiro provider que o
`TDextServices.BuildServiceProvider` guarda como `TDextServices.DefaultProvider`
fica de fora com o que ele alcança, assim como a thread do timer do `CancelAfter`
e o pool de threads da RTL por trás do `TTask`. Dois outros você aquece no
`[BeforeAll]`: o `Prototype.Entity<T>`, que guarda um protótipo por classe, e o
driver FireDAC da primeira conexão. Para um pool seu,
`TMemoryLeakMonitor.AddPoolCleaner` (esvaziado antes de cada contagem); para um
objeto que o processo guarda de propósito, `TMemoryLeakMonitor.AddCacheRoot`. O
`[IgnoreMemoryLeaks]` também tira a camada de contagem da cadeia do gerenciador
de memória naquele teste, para o código que instala um gerenciador próprio. Com
`DEXT_LEAKS_DETAIL=1`, a mensagem traz todas as classes, não só as seis
primeiras.

A verificação fica desligada numa execução em paralelo, em que os blocos de um
teste se misturariam aos dos outros. Verificado em Win32, Win64 e Linux64.

### Stack trace no Linux

No Linux64, a falha mostra os mesmos frames que no Windows,
`[ 3] Cobranca.TFatura.Liquidar (Cobranca.pas:28)`. A pilha é capturada com
`backtrace()` quando a exceção é levantada, e o `llvm-symbolizer` ou o `addr2line`
(binutils) lê a informação de depuração DWARF para dar nome a cada frame.
Compile o projeto de teste com informação de depuração e sem otimização (Debug,
`$O-`): um build otimizado incorpora rotinas pequenas a quem as chama, e os
frames delas somem; no Linux, o `Dext.Testing` emite um hint de compilação quando
o `$O+` está ligado. `Scripts/linux/Build-LinuxTests.ps1` compila um projeto de
teste para Linux64 sem PAServer e pode executá-lo no Docker ou no WSL (veja
`Scripts/linux/README.md`). Sem nenhuma das duas ferramentas, o frame sai como
`módulo + $offset`. `DEXT_SYMBOLIZER` indica a ferramenta, ou desliga a
resolução com `off`. Os nomes de unit vêm dos símbolos desembaralhados, então
`Dext.Testing.Runner` mantém a grafia, mas `System.SysUtils` aparece como
`System.Sysutils`.

### Injeção de dependência nos testes

`TTestServiceProvider` (`Dext.Testing.DI`) é um container para testes. Parta do
registro que a aplicação usa, troque só a fronteira externa e resolva o serviço
como a aplicação resolve:

```pascal
Services := TDextServices.New;
RegistrarCobranca(Services);                  // a raiz de composição da aplicação
Provider := TTestServiceProvider.Create(Services);
Provider.Replace<IGatewayCobranca>(GatewayMock);
Provider.Build;
Escopo := Provider.CreateScope;
Servico := TDextServices.GetRequiredServiceObject<TServicoCobranca>(Escopo.ServiceProvider);
```

O container escolhe o construtor de mais parâmetros que ele consegue
satisfazer, então o teste exercita o grafo que a aplicação monta. Quando
nenhum pode ser satisfeito, a resolução falha com `No satisfiable constructor
found`; uma dependência que faltou no registro quebra o teste, em vez de chegar
como `nil`. Dois escopos
verificam os tempos de vida: um serviço `Scoped` é uma instância por escopo, um
`Singleton` é uma instância para todos. `AddMock`, `AddSingleton` e
`AddTransient` montam um container do zero. Um mock guardado num campo da
fixture precisa ser limpo no `[TearDown]`, ou a verificação de vazamento o
aponta.

## Início Rápido

```pascal
uses
  Dext.Testing,   // Facade: Assert, Should, TTest
  Dext.Mocks;     // Mock<T> - record genérico, NÃO está na facade

type
  [TestFixture]
  TUsuarioServiceTests = class
  private
    FService: TUsuarioService;
    FMockRepo: Mock<IUsuarioRepository>;
  public
    [Setup]
    procedure Setup;

    [Test]
    procedure GetUsuario_RetornaUsuario_SeExiste;
  end;

procedure TUsuarioServiceTests.Setup;
begin
  FMockRepo := Mock<IUsuarioRepository>.Create;
  FService := TUsuarioService.Create(FMockRepo.Instance);
end;

procedure TUsuarioServiceTests.GetUsuario_RetornaUsuario_SeExiste;
var
  User: TUsuario;
begin
  // Arrange
  User := TUsuario.Create;
  User.Name := 'João';
  FMockRepo.Setup.Returns(User).When.FindById(Arg.Any<Integer>);

  // Act
  var Result := FService.GetById(1);

  // Assert
  Should(Result).NotBeNil;
  Should(Result.Name).Be('João');

  // Verify
  FMockRepo.Received(Times.Once).FindById(1);
end;
```

> [!IMPORTANT]
> `Mock<T>` é um **Record Genérico** — ele vive em `Dext.Mocks` (NÃO na facade `Dext.Testing`) e **NÃO** precisa de `.Free`.

## Assertions Fluentes

```pascal
// Valores Simples
Should(Total).Be(100);
Should(Nome).StartWith('Jo').AndAlso.EndWith('ão');

// Coleções
Should(Lista).Contain(Item);
Should(Lista).HaveCount(5);

// Exceções
Should(procedure begin Calc.DivByZero end).Throw<EInvalidOp>;

// Asserções Inteligentes (Fortemente Tipadas)
var u := Prototype.Entity<TUsuario>; // Entidade fantasma para metadados
Should(User).HaveValue(u.Name, 'Maria');

// Enums: com uma Smart Property (Prop<TUserStatus>), informe o tipo do enum
Should.Enum<TUserStatus>(User.Status).Be(usActive);
Should(User).HaveValue<TUserStatus>(u.Status, usActive);
```

## Teste de Entidades (Aviso sobre Memória)

Ao testar entidades com coleções `OwnsObjects=False` (necessário para compatibilidade com ORM), **você deve liberar itens filhos manualmente** no `finally` do teste:

```pascal
var Pedido := TPedido.Create;
var Item := TItemPedido.Create;  // Criado manualmente
try
  Pedido.Itens.Add(Item);
  Pedido.CalcularTotal;
  // Assert...
finally
  Pedido.Free; // Libera Pedido e a Lista (mas NÃO o Item)
  Item.Free;   // OBRIGATÓRIO: Libera o item filho manualmente
end;
```

**Por quê?** Entidades usam `OwnsObjects = False` para evitar Double Free quando gerenciadas por um DbContext. Em testes unitários (sem DbContext), isso significa que objetos filhos devem ser liberados pelo testador.

## Testes de Integração (Scripts PowerShell)

Toda Web API deve ter um script de teste de integração PowerShell (ex: `Test.MeuProjeto.ps1`) na raiz do projeto.

### Estrutura Recomendada

1. Configuração (BaseURL, codificação UTF-8)
2. Health Check (valida se o servidor responde)
3. Auth / Geração de Token
4. Testes de casos de uso (CRUD, Fluxos de Negócio)
5. Validação de resultados (Códigos HTTP, conteúdo JSON)

### Dicas

- **Erros IPv6/404**: Use sempre `$baseUrl = "http://127.0.0.1:9000"` em vez de `localhost`
- **Headers**: Defina `Accept: application/json` e `Content-Type: application/json; charset=utf-8` explicitly
- **Enums**: Por padrão, o Dext serializes enums como strings (`"tsAberto"` e não `1`)
- **JWT**: Se a API usar JWT, inclua uma função `New-JwtToken` no script

## Integração com a IDE (Dext Test Explorer)

O Dext inclui suporte nativo de alto nível com o **Dext Test Explorer**, um Expert (plugin) completo para a IDE RAD Studio Delphi. Ele oferece uma interface visual interativa e integrada para descobrir, executar e analisar testes diretamente do seu ambiente de desenvolvimento.

### Funcionalidades do Test Explorer:
*   **Descoberta Automática**: Mapeia todas as fixtures e testes RTTI dinamicamente do arquivo de projeto `.dproj`.
*   **Modos de Agrupamento**: Alterne entre agrupamento por estrutura física de código (`Group by Code Structure`) ou status de execução (`Group by Test Status`).
*   **Layout Flexível**: Suporta visualização em Abas (`Tabbed Layout`) ou Layouts Divididos (`Split Bottom/Right Layout`).
*   **Test Inspector**: Exibe detalhes completos sobre o erro, stack trace, duração e localização física do teste. Dê duplo clique no teste para ir direto para a linha do código correspondente.
*   **Exportação Visual**: Menu integrado `...` que permite exportar relatórios diretamente para os formatos **JUnit XML**, **XUnit XML**, **JSON**, **SonarQube XML** ou **HTML Report**.

## Integração Nativa com DUnitX, DUnit e DUnit2

Se o seu projeto já utiliza o **DUnitX**, **DUnit** (clássico) ou **DUnit2** e você deseja visualizar e executar seus testes diretamente no **Dext Test Explorer**, você pode habilitar a integração nativa e desacoplada em poucos passos:

### Como configurar seu projeto de testes:

1. **Adicionar os Arquivos ao Path**: Certifique-se de que a pasta de fontes comuns do Dext (`\Sources\Common`) está presente nos caminhos de pesquisa (Search Path) do seu projeto.
2. **Definir a Diretiva do Compilador**: Adicione a diretiva correspondente ao seu framework nas configurações do projeto (ou no arquivo `Dext.inc`):
   * Para DUnitX: `DEXT_DUNITX`
   * Para DUnit: `DEXT_DUNIT`
   * Para DUnit2: `DEXT_DUNIT2`
3. **Atualizar a Cláusula Uses**: No seu arquivo `.dpr` (projeto principal), adicione as seguintes units:
   ```pascal
   {$IFDEF DEXT_DUNITX}
   Dext.Testing.Integration,
   Dext.Testing.DUnitX,
   {$ENDIF}
   {$IFDEF DEXT_DUNIT}
   Dext.Testing.Integration,
   Dext.Testing.DUnit,
   {$ENDIF}
   {$IFDEF DEXT_DUNIT2}
   Dext.Testing.Integration,
   Dext.Testing.DUnit2,
   {$ENDIF}
   ```
4. **Acionar o Interceptador de CommandLine**: No bloco principal (`begin ... end.`) do arquivo `.dpr`, antes de rodar o runner padrão, execute a verificação da linha de comando:
   ```pascal
   begin
     ReportMemoryLeaksOnShutdown := True;
     // ... outras inicializações ...

   {$IF (defined(DEXT_DUNITX) or defined(DEXT_DUNIT) or defined(DEXT_DUNIT2))}
     if TTestRunnerRegistry.TryExecuteFromCommandLine then
       Exit;
   {$ENDIF}

     // Código padrão de execução do DUnitX, DUnit ou DUnit2 (Console ou GUI)
     // ...
   end.
   ```

Essa abordagem permite que o **Dext Test Explorer** e o **Dext CLI** executem os testes passando parâmetros de comunicação em segundo plano de forma 100% desacoplada e livre de dependências pesadas na IDE.

---

## Integração Alternativa com TestInsight

Caso prefira, o Dext também mantém retrocompatibilidade com o plugin clássico **TestInsight** de Stefan Gliener para rodar os testes escritos no Dext.

### Como Habilitar o TestInsight:
1. Instale o [TestInsight](https://github.com/stefangliener/TestInsight).
2. Adicione a unit `Dext.Testing.TestInsight` na cláusula `uses` do seu arquivo `.dpr`.
3. O framework detectará automaticamente quando a execução for disparada via TestInsight.

## Cobertura de Código (Code Coverage)

O Dext possui suporte a análise de cobertura de código integrado à ferramenta open-source da comunidade **Delphi Code Coverage** (https://github.com/DelphiCodeCoverage/DelphiCodeCoverage). O utilitário `dext.exe` automatiza todo o setup, podendo baixar a última release diretamente do repositório se necessário, além de coordenar a execução e gerar os relatórios.

### Como Executar:
A análise de cobertura é executada de forma simples através da CLI do Dext:
```bash
dext test --coverage
```
Isso gerará relatórios consolidados em formatos compatíveis com analisadores de qualidade de código do mercado (como o SonarQube) e relatórios visuais estáticos (HTML).

> [!TIP]
> **Integração IDE**: compilar a DLL, instalar, os projetos DUnit e Google Test, e a cobertura de linha só no Win64x estão em [Test Explorer](test-explorer.md). O motor CLI (`dext test --coverage`) está **Stable**.

---

## Execução via Linha de Comando

Uso: `MeuProjetoTestes.exe [parâmetros]`

| Parâmetro | Alias | Descrição |
| :--- | :--- | :--- |
| `-verbose` | `-v` | Saída detalhada no console |
| `-log` | | Cria um arquivo de log UTF-8 (`.log`) |
| `-dashboard`| `-d` | Inicia o Dashboard Web local (Dext.Sidecar) |
| `-testinsight`| `-x` | Habilita a comunicação com o TestInsight |
| `-parallel:N` | | Executa até N fixtures `[Parallelizable]` ao mesmo tempo |
| `-list` | | Imprime os testes que a execução rodaria, um `Unidade.Classe.Teste` por linha, e não roda nenhum |
| `-list:arquivo.json` | | Grava a mesma lista como um array JSON |
| `-test:Nome` | | Roda só esse teste (`Unidade.Classe.Teste`, `Classe.Teste` ou `Unidade.Classe`); com os argumentos, como o `-list` mostra (`"Unidade.Classe.Teste(1, 2)"`), só aquele caso; pode repetir |
| `-events:arquivo.ndjson` | | Grava um objeto JSON por linha enquanto a execução anda |
| `-rerun-failed` | | Roda só os testes que falharam na última execução |
| `-allow-empty` | | Uma execução sem nenhum teste termina com 0 em vez de 2 |
| `-leaks` | | Reprova o teste que deixa objetos vivos depois do `[TearDown]` |
| `-repeat:N` | | Executa cada teste N vezes seguidas e lista os que passaram e falharam |

### Saída para agentes e CI

`-list` responde "o que rodaria" sem rodar nada: os filtros valem como numa
execução, e cada `[TestCase]` ou caso gerado é uma linha própria, como
`Testes.Fatura.TFaturaTests.Soma(1, 10)`. No código: `TTest.Configure.ListOnly` ou
`TTestRunner.ListTests(Filtro)`.

`-events:arquivo.ndjson` grava a execução enquanto ela acontece, um objeto JSON por
linha: `run_start` (`total`), `test_start`, `test` (`full_name`, `result` como
`passed`, `failed`, `skipped`, `timeout` ou `error`, `duration_ms`, `message`,
`exception`, `stack`, `categories`; `expected` e `actual` quando uma comparação
`Should(...).Be(...)` falhou; `smallest_case` para um caso gerado reduzido) e
`run_complete` (`total`, `passed`, `failed`, `skipped`, `duration_ms`,
`succeeded` e `unstable` quando um teste passou e falhou). O relatório JSON
(`-json:`) também traz `expected` e `actual`. Uma fase da fixture que falhou (construtor,
`[BeforeAll]`, `[AfterAll]`) chega como evento `test` com `stage`. Se a própria
execução parar, a última linha é `run_error`. Cada linha chega ao arquivo antes de
o próximo teste começar, então outro processo pode acompanhá-lo. No código:
`TTest.Configure.ExportToEvents(Arquivo)`.

Cada execução anota suas falhas em `<exe>.failed.txt`, ao lado do executável, e
apaga o arquivo quando nada falhou; um caso que falhou é anotado com os seus argumentos. `-rerun-failed` roda só esses testes (e só os casos que falharam); sem nada
anotado, não roda nada e termina com 0. Quando um teste falha, o resumo termina com
o comando para rodar as falhas de novo. O arquivo reflete só a última execução,
inclusive uma execução parcial feita com `-test:` ou com filtro.

`-repeat:N` (no código, `TTest.Configure.RepeatEachTest(N)`) executa cada teste N
vezes seguidas, cada execução contada como um teste. Um teste que passou e falhou
aparece no fim do resumo como instável, e em `run_complete` como `unstable`: o
teste flaky encontrado antes de chegar ao pipeline.

Códigos de saída:

| Código | Significado |
| :--- | :--- |
| 0 | Todo teste que rodou passou (também `-list` e um `-rerun-failed` vazio) |
| 1 | Pelo menos um teste falhou |
| 2 | Nenhum teste rodou, e `-allow-empty` não foi passado |
| 3 | A própria execução não terminou (uma exceção fora dos testes) |

### Dext CLI

```bash
dext test
dext test --coverage
dext test --html --output RelatorioTestes.html
```

---

[← Tempo Real](../07-tempo-real/README.md) | [Próximo: Mocking →](mocking.md)
