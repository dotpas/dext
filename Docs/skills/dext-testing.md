---
name: dext-testing
description: Write unit tests with the Dext Testing Framework — test fixtures, mocking interfaces, fluent assertions, and running tests.
---

# Dext Testing Framework

## Core Imports

```pascal
uses
  Dext.Testing; // Facade: Assert, Should, TTest, [TestFixture], [Test], etc.
  Dext.Mocks;   // Mock<T> — NOT included in Dext.Testing facade
```

> `Mock<T>` lives in `Dext.Mocks`, not in the `Dext.Testing` facade.
> Import both when writing tests with mocks.

## Test Project Structure (`.dpr`)

Create a separate **Console Application** project for tests:

```pascal
program MyProject.Tests;

{$APPTYPE CONSOLE}

uses
  Dext.MM,          // Optional: FastMM5 memory manager
  Dext.Utils,       // SetConsoleCharSet, ConsolePause
  System.SysUtils,
  Dext.Testing,     // Main facade
  TUserServiceTests in 'UserServiceTests.pas',
  TOrderTests in 'OrderTests.pas';

begin
  SetConsoleCharSet;  // REQUIRED for all console projects

  TTest.SetExitCode(
    TTest.Configure
      .Verbose            // REQUIRED: without this, output is silent
      .RegisterFixtures([TUserServiceTests, TOrderTests])
      .Run
  );

  ConsolePause;  // Keeps console open in IDE
end.
```

## Test Fixture — Attributes

```pascal
uses
  Dext.Testing;

type
  [TestFixture]
  TUserServiceTests = class
  public
    [Setup]
    procedure Setup;       // Runs before each test

    [TearDown]
    procedure TearDown;    // Runs after each test

    [Test]
    procedure Should_ReturnUser_WhenExists;

    [Test]
    [TestCase(1, 2, 3)]    // Parameters: A=1, B=2, Expected=3
    [TestCase(10, 5, 15)]
    procedure Should_Add_WithParams(A, B, Expected: Integer);

    [Test]
    [RepeatTest(3)]        // Repeat is reserved; [&Repeat(3)] is the .NET spelling
    [Timeout(200)]         // Counts only this method, not [Setup] or [TearDown]
    procedure Should_Finish;
  end;
```

`[Fixture]` is a synonym of `[TestFixture]`, exported by `Dext.Testing` (one `uses` is enough).

`[MaxTime(ms)]` warns and still passes. Its clock includes `[Setup]`. `[Timeout]` fails the test. A run that executes no tests fails unless the host calls `AllowEmptyRun` before `Run`. `dext test` exits with code 1 when the suite fails or coverage is below `CoverageThreshold`.

## Mocking with `Mock<T>`

`Mock<T>` is a **generic record** — it does NOT need `.Free`.

```pascal
uses
  Dext.Testing,   // TestFixture, Test, etc.
  Dext.Mocks;     // Mock<T>

type
  [TestFixture]
  TUserServiceTests = class
  private
    FService: TUserService;
    FMockRepo: Mock<IUserRepository>;
  public
    [Setup]
    procedure Setup;

    [Test]
    procedure GetUser_ReturnsUser_WhenExists;

    [Test]
    procedure GetUser_ReturnsNil_WhenNotFound;
  end;

procedure TUserServiceTests.Setup;
begin
  FMockRepo := Mock<IUserRepository>.Create;
  FService := TUserService.Create(FMockRepo.Instance);
end;

procedure TUserServiceTests.GetUser_ReturnsUser_WhenExists;
var
  User: TUser;
begin
  // Arrange
  User := TUser.Create;
  User.Name := 'Alice';
  FMockRepo.Setup.Returns(User).When.FindById(Arg.Any<Integer>);

  // Act
  User := FService.GetById(1);

  // Assert
  Should(User).NotBeNil;
  Should(User.Name).Be('Alice');

  // Verify
  FMockRepo.Received(Times.Once).FindById(1);
end;

procedure TUserServiceTests.GetUser_ReturnsNil_WhenNotFound;
var
  User: TUser;
begin
  // Arrange
  FMockRepo.Setup.Returns(nil).When.FindById(Arg.Any<Integer>);

  // Act
  User := FService.GetById(999);

  // Assert
  Should(User).BeNil;
end;
```

### Mock Setup Patterns

```pascal
// Return a value
FMock.Setup.Returns(SomeValue).When.MethodName(Args);

// Return different values in sequence
FMock.Setup.Returns(User1).When.GetNext;
// On second call, returns User2, etc.

// Return nil
FMock.Setup.Returns(nil).When.MethodName(Arg.Any<T>);

// Throw exception
FMock.Setup.Throws(ENotFoundException).When.FindById(999);

// Argument matchers
Arg.Any<Integer>          // Any integer value
Arg.Is<string>('alice')   // Exact match
Arg.IsNot<string>('')     // Not equal
```

`Arg` matchers are recorded per thread: a `Setup` or `Received` with matchers is safe in parallel fixtures, as long as the matchers and the call they belong to run on the same thread (write them in the same statement).

A class mock (`Mock<TSomeClass>`) intercepts only virtual methods with RTTI. A `protected virtual` getter behind a property has no RTTI by default: compile the class with `{$RTTI EXPLICIT METHODS([vcProtected, vcPublic, vcPublished])}`, or the setup is lost. A lost `Setup...When` or `Received` raises `EMockException` at the next use of the mock, and the Dext runner fails the test with `ETestEndCheckFailed` naming the cause before any later error (such as an access violation from the nil the real getter returned).

### Mock Verification

```pascal
// Verify call count
FMock.Received(Times.Once).MethodName(expectedArg);
FMock.Received(Times.Never).MethodName(Arg.Any<T>);
FMock.Received(Times.AtLeast(2)).MethodName(Arg.Any<T>);
FMock.Received(Times.Exactly(3)).MethodName(Arg.Any<T>);

// Access the interface instance. Declare Instance: IUserRepository.
Instance := FMock.Instance;
```

## Fluent Assertions (`Should`)

```pascal
// Equality
Should(Value).Be(Expected);
Should(Value).NotBe(Expected);

// Nil checks
Should(Obj).BeNil;
Should(Obj).NotBeNil;

// String assertions
Should(Name).StartWith('John');
Should(Name).EndWith('Doe');
Should(Name).Contain('oh');
Should(Name).StartWith('John').AndAlso.EndWith('Doe');

// Numeric comparisons
Should(Count).BeGreaterThan(0);
Should(Count).BeLessThan(100);
Should(Count).BeGreaterOrEqualTo(1);   // Integer, Int64 and Double
Should(Total).BeLessOrEqualTo(Limit);

// Collections
Should(List).Contain(Item);
Should(List).NotContain(Item);
Should(List).ContainOnly(Item1, Item2);
Should(List).HaveCount(5);
Should(List).BeEmpty;
Should(List).NotBeEmpty;
Should(List).BeOrdered;

// Objects
Should(Obj).BeOfType<TUser>;
Should(Obj).BeAssignableTo<IPerson>;
Should(Obj1).BeEquivalentTo(Obj2);
Should(User).HaveProperty('Name').WithValue('Alice');

// Dates. Be compares to the millisecond. ShouldDate is the named alternative.
Should(DueDate).Be(Agreed);
Should(IssuedAt).BeBefore(DueDate);

// Smart Property ids: Prop<TGUID> and Prop<TUUID> go straight into Should.
Should(Invoice.Id).NotBeEmpty;
Should(Second.Id).NotBe(First.Id.Value);

// Exceptions
Should.Raise<EArgumentException>(procedure begin Svc.BadCall end);
Should.RaiseAny(procedure begin Svc.BadCall end);
Should.NotRaise(procedure begin Svc.ValidCall end);

// Smart assertions (strongly typed, with Prototype)
var
  UserShape: TUser;
begin
  UserShape := Prototype.Entity<TUser>;
  Should(User).HaveValue(UserShape.Name, 'Alice');
  Should(User).HaveValue(UserShape.Age, 30);
  // Enum Smart Property: the type argument is required here and in Should.Enum<T>
  Should(User).HaveValue<TUserStatus>(UserShape.Status, usActive);
  Users.Should.AllMatch(UserShape.Age > 0);
end;
```

## `Assert`

Dext has no classic `Assert.AreEqual` / `Assert.IsTrue` (those are DUnitX;
DUnit uses `CheckEquals`). Write every comparison with `Should(...)`. The
`Assert` record has only:

```pascal
Assert.Fail('reason');                        // fail now
Assert.Multiple(procedure begin ... end);     // report every failure of the block
Assert.WillRaise(Action, EMyError, 'part');   // same as Should(Action).Throw
```

## Testing Entities with Child Collections

Entities use `OwnsObjects = False` for ORM compatibility. In unit tests (without DbContext), you must free child objects manually:

```pascal
procedure TOrderTests.Should_CalculateTotal;
var
  Order: TOrder;
  Item: TOrderItem;
begin
  Order := TOrder.Create;
  Item := TOrderItem.Create;
  try
    Item.Price := 25.00;
    Item.Quantity := 2;
    Order.Items.Add(Item);

    Order.CalculateTotal;

    Should(Order.Total).Be(50.00);
  finally
    Order.Free; // Frees Order + list, but NOT Item (OwnsObjects=False)
    Item.Free;  // REQUIRED: free child manually
  end;
end;
```

## Parametrised Tests

```pascal
[Test]
[TestCase(0, 0, 0)]
[TestCase(1, 2, 3)]
[TestCase(10, -5, 5)]
procedure Should_Add(A, B, Expected: Integer);  // [TestCase] alone also makes a test
var
  Calc: TCalculator;
begin
  Calc := TCalculator.Create;
  try
    Should(Calc.Add(A, B)).Be(Expected);
  finally
    Calc.Free;
  end;
end;
```

`[TestCaseSource('Name')]` (or `(TSourceType, 'Name')` for a source on another class) takes a public `class function` without parameters returning `TArray<TArray<TValue>>`. A wrong name, visibility or return type, or a source with no cases, fails the test with a message.

### Generated cases: `[Values]`, `[Range]`, `[Random]`, `[RandomText]`, `[RandomDate]`

Put the values on the parameters and the runner generates every combination
(the last parameter varies fastest). Each case is named after its values,
e.g. `Discount_Is_Accepted(1250, 5)`.

```pascal
[Test]
procedure Discount_Is_Accepted(
  [Values(1250, 5000)] Amount: Integer;
  [Range(0, 15, 5)] Percent: Integer);   // 2 x 4 = 8 cases
```

- `[Values(...)]`: up to 5 integers, 4 strings, 2 booleans, 2 or 3 doubles. Values are converted to the parameter type (`[Values(1, 2)]` works on a `Currency` parameter).
- `[Range(Start, Stop, Step)]`: integers from `Start` to `Stop`.
- `[Random(Min, Max, Count)]`: seeded from the test name, so the same values (and test names) come back in every run. Do not expect new values per run.
- `[RandomText(MinLength, MaxLength, Count)]` on a string parameter, `[RandomDate('2026-01-01', '2026-12-31', Count)]` on a `TDateTime` parameter: seeded the same way; dates appear in test names as ISO.
- A failing generated case is shrunk: the runner reruns it toward zero (integers), a shorter prefix (strings) or the first date, and the message ends with `Smallest failing case found: Name(args)` (event field `smallest_case`). Not with `[Timeout]`.
- `[Combinatorial]` on the method is optional.
- Every parameter needs a source; a parameter without one, a value that does not convert, or more than 10,000 combinations fail the test with the reason.
- An `ITestContext` parameter is still injected and needs no values.

### Fixture constructor

The runner creates one fixture instance per class (via `TActivator`) and runs
all its tests on it, so the fixture's parameterless constructor runs once.
Use it only for what is valid for the whole class; per-test state belongs in
`[Setup]`. A constructor that raises fails only that fixture.

### Parallel fixtures

```pascal
[TestFixture] [Parallelizable]            // may run beside other fixtures
TOrderTests = class ... end;

[TestFixture] [Parallelizable('Database')] // never at the same time as another 'Database' fixture
TOrderRepositoryTests = class ... end;

RunTests(TTest.Configure.MaxParallelism(4).RegisterFixtures([...]));  // or -parallel:4
```

- Opt-in: without `MaxParallelism(N)` (N > 1) or without `[Parallelizable]`, fixtures run one at a time, as before. `[NonParallelizable]` forces serial.
- One worker thread per fixture; the tests of a fixture still run one at a time on that thread, with its `[Setup]`/`[TearDown]`.
- Parallel fixtures must not share unguarded state (globals, files, ports, databases): give them the same group or leave them serial.

### DI in tests (`TTestServiceProvider`, `Dext.Testing.DI`)

- Prefer the app's composition root: `Services := TDextServices.New; RegisterX(Services); Provider := TTestServiceProvider.Create(Services); Provider.Replace<IExternal>(Mock); Provider.Build;` then resolve through `Provider.CreateScope` and `TDextServices.GetRequiredServiceObject<T>` / `GetRequiredService<I>`.
- Constructor selection is greedy (most parameters it can satisfy); `[ServiceConstructor]` forces one. `No satisfiable constructor found` means a dependency is not registered.
- Lifetimes: two `CreateScope` calls; `Scoped` = same instance inside a scope, new in another; `Singleton` = same everywhere.
- `Replace` adds the mock even if the interface was not registered; `AddMock`/`AddSingleton`/`AddTransient` build from scratch. Free the provider and clear mock fields in `[TearDown]`.

### Memory leaks per test

- `TTest.Configure.DetectMemoryLeaks` or `-leaks`: a passing test that leaves objects alive after `[TearDown]` fails with `ETestMemoryLeak` and the class names (`TFatura x 1`). Opt-in; off in a parallel run.
- Left out: RTTI objects, RTL default comparers and encodings, Dext metadata caches, everything they point to, and blocks passed to `RegisterExpectedMemoryLeak`. Strings and buffers alone are not reported.
- A cache filled on first use: `IgnoreMemoryLeaksOf([TMyCache])`, warm it up in `[BeforeAll]` (outside the check), or `[IgnoreMemoryLeaks]` on the test or fixture.
- `[Setup]` objects must be freed in `[TearDown]`; a field the test fills and nobody frees is reported.
- Known first-use objects are left out: the JSON node pool (emptied before each count), `TDextServices.DefaultProvider` (the first provider `TDextServices.BuildServiceProvider` builds), the `CancelAfter` timer, the RTL thread pool. Warm up in `[BeforeAll]`: `Prototype.Entity<T>` and the first FireDAC connection.
- Own pool: `TMemoryLeakMonitor.AddPoolCleaner(Proc)`; object kept on purpose: `TMemoryLeakMonitor.AddCacheRoot(Func)`. `[IgnoreMemoryLeaks]` also removes the counting layer for that test (code that swaps the memory manager). `DEXT_LEAKS_DETAIL=1` lists every class.
- Verified on Win32, Win64 and Linux64.

### Stack traces on Linux64

- Captured with `backtrace()` at raise time; named by `llvm-symbolizer` or `addr2line` from DWARF: `[ 3] Unit.TClass.Method (File.pas:28)`. Without a tool: `module + $offset`. `DEXT_SYMBOLIZER=<path>|off`.
- Build tests with debug info and `$O-`; optimization inlines small routines and drops their frames. `Dext.Testing` emits a compile-time hint on Linux when `$O+`.
- Build/run without PAServer: `Scripts/linux/Build-LinuxTests.ps1 -Project X.dpr -Sysroot <tar.gz|folder|docker> [-Run docker|wsl]`; the sysroot comes from `Scripts/linux/make-linux-sysroot.sh` run on any Linux.
- Worker threads are not the main thread: no VCL; `TThread.Synchronize`/`Queue` from a test work (the runner serves them). COM is initialized on each worker.
- Console output comes out one block per fixture; reports (JUnit, JSON, Sonar, TRX) keep the serial order.

## Native DUnitX, DUnit, DUnit2 and TestInsight Integration

### Decoupled DUnit/DUnit2/DUnitX IDE Runner Integration

This configuration enables existing DUnit, DUnit2, or DUnitX test projects to run directly inside the **Dext Test Explorer** in RAD Studio or via the **Dext CLI**, while keeping the project completely decoupled from Dext at runtime (meaning it can still run as a standard standalone VCL/Console test suite when executed normally).

#### 1. Configure Project Options in RAD Studio
1. Open your test project in RAD Studio.
2. Go to **Project > Options** (Shift+Ctrl+F11).
3. Under **Building > Delphi Compiler**, add the relative path to Dext's common sources directory (`\Sources\Common` or your relative equivalent) to the **Search Path**.
4. Under **Conditional defines**, add the compiler directive corresponding to your testing framework:
   - For DUnitX: `DEXT_DUNITX`
   - For DUnit: `DEXT_DUNIT`
   - For DUnit2: `DEXT_DUNIT2`

#### 2. Update your `.dpr` Uses Block
Add the conditional integration units to the project uses block:
```pascal
program MyProject.Tests;

uses
  System.SysUtils,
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
  // Your normal test units below:
  MyTestUnits in 'MyTestUnits.pas';
```

#### 3. Add CommandLine Interceptor in the main block
Add the `TryExecuteFromCommandLine` check at the very beginning of the `begin..end` block. If the project is executed by Dext's background runner, it will capture command-line parameters, run the tests silently, report results to the IDE/CLI, and exit early.
```pascal
begin
  ReportMemoryLeaksOnShutdown := True;

  // Intercept Dext execution calls (runs silently and exits if called via CLI or Test Explorer)
  {$IF (defined(DEXT_DUNITX) or defined(DEXT_DUNIT) or defined(DEXT_DUNIT2))}
  if TTestRunnerRegistry.TryExecuteFromCommandLine then
    Exit;
  {$ENDIF}

  // Your standard framework initialization (VCL GUI or Console runner)
  // ...
end.
```

### Decoupled TestInsight Integration
To run **Dext** test projects (using the Dext framework) and display results inside Stefan Gliener's **TestInsight IDE plugin**:

1. Add the Dext common sources directory (`\Sources\Common`) to your project's search paths.
2. Add the `Dext.Testing.TestInsight` unit to your `.dpr` file's uses clause:
   ```pascal
   uses
     Dext.Testing,
     Dext.Testing.TestInsight, // Registers the TestInsight execution hook
     MyTests in 'MyTests.pas';
   ```
3. When executed from the TestInsight plugin inside the IDE, Dext will automatically detect the `/X` or `/TestInsight` parameters and route all results to TestInsight.

## Running Tests

```bash
dext test                              # Run all tests
dext test --verbose                    # Verbose output
dext test --coverage                   # With code coverage
dext test --delphi=37.0                # Build with that Delphi; fails if it is not installed
dext test --html --output report.html  # HTML report
dext test --coverage --threshold 80    # Fail below 80% line coverage
```

`dext test` builds the test project (Debug, Win32) into `TestOutput`, reads `dext.json` from the current folder (including its `exclude` list) and exits with 1 when the build or a test fails. The coverage threshold belongs to the project or the CI pipeline. With a threshold, a missing coverage report or a measurement with no lines also fails, and the value is shown as `n/a` (never as 100%).

Or via Delphi IDE: Run the test console project directly. The docked runner is the **Dext Test Explorer**.

### Output for agents and CI

Run the suite exe directly with `-no-wait`:

- `-list` prints one `Unit.Class.Test` per line (each case its own line, e.g. `Unit.TFooTests.Sum(1, 10)`) and runs nothing; `-list:file.json` writes a JSON array. Filters apply. Code: `TTest.Configure.ListOnly`, `TTestRunner.ListTests(Filter)`.
- `-test:Unit.Class.Test` runs one test (also `Class.Test` or `Unit.Class`); with the arguments as `-list` prints them (`"Unit.Class.Test(1, 2)"`, quoted) only that case; repeatable. Code: `FilterByTest`.
- `-events:file.ndjson` streams one JSON object per line: `run_start`, `test_start`, `test` (`full_name`, `result` = passed/failed/skipped/timeout/error, `duration_ms`, `message`, `exception`, `stack`; `expected`/`actual` for a failed `Should(...).Be`; `smallest_case`), `run_complete` (`unstable` lists tests that both passed and failed); `run_error` if the run stops. A failed constructor/`[BeforeAll]`/`[AfterAll]` is a `test` event with `stage`. Code: `ExportToEvents`.
- Each run writes its failures to `<exe>.failed.txt` (a failed case with its arguments; deleted when nothing failed); `-rerun-failed` runs only those. Code: `RerunFailed`, `FailedTestsFileName`.
- `-repeat:N` (code: `RepeatEachTest(N)`) runs every test N times to find flaky ones; the summary and `run_complete.unstable` name them.
- Exit codes: 0 passed, 1 a test failed, 2 no test ran (unless `-allow-empty`), 3 the run itself could not finish.

## Dext Test Explorer

Install from source. We are still deciding whether to ship a prebuilt DLL: it is not digitally signed, and a development certificate has a cost. The steps are in `Docs/Book/08-testing/test-explorer.md` (Portuguese: `Docs/Book.pt-br/08-testes/test-explorer.md`).

- Close RAD Studio, build `Apps/TestExplorerExpert/Dext.Testing.Design.ExpertLib.dproj` (Win32, or Win64 for the 64-bit IDE), then run `Installers/DextTestExplorer/Install-DextTestExplorer.ps1 -StudioVersion 37.0`.
- Delphi line coverage needs a detailed MAP and **Collect code coverage**. The tool is Delphi Code Coverage.
- C++ line coverage is **Win64x only** (`bcc64x`). On any other `.cbproj` platform the Explorer hides the coverage checkbox, menu and tab, and the run log says Win32 and classic Win64 do not support code coverage.
- Win64x compiler options that reach `bcc64x -cc1`: `-fprofile-instrument=clang -fcoverage-mapping`. Linker: `-lclang_rt.profile-x86_64`. After the run the Explorer reads LCOV from LLVM 20 `llvm-cov`. RAD Studio does not ship `llvm-cov`. Do not use `-fprofile-instr-generate` on the MSBuild `-cc1` line. Set `DEXT_LLVM_BIN` when LLVM 20 is not under `C:\Program Files\LLVM\bin`; major 18 is rejected. The export ignores only the Google Test / Google Mock library folders (`\googletest\`, `\gtest\`, `\gmock\`), the Windows SDK and the MinGW headers (`LlvmCovIgnoreFilenameRegex`); a project folder named `...-gtest` keeps its sources.
- A failed fixture constructor or `[BeforeAll]` shows each test of that fixture as an error with the stage message.
- Parallel (`-parallel:N` in Custom Command Line Parameters, or `MaxParallelism` in the host): results arrive in completion order; debug without it.
- Console tab filter: All / Errors / Analytics. Coverage % column shows the percentage with one decimal (25,2%), as in the summary line.
- Do not wrap a C++ exe with Delphi Code Coverage. The C++ map has no line table. Do not embed a profiler for classic Win32 or Win64. An integrated profiler is only an idea.
- This is not an Embarcadero feature. Do not describe the C++ expert as finished support.

## Integration Testing — WebApplicationFactory (S66 / S68)

```pascal
uses
  Dext.Testing,
  Dext.Testing.WebApplicationFactory,
  Dext.Web,
  Dext.Web.Results;

var
  Factory: TDextApplicationFactory<TObject>;
  Client: IDextTestHttpClient;
  Response: IDextTestHttpResponse;
begin
  Factory := TDextApplicationFactory<TObject>.Create
    .WithConfigure(
      procedure(App: TWebApplication)
      begin
        App.Builder.MapGet('/api/ping',
          procedure(Ctx: IHttpContext)
          begin
            Results.Ok('pong').Execute(Ctx);
          end);
      end);
  try
    Client := Factory.CreateClient; // in-process, no TCP
    Response := Client.Get('/api/ping');
    Should(Response.StatusCode).Be(200);
  finally
    Factory.Free;
  end;
end;
```

## Integration Testing (PowerShell)

Every Web API should have a PowerShell integration test script (e.g., `Test.MyApi.ps1`):

```powershell
# Always use 127.0.0.1 (not localhost — avoids IPv6/404 issues)
$baseUrl = "http://127.0.0.1:8080"
$headers = @{
  "Accept" = "application/json"
  "Content-Type" = "application/json; charset=utf-8"
}

# Health check
$r = Invoke-RestMethod -Uri "$baseUrl/health" -Headers $headers
if ($r -ne "healthy") { throw "Health check failed" }

# Auth
$body = '{"username":"admin","password":"secret"}' | ConvertFrom-Json
$token = (Invoke-RestMethod -Method POST -Uri "$baseUrl/api/auth/login" -Body ($body | ConvertTo-Json) -Headers $headers).token

# Authenticated request
$authHeaders = $headers + @{ "Authorization" = "Bearer $token" }
$users = Invoke-RestMethod -Uri "$baseUrl/api/users" -Headers $authHeaders
```

Notes:

- Use `127.0.0.1` not `localhost` to avoid IPv6 routing issues
- Set `Accept` and `Content-Type` headers explicitly
- Enums are serialized as strings by default (`"tsOpen"`, not `1`)

## Snapshot Testing

Compare a large result against an approved file instead of writing dozens of `Should.Be` assertions:

```pascal
[Test]
procedure Report_Matches_The_Approved_Snapshot;
var
  Json: string;
begin
  Json := Service.GenerateReportJson(123);
  Should(Json).MatchSnapshot('report-123');
end;
```

- `MatchSnapshot` works on strings, objects and interfaces; objects and interfaces are serialized to JSON first. JSON is compared ignoring formatting and property order; plain text must match exactly.
- Approved files live in `{ExeDir}\Snapshots\<name>.json`. Commit them, and make the build copy the folder next to the `.exe` on CI.
- Nothing is approved silently (as in Verify and Jest on CI): a missing approved file or a different content fails the test and saves `<name>.received.json` for review. A match removes an old `.received.json`.
- To approve: review the `.received.json` and rename it to `<name>.json`, or run once with the environment variable `SNAPSHOT_UPDATE=1`, which writes every compared snapshot. Turn it off afterwards.

## Mock Verification Reference

```pascal
FMock.Received(Times.Once).Method(arg);         // Exactly once
FMock.Received(Times.Never).Method(arg);        // Never
FMock.Received(Times.Exactly(3)).Method(arg);   // Exactly N times
FMock.Received(Times.AtLeast(2)).Method(arg);   // At least N
FMock.Received(Times.AtMost(5)).Method(arg);    // At most N
FMock.DidNotReceive.Delete(Arg.Any<Integer>);   // Alias for Times.Never
FMock.VerifyNoOtherCalls;                        // No other calls were made
```

Interfaces must have `{$M+}` to be mockable:

```pascal
type
  {$M+}
  IMyService = interface
    ['{...}']
    function DoWork: Boolean;
  end;
  {$M-}
```

## Full Assertion Reference

```pascal
// Equality
Value.Should.Be(42);
Value.Should.NotBe(0);
Value.Should.BeGreaterThan(10);
Value.Should.BeLessThan(100);
Value.Should.BeInRange(1, 100);

// Nil / Boolean
Obj.Should.BeNil;
Obj.Should.NotBeNil;
Flag.Should.BeTrue;
Flag.Should.BeFalse;

// String
Text.Should.Contain('ell');
Text.Should.StartWith('He');
Text.Should.EndWith('lo');
Text.Should.Match('^[A-Z]');  // Regex
Text.Should.BeEmpty;
Text.Should.HaveLength(5);

// Collections
List.Should.HaveCount(5);
List.Should.BeEmpty;
List.Should.Contain(Item);
List.Should.ContainOnly(Item1, Item2);
List.Should.BeOrdered;

var
  UserShape: TUser;
begin
  UserShape := Prototype.Entity<TUser>;
  Users.Should.AllMatch(UserShape.Age > 0);
end;

// Objects
Obj.Should.BeOfType<TUser>;
Obj.Should.BeAssignableTo<IPerson>;
Obj.Should.BeEquivalentTo(Other);
User.Should.HaveProperty('Name').WithValue('John');

// Exceptions
Should.Raise<EArgumentException>(procedure begin Svc.Bad end);
Should.NotRaise(procedure begin Svc.Safe end);

// Soft assertions (collect all failures)
Assert.Multiple(procedure
  begin
    User.Name.Should.Be('John');
    User.Age.Should.BeGreaterThan(18);
  end);
```

## Common Mistakes

| Wrong | Correct |
|-------|---------|
| `uses Dext.Testing` only for mocks | Also add `uses Dext.Mocks` |
| `Mock<T>.Free` | Not needed — Mock is a record |
| `.RegisterFixtures([...])` without `.Verbose` | Always include `.Verbose` |
| Not freeing child entities in tests | `Item.Free` after `Order.Free` |
| `Should(Obj).Equal(...)` | `Should(Obj).Be(...)` |
| Expecting the first `MatchSnapshot` run to pass | It fails and saves `<name>.received.json`; approve it by renaming or with `SNAPSHOT_UPDATE=1` |
| `Should(...).Throw<Exception>` | Name the exception the code defines: `Throw<EInvariantViolation>` |
| A coverage gate that passes with no report | `--threshold` fails when there is no data (`n/a`) |

