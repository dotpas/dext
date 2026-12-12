{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2025 Cesar Romero & Dext Contributors             }
{                                                                           }
{           Licensed under the Apache License, Version 2.0 (the "License"); }
{           you may not use this file except in compliance with the License.}
{           You may obtain a copy of the License at                         }
{                                                                           }
{               http://www.apache.org/licenses/LICENSE-2.0                  }
{                                                                           }
{           Unless required by applicable law or agreed to in writing,      }
{           software distributed under the License is distributed on an     }
{           "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND,    }
{           either express or implied. See the License for the specific     }
{           language governing permissions and limitations under the        }
{           License.                                                        }
{                                                                           }
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-01-04                                                      }
{                                                                           }
{  Dext.Testing.Attributes - Attribute-Based Test Framework                 }
{                                                                           }
{  Provides MSTest/xUnit/NUnit-inspired attributes for defining tests       }
{  without requiring base class inheritance.                                }
{                                                                           }
{  Features:                                                                }
{    - [TestFixture] marks any class as a test container                    }
{    - [Test] marks methods as executable tests                             }
{    - [Setup]/[TearDown] for per-test lifecycle                            }
{    - [BeforeAll]/[AfterAll] for per-class lifecycle                       }
{    - [TestCase] for inline parameterized tests                            }
{    - [TestCaseSource] for external data providers                         }
{    - [Ignore] for skipping tests                                          }
{    - [Category] for grouping and filtering tests                          }
{                                                                           }
{***************************************************************************}

unit Dext.Testing.Attributes;

interface

uses
  System.SysUtils,
  System.Rtti,
  System.TypInfo;

type
  // =========================================================================
  // Test Container Attributes
  // =========================================================================

  /// <summary>
  ///   Marks a class as a test fixture (test container).
  ///   Classes with this attribute will be discovered by the test runner.
  /// </summary>
  TestFixtureAttribute = class(TCustomAttribute)
  private
    FDescription: string;
  public
    constructor Create; overload;
    constructor Create(const ADescription: string); overload;
    property Description: string read FDescription;
  end;

  FixtureAttribute = TestFixtureAttribute;

  /// <summary>
  ///   Alias for TestFixture (MSTest naming convention).
  /// </summary>
  TestClassAttribute = class(TestFixtureAttribute);

  // =========================================================================
  // Test Method Attributes
  // =========================================================================

  /// <summary>
  ///   Marks a method as an executable test.
  /// </summary>
  TestAttribute = class(TCustomAttribute)
  private
    FDescription: string;
  public
    constructor Create; overload;
    constructor Create(const ADescription: string); overload;
    property Description: string read FDescription;
  end;

  /// <summary>
  ///   Alias for Test (xUnit naming convention).
  /// </summary>
  FactAttribute = class(TestAttribute);

  // =========================================================================
  // Lifecycle Attributes
  // =========================================================================

  /// <summary>
  ///   Method runs before EACH test in the fixture.
  /// </summary>
  SetupAttribute = class(TCustomAttribute);

  /// <summary>
  ///   Method runs after EACH test in the fixture.
  /// </summary>
  TearDownAttribute = class(TCustomAttribute);

  /// <summary>
  ///   Method runs ONCE before all tests in the fixture.
  ///   Must be a class method (static).
  /// </summary>
  BeforeAllAttribute = class(TCustomAttribute);

  /// <summary>
  ///   Alias for BeforeAll (MSTest naming convention).
  /// </summary>
  ClassInitializeAttribute = class(BeforeAllAttribute);

  /// <summary>
  ///   Method runs ONCE after all tests in the fixture.
  ///   Must be a class method (static).
  /// </summary>
  AfterAllAttribute = class(TCustomAttribute);

  /// <summary>
  ///   Alias for AfterAll (MSTest naming convention).
  /// </summary>
  ClassCleanupAttribute = class(AfterAllAttribute);

  /// <summary>
  ///   Method runs ONCE before ALL fixtures in the assembly.
  ///   Must be a class method (static) in any [TestFixture] class.
  ///   Only one method per assembly should have this attribute.
  /// </summary>
  /// <example>
  ///   [TestFixture]
  ///   TGlobalSetup = class
  ///   public
  ///     [AssemblyInitialize]
  ///     class procedure GlobalSetup;
  ///   end;
  /// </example>
  AssemblyInitializeAttribute = class(TCustomAttribute);

  /// <summary>
  ///   Alias for AssemblyInitialize (NUnit naming convention).
  /// </summary>
  OneTimeSetUpAttribute = class(AssemblyInitializeAttribute);

  /// <summary>
  ///   Method runs ONCE after ALL fixtures in the assembly complete.
  ///   Must be a class method (static) in any [TestFixture] class.
  ///   Only one method per assembly should have this attribute.
  /// </summary>
  AssemblyCleanupAttribute = class(TCustomAttribute);

  /// <summary>
  ///   Alias for AssemblyCleanup (NUnit naming convention).
  /// </summary>
  OneTimeTearDownAttribute = class(AssemblyCleanupAttribute);

  // =========================================================================
  // Data-Driven Testing Attributes
  // =========================================================================

  /// <summary>
  ///   Provides inline test data for parameterized tests.
  ///   Multiple [TestCase] attributes can be applied to the same method.
  /// </summary>
  /// <example>
  ///   [TestCase(1, 2, 3)]      // Add(1, 2) should equal 3
  ///   [TestCase(0, 0, 0)]      // Add(0, 0) should equal 0
  ///   [TestCase(-1, 1, 0)]     // Add(-1, 1) should equal 0
  ///   procedure TestAdd(A, B, Expected: Integer);
  /// </example>
  TestCaseAttribute = class(TCustomAttribute)
  private
    FValues: TArray<TValue>;
    FDisplayName: string;
  public
    constructor Create(const AValues: array of const); overload;
    constructor Create(const ADisplayName: string; const AValues: array of const); overload;
    // Overloads for common types (1-6 parameters)
    constructor Create(V1: Integer); overload;
    constructor Create(V1, V2: Integer); overload;
    constructor Create(V1, V2, V3: Integer); overload;
    constructor Create(V1, V2, V3, V4: Integer); overload;
    constructor Create(V1, V2, V3, V4, V5: Integer); overload;
    constructor Create(V1, V2, V3, V4, V5, V6: Integer); overload;
    constructor Create(const V1: string); overload;
    constructor Create(const V1, V2: string); overload;
    constructor Create(const V1, V2, V3: string); overload;
    constructor Create(V1: Boolean); overload;
    constructor Create(V1, V2: Boolean); overload;
    constructor Create(V1: Double); overload;
    constructor Create(V1, V2: Double); overload;
    constructor Create(V1, V2, V3: Double); overload;
    property Values: TArray<TValue> read FValues;
    property DisplayName: string read FDisplayName;
  end;

  /// <summary>
  ///   Specifies a method or class that provides test case data.
  /// </summary>
  /// <example>
  ///   [TestCaseSource('GetTestData')]
  ///   procedure TestWithDynamicData(Value: Integer; Expected: string);
  ///
  ///   class function GetTestData: TArray<TArray<TValue>>; static;
  /// </example>
  TestCaseSourceAttribute = class(TCustomAttribute)
  private
    FSourceMethodName: string;
    FSourceType: TClass;
  public
    constructor Create(const AMethodName: string); overload;
    constructor Create(ASourceType: TClass; const AMethodName: string); overload;
    property SourceMethodName: string read FSourceMethodName;
    property SourceType: TClass read FSourceType;
  end;

  // =========================================================================
  // Execution Control Attributes
  // =========================================================================

  /// <summary>
  ///   Marks a test to be skipped with an optional reason.
  /// </summary>
  IgnoreAttribute = class(TCustomAttribute)
  private
    FReason: string;
  public
    constructor Create; overload;
    constructor Create(const AReason: string); overload;
    property Reason: string read FReason;
  end;

  /// <summary>
  ///   Alias for Ignore (xUnit naming convention).
  /// </summary>
  SkipAttribute = class(IgnoreAttribute);

  /// <summary>
  ///   Sets a timeout for test execution in milliseconds.
  ///   The test fails if it exceeds this limit.
  /// </summary>
  TimeoutAttribute = class(TCustomAttribute)
  private
    FMilliseconds: Integer;
  public
    constructor Create(AMilliseconds: Integer);
    property Milliseconds: Integer read FMilliseconds;
  end;

  /// <summary>
  ///   Runs the test multiple times (useful for detecting flaky tests).
  /// </summary>
  RepeatAttribute = class(TCustomAttribute)
  private
    FCount: Integer;
  public
    constructor Create(ACount: Integer);
    property Count: Integer read FCount;
  end;

  /// <summary>
  ///   Alias for Repeat. Repeat is a Pascal reserved word, so the
  ///   .NET spelling needs an ampersand. RepeatTest is the name you
  ///   write in Delphi, and it is the same attribute. DUnitX already
  ///   calls it RepeatTest.
  /// </summary>
  RepeatTestAttribute = class(RepeatAttribute);

  /// <summary>
  ///   Sets a maximum expected execution time.
  ///   Test passes but emits a warning if exceeded.
  /// </summary>
  MaxTimeAttribute = class(TCustomAttribute)
  private
    FMilliseconds: Integer;
  public
    constructor Create(AMilliseconds: Integer);
    property Milliseconds: Integer read FMilliseconds;
  end;

  /// <summary>
  ///   Test is only run when explicitly requested, not in "Run All".
  /// </summary>
  ExplicitAttribute = class(TCustomAttribute)
  private
    FReason: string;
  public
    constructor Create; overload;
    constructor Create(const AReason: string); overload;
    property Reason: string read FReason;
  end;

  // =========================================================================
  // Categorization Attributes
  // =========================================================================

  /// <summary>
  ///   Assigns a category/tag to tests for filtering.
  /// </summary>
  /// <example>
  ///   [Category('Integration')]
  ///   [Category('Database')]
  ///   procedure TestDatabaseConnection;
  /// </example>
  CategoryAttribute = class(TCustomAttribute)
  private
    FName: string;
  public
    constructor Create(const AName: string);
    property Name: string read FName;
  end;

  /// <summary>
  ///   Alias for Category (xUnit naming convention).
  /// </summary>
  TraitAttribute = class(TCustomAttribute)
  private
    FName: string;
    FValue: string;
  public
    constructor Create(const AName, AValue: string);
    property Name: string read FName;
    property Value: string read FValue;
  end;

  /// <summary>
  ///   Adds a rich description for test reports.
  /// </summary>
  DescriptionAttribute = class(TCustomAttribute)
  private
    FText: string;
  public
    constructor Create(const AText: string);
    property Text: string read FText;
  end;

  /// <summary>
  ///   Sets test execution priority (lower = runs first).
  /// </summary>
  PriorityAttribute = class(TCustomAttribute)
  private
    FPriority: Integer;
  public
    constructor Create(APriority: Integer);
    property Priority: Integer read FPriority;
  end;

  /// <summary>
  ///   The fixture may run at the same time as other [Parallelizable]
  ///   fixtures, on a worker thread, when the run allows more than one
  ///   (TTest.Configure.MaxParallelism(N) or -parallel:N). Its own tests still
  ///   run one at a time, on one thread. Fixtures that share a resource (a
  ///   database, a port, a file) take the same group name: two fixtures of
  ///   the same group never run at the same time.
  /// </summary>
  ParallelizableAttribute = class(TCustomAttribute)
  private
    FGroup: string;
  public
    constructor Create; overload;
    constructor Create(const AGroup: string); overload;
    property Group: string read FGroup;
  end;

  /// <summary>
  ///   The fixture always runs alone, before the parallel ones. This is the
  ///   default for a fixture without [Parallelizable]; the attribute makes it
  ///   explicit and wins over [Parallelizable].
  /// </summary>
  NonParallelizableAttribute = class(TCustomAttribute);

  /// <summary>
  ///   On a test or a fixture: the memory leak check of the run
  ///   (TTest.Configure.DetectMemoryLeaks or -leaks) does not apply. For code
  ///   that keeps memory on purpose, such as a cache filled on first use.
  ///   [IgnoreMemoryLeaks(False)] keeps the check, as in DUnitX.
  /// </summary>
  IgnoreMemoryLeaksAttribute = class(TCustomAttribute)
  private
    FIgnore: Boolean;
  public
    constructor Create(AIgnore: Boolean = True);
    property Ignore: Boolean read FIgnore;
  end;

  /// <summary>
  ///   Limits test execution to specific platforms.
  /// </summary>
  PlatformAttribute = class(TCustomAttribute)
  private
    FPlatforms: string;
  public
    constructor Create(const APlatforms: string);
    property Platforms: string read FPlatforms;
    function ShouldRun: Boolean;
  end;

  // =========================================================================
  // Parameter Generation Attributes (NUnit-inspired)
  // =========================================================================

  /// <summary>
  ///   Generates combinatorial test cases from discrete values.
  /// </summary>
  ValuesAttribute = class(TCustomAttribute)
  private
    FValues: TArray<TValue>;
  public
    constructor Create(const AValues: array of const); overload;
    constructor Create(V1, V2: Integer); overload;
    constructor Create(V1, V2, V3: Integer); overload;
    constructor Create(V1, V2, V3, V4: Integer); overload;
    constructor Create(V1, V2, V3, V4, V5: Integer); overload;
    constructor Create(const V1, V2: string); overload;
    constructor Create(const V1, V2, V3: string); overload;
    constructor Create(const V1, V2, V3, V4: string); overload;
    constructor Create(V1, V2: Boolean); overload;
    constructor Create(const V1, V2: Double); overload;
    constructor Create(const V1, V2, V3: Double); overload;
    property Values: TArray<TValue> read FValues;
  end;

  /// <summary>
  ///   Generates numeric range for combinatorial testing.
  /// </summary>
  RangeAttribute = class(TCustomAttribute)
  private
    FStart: Integer;
    FStop: Integer;
    FStep: Integer;
  public
    constructor Create(AStart, AStop: Integer; AStep: Integer = 1);
    property Start: Integer read FStart;
    property Stop: Integer read FStop;
    property Step: Integer read FStep;
    function GetValues: TArray<Integer>;
  end;

  /// <summary>
  ///   Generates random values for fuzz testing.
  /// </summary>
  RandomAttribute = class(TCustomAttribute)
  private
    FMin: Integer;
    FMax: Integer;
    FCount: Integer;
  public
    constructor Create(AMin, AMax, ACount: Integer);
    property Min: Integer read FMin;
    property Max: Integer read FMax;
    property Count: Integer read FCount;
    function GetValues: TArray<Integer>; overload;
    /// <summary>
    ///   The same seed gives the same values. The runner seeds with the test
    ///   name, so the generated cases keep their names from run to run.
    /// </summary>
    function GetValues(ASeed: Cardinal): TArray<Integer>; overload;
  end;

  /// <summary>
  ///   Generates Count strings with a length from MinLength to MaxLength, for
  ///   a string parameter. The characters mix letters, digits, spaces,
  ///   accented letters and punctuation that breaks naive code (quotes,
  ///   separators). Seeded like [Random]: the same strings in every run.
  /// </summary>
  RandomTextAttribute = class(TCustomAttribute)
  private
    FMinLength: Integer;
    FMaxLength: Integer;
    FCount: Integer;
  public
    constructor Create(AMinLength, AMaxLength, ACount: Integer);
    property MinLength: Integer read FMinLength;
    property MaxLength: Integer read FMaxLength;
    property Count: Integer read FCount;
    function GetValues(ASeed: Cardinal): TArray<string>;
  end;

  /// <summary>
  ///   Generates Count dates (no time of day) from MinDate to MaxDate, both
  ///   in ISO format ('2026-01-31'), for a TDateTime or TDate parameter.
  ///   Seeded like [Random]: the same dates in every run.
  /// </summary>
  RandomDateAttribute = class(TCustomAttribute)
  private
    FMinDate: TDateTime;
    FMaxDate: TDateTime;
    FCount: Integer;
  public
    constructor Create(const AMinDate, AMaxDate: string; ACount: Integer);
    property MinDate: TDateTime read FMinDate;
    property MaxDate: TDateTime read FMaxDate;
    property Count: Integer read FCount;
    function GetValues(ASeed: Cardinal): TArray<TDateTime>;
  end;

  /// <summary>
  ///   Marks a test as combinatorial (all parameter combinations). Optional:
  ///   [Values], [Range] or [Random] on the parameters already make the
  ///   runner generate every combination.
  /// </summary>
  CombinatorialAttribute = class(TCustomAttribute);

implementation

{ TestFixtureAttribute }

constructor TestFixtureAttribute.Create;
begin
  inherited Create;
  FDescription := '';
end;

constructor TestFixtureAttribute.Create(const ADescription: string);
begin
  inherited Create;
  FDescription := ADescription;
end;

{ TestAttribute }

constructor TestAttribute.Create;
begin
  inherited Create;
  FDescription := '';
end;

constructor TestAttribute.Create(const ADescription: string);
begin
  inherited Create;
  FDescription := ADescription;
end;

{ TestCaseAttribute }

constructor TestCaseAttribute.Create(const AValues: array of const);
var
  I: Integer;
begin
  inherited Create;
  SetLength(FValues, Length(AValues));
  for I := 0 to High(AValues) do
  begin
    case AValues[I].VType of
      vtInteger:
        FValues[I] := TValue.From<Integer>(AValues[I].VInteger);
      vtBoolean:
        FValues[I] := TValue.From<Boolean>(AValues[I].VBoolean);
      vtExtended:
        FValues[I] := TValue.From<Double>(AValues[I].VExtended^);
      vtString:
        FValues[I] := TValue.From<string>(string(AValues[I].VString^));
      vtAnsiString:
        FValues[I] := TValue.From<string>(string(AnsiString(AValues[I].VAnsiString)));
      vtWideString:
        FValues[I] := TValue.From<string>(string(WideString(AValues[I].VWideString)));
      vtUnicodeString:
        FValues[I] := TValue.From<string>(string(AValues[I].VUnicodeString));
      vtInt64:
        FValues[I] := TValue.From<Int64>(AValues[I].VInt64^);
      vtChar:
        FValues[I] := TValue.From<Char>(Char(AValues[I].VChar));
      vtWideChar:
        FValues[I] := TValue.From<Char>(AValues[I].VWideChar);
    else
      FValues[I] := TValue.Empty;
    end;
  end;
  FDisplayName := '';
end;

constructor TestCaseAttribute.Create(const ADisplayName: string;
  const AValues: array of const);
begin
  Create(AValues);
  FDisplayName := ADisplayName;
end;

constructor TestCaseAttribute.Create(V1: Integer);
begin
  Create([V1]);
end;

constructor TestCaseAttribute.Create(V1, V2: Integer);
begin
  Create([V1, V2]);
end;

constructor TestCaseAttribute.Create(V1, V2, V3: Integer);
begin
  Create([V1, V2, V3]);
end;

constructor TestCaseAttribute.Create(V1, V2, V3, V4: Integer);
begin
  Create([V1, V2, V3, V4]);
end;

constructor TestCaseAttribute.Create(V1, V2, V3, V4, V5: Integer);
begin
  Create([V1, V2, V3, V4, V5]);
end;

constructor TestCaseAttribute.Create(V1, V2, V3, V4, V5, V6: Integer);
begin
  Create([V1, V2, V3, V4, V5, V6]);
end;

constructor TestCaseAttribute.Create(const V1: string);
begin
  Create([V1]);
end;

constructor TestCaseAttribute.Create(const V1, V2: string);
begin
  Create([V1, V2]);
end;

constructor TestCaseAttribute.Create(const V1, V2, V3: string);
begin
  Create([V1, V2, V3]);
end;

constructor TestCaseAttribute.Create(V1: Boolean);
begin
  Create([V1]);
end;

constructor TestCaseAttribute.Create(V1, V2: Boolean);
begin
  Create([V1, V2]);
end;

constructor TestCaseAttribute.Create(V1: Double);
begin
  inherited Create;
  SetLength(FValues, 1);
  FValues[0] := TValue.From<Double>(V1);
  FDisplayName := '';
end;

constructor TestCaseAttribute.Create(V1, V2: Double);
begin
  inherited Create;
  SetLength(FValues, 2);
  FValues[0] := TValue.From<Double>(V1);
  FValues[1] := TValue.From<Double>(V2);
  FDisplayName := '';
end;

constructor TestCaseAttribute.Create(V1, V2, V3: Double);
begin
  inherited Create;
  SetLength(FValues, 3);
  FValues[0] := TValue.From<Double>(V1);
  FValues[1] := TValue.From<Double>(V2);
  FValues[2] := TValue.From<Double>(V3);
  FDisplayName := '';
end;

{ TestCaseSourceAttribute }

constructor TestCaseSourceAttribute.Create(const AMethodName: string);
begin
  inherited Create;
  FSourceMethodName := AMethodName;
  FSourceType := nil;
end;

constructor TestCaseSourceAttribute.Create(ASourceType: TClass; const AMethodName: string);
begin
  inherited Create;
  FSourceType := ASourceType;
  FSourceMethodName := AMethodName;
end;

{ IgnoreAttribute }

constructor IgnoreAttribute.Create;
begin
  inherited Create;
  FReason := '';
end;

constructor IgnoreAttribute.Create(const AReason: string);
begin
  inherited Create;
  FReason := AReason;
end;

{ TimeoutAttribute }

constructor TimeoutAttribute.Create(AMilliseconds: Integer);
begin
  inherited Create;
  FMilliseconds := AMilliseconds;
end;

{ RepeatAttribute }

constructor RepeatAttribute.Create(ACount: Integer);
begin
  inherited Create;
  FCount := ACount;
end;

{ MaxTimeAttribute }

constructor MaxTimeAttribute.Create(AMilliseconds: Integer);
begin
  inherited Create;
  FMilliseconds := AMilliseconds;
end;

{ ExplicitAttribute }

constructor ExplicitAttribute.Create;
begin
  inherited Create;
  FReason := '';
end;

constructor ExplicitAttribute.Create(const AReason: string);
begin
  inherited Create;
  FReason := AReason;
end;

{ CategoryAttribute }

constructor CategoryAttribute.Create(const AName: string);
begin
  inherited Create;
  FName := AName;
end;

{ TraitAttribute }

constructor TraitAttribute.Create(const AName, AValue: string);
begin
  inherited Create;
  FName := AName;
  FValue := AValue;
end;

{ DescriptionAttribute }

constructor DescriptionAttribute.Create(const AText: string);
begin
  inherited Create;
  FText := AText;
end;

{ PriorityAttribute }

constructor PriorityAttribute.Create(APriority: Integer);
begin
  inherited Create;
  FPriority := APriority;
end;

{ PlatformAttribute }

constructor PlatformAttribute.Create(const APlatforms: string);
begin
  inherited Create;
  FPlatforms := APlatforms;
end;

function PlatformAttribute.ShouldRun: Boolean;
var
  Platforms: TArray<string>;
  P: string;
begin
  Platforms := FPlatforms.Split([',', ';', ' ']);
  for P in Platforms do
  begin
    {$IFDEF MSWINDOWS}
    if SameText(Trim(P), 'Windows') or SameText(Trim(P), 'Win32') or SameText(Trim(P), 'Win64') then
      Exit(True);
    {$ENDIF}
    {$IFDEF LINUX}
    if SameText(Trim(P), 'Linux') then
      Exit(True);
    {$ENDIF}
    {$IFDEF MACOS}
    if SameText(Trim(P), 'MacOS') or SameText(Trim(P), 'OSX') then
      Exit(True);
    {$ENDIF}
    {$IFDEF ANDROID}
    if SameText(Trim(P), 'Android') then
      Exit(True);
    {$ENDIF}
    {$IFDEF IOS}
    if SameText(Trim(P), 'iOS') then
      Exit(True);
    {$ENDIF}
  end;
  Result := False;
end;

{ IgnoreMemoryLeaksAttribute }

constructor IgnoreMemoryLeaksAttribute.Create(AIgnore: Boolean);
begin
  inherited Create;
  FIgnore := AIgnore;
end;

{ ParallelizableAttribute }

constructor ParallelizableAttribute.Create;
begin
  inherited Create;
end;

constructor ParallelizableAttribute.Create(const AGroup: string);
begin
  inherited Create;
  FGroup := AGroup;
end;

{ ValuesAttribute }

constructor ValuesAttribute.Create(const AValues: array of const);
var
  I: Integer;
begin
  inherited Create;
  SetLength(FValues, Length(AValues));
  for I := 0 to High(AValues) do
  begin
    case AValues[I].VType of
      vtInteger:
        FValues[I] := TValue.From<Integer>(AValues[I].VInteger);
      vtBoolean:
        FValues[I] := TValue.From<Boolean>(AValues[I].VBoolean);
      vtExtended:
        FValues[I] := TValue.From<Double>(AValues[I].VExtended^);
      vtString:
        FValues[I] := TValue.From<string>(string(AValues[I].VString^));
      vtUnicodeString:
        FValues[I] := TValue.From<string>(string(AValues[I].VUnicodeString));
    else
      FValues[I] := TValue.Empty;
    end;
  end;
end;

constructor ValuesAttribute.Create(V1, V2: Integer);
begin
  Create([V1, V2]);
end;

constructor ValuesAttribute.Create(V1, V2, V3: Integer);
begin
  Create([V1, V2, V3]);
end;

constructor ValuesAttribute.Create(V1, V2, V3, V4: Integer);
begin
  Create([V1, V2, V3, V4]);
end;

constructor ValuesAttribute.Create(V1, V2, V3, V4, V5: Integer);
begin
  Create([V1, V2, V3, V4, V5]);
end;

constructor ValuesAttribute.Create(const V1, V2: string);
begin
  Create([V1, V2]);
end;

constructor ValuesAttribute.Create(const V1, V2, V3: string);
begin
  Create([V1, V2, V3]);
end;

constructor ValuesAttribute.Create(const V1, V2, V3, V4: string);
begin
  Create([V1, V2, V3, V4]);
end;

constructor ValuesAttribute.Create(V1, V2: Boolean);
begin
  inherited Create;
  FValues := [TValue.From<Boolean>(V1), TValue.From<Boolean>(V2)];
end;

constructor ValuesAttribute.Create(const V1, V2: Double);
begin
  inherited Create;
  FValues := [TValue.From<Double>(V1), TValue.From<Double>(V2)];
end;

constructor ValuesAttribute.Create(const V1, V2, V3: Double);
begin
  inherited Create;
  FValues := [TValue.From<Double>(V1), TValue.From<Double>(V2), TValue.From<Double>(V3)];
end;

{ RangeAttribute }

constructor RangeAttribute.Create(AStart, AStop: Integer; AStep: Integer);
begin
  inherited Create;
  FStart := AStart;
  FStop := AStop;
  FStep := AStep;
end;

function RangeAttribute.GetValues: TArray<Integer>;
var
  Count, I, V: Integer;
begin
  if FStep = 0 then
    FStep := 1;

  Count := ((FStop - FStart) div FStep) + 1;
  if Count < 0 then
    Count := 0;

  SetLength(Result, Count);
  V := FStart;
  for I := 0 to Count - 1 do
  begin
    Result[I] := V;
    Inc(V, FStep);
  end;
end;

{ RandomAttribute }

constructor RandomAttribute.Create(AMin, AMax, ACount: Integer);
begin
  inherited Create;
  FMin := AMin;
  FMax := AMax;
  FCount := ACount;
end;

function RandomAttribute.GetValues: TArray<Integer>;
var
  I: Integer;
begin
  SetLength(Result, FCount);
  Randomize;
  for I := 0 to FCount - 1 do
    Result[I] := FMin + Random(FMax - FMin + 1);
end;

{$IFOPT Q+}{$DEFINE DEXT_RND_Q}{$Q-}{$ENDIF}
{$IFOPT R+}{$DEFINE DEXT_RND_R}{$R-}{$ENDIF}
function RandomAttribute.GetValues(ASeed: Cardinal): TArray<Integer>;
var
  I: Integer;
  State: UInt64;
  Span: UInt64;
begin
  SetLength(Result, FCount);
  if FMax < FMin then
    Exit(nil);
  Span := UInt64(Int64(FMax) - FMin + 1);
  // SplitMix64: does not touch the global Randomize/Random state
  State := ASeed;
  for I := 0 to FCount - 1 do
  begin
    State := State + UInt64($9E3779B97F4A7C15);
    Result[I] := FMin + Integer(((State xor (State shr 31)) * UInt64($BF58476D1CE4E5B9)) mod Span);
  end;
end;

/// <summary>SplitMix64 step: the next pseudo-random number of the sequence.</summary>
function NextRandom(var State: UInt64): UInt64;
begin
  State := State + UInt64($9E3779B97F4A7C15);
  Result := State;
  Result := (Result xor (Result shr 30)) * UInt64($BF58476D1CE4E5B9);
  Result := (Result xor (Result shr 27)) * UInt64($94D049BB133111EB);
  Result := Result xor (Result shr 31);
end;

{ RandomTextAttribute }

constructor RandomTextAttribute.Create(AMinLength, AMaxLength, ACount: Integer);
begin
  inherited Create;
  FMinLength := AMinLength;
  FMaxLength := AMaxLength;
  FCount := ACount;
end;

function RandomTextAttribute.GetValues(ASeed: Cardinal): TArray<string>;
const
  // Plain letters first, so most strings read normally; then what breaks code
  CHARS = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789' +
    '   ' + #$00E1#$00E9#$00ED#$00F3#$00FA#$00E3#$00F5#$00E7#$00C7#$00C3 +
    '''"' + ';,.-_/\<>&%';
var
  I, J, Len: Integer;
  State: UInt64;
  S: string;
begin
  Result := nil;
  if (FMaxLength < FMinLength) or (FMinLength < 0) then
    Exit;
  SetLength(Result, FCount);
  State := ASeed;
  for I := 0 to FCount - 1 do
  begin
    Len := FMinLength + Integer(NextRandom(State) mod UInt64(FMaxLength - FMinLength + 1));
    SetLength(S, Len);
    for J := 1 to Len do
      S[J] := CHARS[1 + Integer(NextRandom(State) mod UInt64(Length(CHARS)))];
    Result[I] := S;
  end;
end;

{ RandomDateAttribute }

constructor RandomDateAttribute.Create(const AMinDate, AMaxDate: string; ACount: Integer);
var
  Fmt: TFormatSettings;
begin
  inherited Create;
  Fmt := TFormatSettings.Invariant;
  Fmt.DateSeparator := '-';
  Fmt.ShortDateFormat := 'yyyy-mm-dd';
  FMinDate := Trunc(StrToDate(AMinDate, Fmt));
  FMaxDate := Trunc(StrToDate(AMaxDate, Fmt));
  FCount := ACount;
end;

function RandomDateAttribute.GetValues(ASeed: Cardinal): TArray<TDateTime>;
var
  I: Integer;
  State: UInt64;
  Days: Int64;
begin
  Result := nil;
  if FMaxDate < FMinDate then
    Exit;
  Days := Trunc(FMaxDate) - Trunc(FMinDate) + 1;
  SetLength(Result, FCount);
  State := ASeed;
  for I := 0 to FCount - 1 do
    Result[I] := Trunc(FMinDate) + Int64(NextRandom(State) mod UInt64(Days));
end;
{$IFDEF DEXT_RND_Q}{$Q+}{$UNDEF DEXT_RND_Q}{$ENDIF}
{$IFDEF DEXT_RND_R}{$R+}{$UNDEF DEXT_RND_R}{$ENDIF}

end.
