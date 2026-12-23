# 8. Testing

Dext includes a powerful testing framework inspired by NUnit/xUnit, with mocking, fluent assertions, and built-in test runners.

## Chapters

1. [Mocking](mocking.md) - `Mock<T>` for interfaces
2. [Assertions](assertions.md) - Fluent `Should()` syntax
3. [Snapshots](snapshots.md) - JSON snapshot testing
4. [Non-Dext projects](non-dext-projects.md) - DUnit / DUnitX / DUnit2 in Explorer without rewrite
5. [Test Explorer](test-explorer.md) - Build the DLL, install, DUnit, Google Test, and Win64x-only coverage
6. [Testcontainers-like](test-containers.md) - Memory runtime + Postgres/Redis/MinIO/Mongo presets

## Test Project Structure (.dpr)

Create a separate Console Application project for tests:

```pascal
program MyProject.Tests;

{$APPTYPE CONSOLE}

uses
  Dext.MM,             // Optional: FastMM5 wrapper
  Dext.Utils,          // SetConsoleCharSet, ConsolePause
  System.SysUtils,
  Dext.Testing,        // Main test facade (Assert, TTest, Should)
  MyTests in 'MyTests.pas';

begin
  try
    // New Simplified Fluent Runner
    RunTests(ConfigureTests
      .Verbose             // Detailed output
      // .UseTestInsight   // Optional: Force TestInsight even if not in IDE
      // .UseDashboard     // Optional: Start Web Dashboard
      .RegisterFixtures([
        TDiscountServiceTests,
        TUserServiceTests
      ])
    );
  except
    on E: Exception do
      Writeln('FATAL ERROR: ', E.ClassName, ': ', E.Message);
  end;
end.
```

## Writing Tests (Attributes)

```pascal
uses
  Dext.Testing; // Single facade

type
  [TestFixture]
  TDiscountServiceTests = class
  public
    [Setup]
    procedure Setup;

    [TearDown]
    procedure TearDown;

    [Test]
    procedure Should_Give_No_Discount_For_Standard_User;

    [Test]
    [TestCase(100.0, False, '', 0.0)]
    [TestCase(100.0, True, '', 10.0)]
    [TestCase(200.0, False, 'BLACKFRIDAY', 30.0)]
    procedure Should_Calculate_Discount_Rules(const Subtotal: Double; const IsVip: Boolean; const Coupon: string; const ExpectedDiscount: Double);
  end;
```

`[TestCase]` and `[TestCaseSource]` make a test by themselves; `[Test]` next to
them is optional. `[TestCaseSource('Name')]` takes a public `class function`
without parameters that returns `TArray<TArray<TValue>>`, on the fixture or on
the class given as the first argument (`[TestCaseSource(TSource, 'Name')]`). If the name, the visibility or the return
type is wrong, or the source returns no cases, the test fails with a message
that says which; it is never left out of the run.

### Generated cases

When the question is a combination of values rather than a table of rows, put
`[Values]`, `[Range]` or `[Random]` on the parameters. The runner generates
every combination and names each case after its values:

```pascal
[Test]
procedure Discount_Is_Accepted(
  [Values(1250, 5000)] Amount: Integer;
  [Range(0, 15, 5)] Percent: Integer);   // 8 cases: (1250, 0) ... (5000, 15)
```

`[Random(Min, Max, Count)]` is seeded from the test name, so the same values
come back in every run. `[RandomText(MinLength, MaxLength, Count)]` does the same
for a string parameter (letters, digits, spaces, accented letters, quotes and
separators), and `[RandomDate('2026-01-01', '2026-12-31', Count)]` for a
`TDateTime` parameter; a date goes into the test name in ISO format.
`[Combinatorial]` is optional.

When a generated case fails, the runner looks for a smaller case that also
fails: an integer toward zero (or the nearest bound), a string toward a
shorter prefix, a date toward the first one. The message ends with
`Smallest failing case found: Discount_Is_Accepted(100, 0)`, and the `test`
event carries it as `smallest_case`. Each attempt runs `[Setup]`, the test and
`[TearDown]`; a test with `[Timeout]` is not shrunk.

> [!NOTE]
> The runner creates one instance per fixture class and runs all its tests on
> it. The fixture's own parameterless constructor runs once; per-test state
> belongs in `[Setup]`. A constructor that raises fails only that fixture.

### Parallel fixtures

Mark a fixture `[Parallelizable]` and allow more than one at a time with
`TTest.Configure.MaxParallelism(4)` (or `-parallel:4`). Each fixture runs on a
worker thread; its own tests still run one at a time. Fixtures that share a
resource take the same group, `[Parallelizable('Database')]`, and never
overlap. Without the attribute a fixture runs alone, as before. Reports keep
the order of a serial run. Mocks are safe in parallel fixtures: each thread
keeps its own `Arg` matchers, and the `Setup` or `Received` that consumes them
runs on the same thread.

### Memory leaks per test

`TTest.Configure.DetectMemoryLeaks` (or `-leaks`) fails a test that passes but
leaves objects alive after `[TearDown]`. The message names their classes:
`Memory leak: 1 object(s) created by the test were not freed after [TearDown]:
TFatura x 1`. A thin layer over the memory manager in use (the RTL one, FastMM5
or mimalloc) records the blocks allocated between `[Setup]` and `[TearDown]`; it
has no dependency and no allocation stack.

A cache filled on first use is not a leak: RTTI objects, the RTL default
comparers and encodings, and Dext's metadata caches are left out, with every
block they point to. For your own cache, `IgnoreMemoryLeaksOf([TMyCache])`. A
cache whose container existed before the test is not visible that way; warm it
up in `[BeforeAll]`, which runs outside the check, or mark the test or fixture
`[IgnoreMemoryLeaks]`. A block the code registers with
`RegisterExpectedMemoryLeak` is left out too. Strings and buffers alone are not
reported: a leaked string hangs on a leaked object, and the object is reported.

Dext's own first-use objects are known to the check: the JSON node pool is
emptied before each count, the first provider `TDextServices.BuildServiceProvider`
keeps as `TDextServices.DefaultProvider` is left out with what it reaches, and so
are the `CancelAfter` timer thread and the RTL thread pool behind `TTask`. Two
more are yours to warm up in `[BeforeAll]`: `Prototype.Entity<T>`, which keeps one
prototype per class, and the FireDAC driver of the first connection. A pool of
your own: `TMemoryLeakMonitor.AddPoolCleaner` (emptied before each count); an
object the process keeps on purpose: `TMemoryLeakMonitor.AddCacheRoot`.
`[IgnoreMemoryLeaks]` also takes the counting layer out of the memory manager
chain for that test, for code that installs a manager of its own. With
`DEXT_LEAKS_DETAIL=1` the message names every class, not the first six.

The check is off in a parallel run, where one test's blocks would mix with the
others'. Verified on Win32, Win64 and Linux64.

### Stack traces on Linux

On Linux64 the failure shows the same frames as on Windows,
`[ 3] Billing.TInvoice.Settle (Billing.pas:28)`. The stack is captured with
`backtrace()` when the exception is raised, and `llvm-symbolizer` or `addr2line`
(binutils) reads the DWARF debug information to name each frame. Build the test
project with debug information and without optimization (Debug, `$O-`): an
optimized build folds small routines into their callers, and their frames
disappear; `Dext.Testing` emits a compile-time hint on Linux when `$O+` is on.
`Scripts/linux/Build-LinuxTests.ps1` builds a test project for Linux64 without
PAServer and can run it in Docker or WSL (see `Scripts/linux/README.md`).
Without either tool a frame shows as `module + $offset`.
`DEXT_SYMBOLIZER` names the tool, or turns symbolization off with `off`. Unit
names come from the demangled symbols, so `Dext.Testing.Runner` keeps its case
but `System.SysUtils` shows as `System.Sysutils`.

### Dependency injection in tests

`TTestServiceProvider` (`Dext.Testing.DI`) is a container for tests. Start
from the registration the application uses, swap only the external boundary,
and resolve the service the way the application does:

```pascal
Services := TDextServices.New;
RegisterBilling(Services);                    // the app's composition root
Provider := TTestServiceProvider.Create(Services);
Provider.Replace<IPaymentGateway>(GatewayMock);
Provider.Build;
Scope := Provider.CreateScope;
Service := TDextServices.GetRequiredServiceObject<TBillingService>(Scope.ServiceProvider);
```

The container picks the constructor with the most parameters it can satisfy,
so the test exercises the graph the application builds. When none can be
satisfied, resolving fails with `No satisfiable constructor found`, so a
dependency missing from the registration breaks the test instead of arriving
as `nil`. Two scopes check the
lifetimes: a `Scoped` service is one instance per scope, a `Singleton` one
instance for all. `AddMock`, `AddSingleton` and `AddTransient` build a container
from scratch instead. A mock kept in a fixture field must be cleared in
`[TearDown]`, or the leak check reports it.

## Quick Start

```pascal
uses
  Dext.Testing,   // Facade: Assert, Should, TTest
  Dext.Mocks;     // Mock<T> - generic record, NOT in facade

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
  User.Name := 'John';
  FMockRepo.Setup.Returns(User).When.FindById(Arg.Any<Integer>);

  // Act
  var Result := FService.GetById(1);

  // Assert
  Should(Result).NotBeNil;
  Should(Result.Name).Be('John');

  // Verify
  FMockRepo.Received(Times.Once).FindById(1);
end;
```

> [!IMPORTANT]
> `Mock<T>` is a **generic Record** — it lives in `Dext.Mocks` (NOT in the `Dext.Testing` facade) and does **NOT** need `.Free`.

## Fluent Assertions

```pascal
// Simple values
Should(Total).Be(100);
Should(Name).StartWith('John').AndAlso.EndWith('Doe');

// Collections
Should(List).Contain(Item);
Should(List).HaveCount(5);

// Exceptions
Should(procedure begin Calc.DivByZero end).Throw<EInvalidOp>;

// Smart Assertions (Strongly Typed)
var u := Prototype.Entity<TUser>; // Ghost entity for metadata
Should(User).HaveValue(u.Name, 'Alice');

// Enums: with a Smart Property (Prop<TUserStatus>), pass the enum type explicitly
Should.Enum<TUserStatus>(User.Status).Be(usActive);
Should(User).HaveValue<TUserStatus>(u.Status, usActive);
```

## Unit Testing Entities (Memory Warning)

When testing entities with `OwnsObjects=False` child collections (required for ORM compatibility), **you must manually free child items** in your test's `finally` block:

```pascal
var Order := TOrder.Create;
var Item := TOrderItem.Create;  // Created manually
try
  Order.Items.Add(Item);
  Order.CalculateTotal;
  // Assert...
finally
  Order.Free; // Frees Order and the List (but NOT the Item)
  Item.Free;  // REQUIRED: Free child manually
end;
```

**Why?** Entities use `OwnsObjects = False` to avoid Double Free when tracked by a DbContext. In unit tests (without DbContext), this means child objects must be freed manually.

## Integration Testing (PowerShell Scripts)

Every Web API must have a PowerShell integration test script (e.g., `Test.MyProject.ps1`) in the project root.

### Recommended Structure

1. Configuration (BaseURL, UTF-8 encoding)
2. Health Check (validate server is online)
3. Auth / Token Generation
4. Use case tests (CRUD, Business Flows)
5. Result validation (HTTP codes, JSON content)

### Tips

- **IPv6/404 Errors**: Always use `$baseUrl = "http://127.0.0.1:9000"` instead of `localhost`
- **Headers**: Set `Accept: application/json` and `Content-Type: application/json; charset=utf-8` explicitly
- **Enum values**: By default, Dext serializes enums as strings (`"tsOpen"` not `1`)
- **JWT testing**: If the API uses JWT, include a `New-JwtToken` function in the script

## IDE Integration (Dext Test Explorer)

Dext includes native high-level support for the **Dext Test Explorer**, a full-featured RAD Studio Delphi IDE Expert (plugin). It offers a rich, interactive visual interface to discover, run, and inspect tests directly from your development environment.

### Test Explorer Features:
*   **Automatic Discovery**: Dynamically maps all RTTI fixtures and test cases directly from the `.dproj` project file.
*   **Grouping Modes**: Group tests logically by structure (`Group by Code Structure`) or execution results (`Group by Test Status`).
*   **Flexible Layouts**: Supports tabbed views (`Tabbed Layout`) or split layouts (`Split Bottom/Right Layout`).
*   **Test Inspector**: Displays detailed error details, stack traces, precise duration, and source code location. Double-clicking a test navigates directly to the line of code in the IDE editor.
*   **Visual Reports**: Visual menu `...` to instantly export results to **JUnit XML**, **XUnit XML**, **JSON**, **SonarQube XML**, or **HTML Report**.

## Native DUnitX, DUnit and DUnit2 Integration

If your project already uses **DUnitX**, **DUnit** (classic) or **DUnit2** and you want to view and execute your tests directly in the **Dext Test Explorer**, you can enable native decoupled integration in a few steps:

### How to configure your test project:

1. **Add Files to search path**: Make sure the Dext common sources directory (`\Sources\Common`) is present in your project's search paths.
2. **Define Compiler Directive**: Add the compiler directive corresponding to your framework in your project options (or in your `Dext.inc` file):
   * For DUnitX: `DEXT_DUNITX`
   * For DUnit: `DEXT_DUNIT`
   * For DUnit2: `DEXT_DUNIT2`
3. **Update Uses Clause**: In your project's `.dpr` file, add the following units:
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
4. **Trigger CommandLine Interceptor**: In the main block (`begin ... end.`) of your `.dpr` file, before running the default runner, invoke the command line check:
   ```pascal
   begin
     ReportMemoryLeaksOnShutdown := True;
     // ... other initializations ...

   {$IF (defined(DEXT_DUNITX) or defined(DEXT_DUNIT) or defined(DEXT_DUNIT2))}
     if TTestRunnerRegistry.TryExecuteFromCommandLine then
       Exit;
   {$ENDIF}

     // Default DUnitX, DUnit or DUnit2 runner code (Console or GUI)
     // ...
   end.
   ```

This approach allows the **Dext Test Explorer** and the **Dext CLI** to run your tests by passing background communication parameters in a completely decoupled way, free of heavy dependencies in the IDE.

---

## Alternative Integration (TestInsight)

Dext also retains backward compatibility with the classic **TestInsight** plugin by Stefan Gliener to run tests written in Dext.

### How to Enable TestInsight:
1. Install [TestInsight](https://github.com/stefangliener/TestInsight).
2. Add the unit `Dext.Testing.TestInsight` to the `uses` clause in your `.dpr` file.
3. The framework will automatically detect runs triggered via TestInsight.

---

## Code Coverage

Dext features support for code coverage analysis integrated with the community open-source tool **Delphi Code Coverage** (https://github.com/DelphiCodeCoverage/DelphiCodeCoverage). The `dext.exe` CLI utility automates the entire setup, download of the latest release from the official repository if missing, test run orchestration, and report consolidation.

### How to Run:
Code coverage is executed via the Dext CLI:
```bash
dext test --coverage
```
This generates unified reports in formats compatible with major DevSecOps quality tools (such as SonarQube) and visual static reports (HTML).

> [!TIP]
> **IDE Integration**: Building the DLL, installing it, the DUnit and Google Test projects, and Win64x-only line coverage are in [Test Explorer](test-explorer.md). The CLI engine (`dext test --coverage`) is **Stable**.

---

## Command Line Runner

Usage: `MyTestProject.exe [parameters]`

| Parameter | Alias | Description |
| :--- | :--- | :--- |
| `-verbose` | `-v` | Detailed console output |
| `-log` | | Creates a UTF-8 log file (`.log`) |
| `-dashboard`| `-d` | Starts the local Web Dashboard (Dext.Sidecar) |
| `-testinsight`| `-x` | Enables TestInsight communication |
| `-parallel:N` | | Runs up to N `[Parallelizable]` fixtures at the same time |
| `-list` | | Prints the tests the run would execute, one `Unit.Class.Test` per line, and runs none |
| `-list:file.json` | | Writes the same list as a JSON array |
| `-test:Name` | | Runs only this test (`Unit.Class.Test`, `Class.Test` or `Unit.Class`); with the arguments, as `-list` prints them (`"Unit.Class.Test(1, 2)"`), only that case; repeatable |
| `-events:file.ndjson` | | Writes one JSON object per line as the run goes |
| `-rerun-failed` | | Runs only the tests that failed in the last run |
| `-allow-empty` | | A run that executes no test ends with 0 instead of 2 |
| `-leaks` | | Fails a test that leaves objects alive after `[TearDown]` |
| `-repeat:N` | | Runs every test N times in a row and lists the ones that both passed and failed |

### Output for agents and CI

`-list` answers "what would run" without running anything: filters apply as in a
run, and each `[TestCase]` or generated case is a line of its own, such as
`Testes.Fatura.TFaturaTests.Soma(1, 10)`. In code: `TTest.Configure.ListOnly` or
`TTestRunner.ListTests(Filter)`.

`-events:file.ndjson` writes the run as it happens, one JSON object per line:
`run_start` (`total`), `test_start`, `test` (`full_name`, `result` as `passed`,
`failed`, `skipped`, `timeout` or `error`, `duration_ms`, `message`, `exception`,
`stack`, `categories`; `expected` and `actual` when a `Should(...).Be(...)`
comparison failed; `smallest_case` for a shrunk generated case), and
`run_complete` (`total`, `passed`, `failed`, `skipped`, `duration_ms`,
`succeeded`, and `unstable` when a test both passed and failed). The JSON report
(`-json:`) carries `expected` and `actual` too. A fixture stage that failed (constructor,
`[BeforeAll]`, `[AfterAll]`) arrives as a `test` event with `stage`. If the run
itself stops, the last line is `run_error`. Each line reaches the file before the
next test starts, so another process can follow it. In code:
`TTest.Configure.ExportToEvents(FileName)`.

Each run records its failures in `<exe>.failed.txt`, next to the executable, and
deletes the file when nothing failed; a failed case is recorded with its arguments. `-rerun-failed` runs only those tests (and only the failed cases); with
nothing recorded it runs nothing and ends with 0. When a test fails, the summary
ends with the command to rerun the failures. The file reflects the last run only,
including a partial run made with `-test:` or a filter.

`-repeat:N` (in code, `TTest.Configure.RepeatEachTest(N)`) runs every test N
times in a row, each run counted as a test of its own. A test that both passed and
failed is listed at the end of the summary as unstable, and in `run_complete` as
`unstable`: a flaky test found before it reaches the pipeline.

Exit codes:

| Code | Meaning |
| :--- | :--- |
| 0 | Every test that ran passed (also `-list` and an empty `-rerun-failed`) |
| 1 | At least one test failed |
| 2 | No test ran, and `-allow-empty` was not given |
| 3 | The run itself could not finish (an exception outside the tests) |

### Dext CLI

```bash
dext test
dext test --coverage
dext test --html --output TestReport.html
```

---

[← Real-Time](../07-real-time/README.md) | [Next: Mocking →](mocking.md)
