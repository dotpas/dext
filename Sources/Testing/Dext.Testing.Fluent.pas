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
{  Dext.Testing.Fluent - Fluent API for Test Configuration                  }
{                                                                           }
{  Provides an intuitive, chainable API for configuring and running tests:  }
{                                                                           }
{    TTest                                                                  }
{      .Configure                                                           }
{        .Verbose                                                           }
{        .ExportToJUnit('results.xml')                                      }
{        .ExportToJson('results.json')                                      }
{        .FilterByCategory('Unit')                                          }
{      .RegisterFixture(TMyTests)                                           }
{      .Run;                                                                }
{                                                                           }
{***************************************************************************}

{$I Dext.inc}

unit Dext.Testing.Fluent;

interface

uses
  System.SysUtils,
  Dext.Testing.Runner;

type
  TTestConfigurator = record
  private
    FVerbosity: TOutputVerbosity;
    FDebugDiscovery: Boolean;
    FUseDashboard: Boolean;
//    FDashboardPort: Integer;
    FWaitDashboard: Boolean;
    FJUnitFile: string;
    FJsonFile: string;
    FSonarQubeFile: string;
    FXUnitFile: string;
    FTRXFile: string;
    FHTMLFile: string;
    FCategories: TArray<string>;
    FExcludedCategories: TArray<string>;
    FTestPattern: string;
    FFixturePattern: string;
    FIncludeExplicit: Boolean;
    FFixtureClasses: TArray<TClass>;
    FUseExternalUI: Boolean;
    FAllowEmptyRun: Boolean;
    FMaxParallelism: Integer;
    FListOnly: Boolean;
    FListFile: string;
    FEventsFile: string;
    FRerunFailed: Boolean;
    FSelectedTests: TArray<string>;
    FDetectLeaks: Boolean;
    FRepeatRuns: Integer;
  public
    /// <summary>
    ///   Enables verbose output with detailed test information.
    /// </summary>
    function Verbose: TTestConfigurator;
    
    /// <summary>
    ///   Enables very verbose output with full stack traces on error.
    /// </summary>
    function VeryVerbose: TTestConfigurator;

    /// <summary>
    ///   Disables verbose output (compact dot notation).
    /// </summary>
    function Compact: TTestConfigurator;

    /// <summary>
    ///   Enables debug discovery logging.
    /// </summary>
    /// <summary>
    ///   Enables debug discovery logging.
    /// </summary>
    function DebugDiscovery: TTestConfigurator;
    
    /// <summary>
    ///   Enables the Live Dashboard Runner.
    /// </summary>
    // function UseDashboard(Port: Integer = 9000; WaitAfterRun: Boolean = True): TTestConfigurator;

    /// <summary>
    ///   Enables integration with external IDE plugins.
    /// </summary>
    function UseExternalUI: TTestConfigurator;
    /// <summary>
    ///   Configures JUnit XML export.
    /// </summary>
    function ExportToJUnit(const FileName: string): TTestConfigurator;

    /// <summary>
    ///   Configures JSON report export.
    /// </summary>
    function ExportToJson(const FileName: string): TTestConfigurator;

    /// <summary>
    ///   Configures SonarQube report export.
    /// </summary>
    function ExportToSonarQube(const FileName: string): TTestConfigurator;

    /// <summary>
    ///   Configures xUnit.net v2 XML report export.
    /// </summary>
    function ExportToXUnit(const FileName: string): TTestConfigurator;

    /// <summary>
    ///   Configures Microsoft TRX report export (Azure DevOps compatible).
    /// </summary>
    function ExportToTRX(const FileName: string): TTestConfigurator;

    /// <summary>
    ///   Configures HTML report export (beautiful standalone report).
    /// </summary>
    function ExportToHtml(const FileName: string): TTestConfigurator;

    /// <summary>
    ///   Filters tests by category.
    /// </summary>
    function FilterByCategory(const Category: string): TTestConfigurator;

    /// <summary>
    ///   Filters tests by multiple categories.
    /// </summary>
    function FilterByCategories(const Categories: array of string): TTestConfigurator;

    /// <summary>
    ///   Leaves out the tests that have this category (the opposite of
    ///   FilterByCategory). A run for a server without a feature can leave out
    ///   the tests tagged for another one.
    /// </summary>
    function ExcludeCategory(const Category: string): TTestConfigurator;

    /// <summary>
    ///   Filters tests by name pattern.
    /// </summary>
    function FilterByName(const Pattern: string): TTestConfigurator;

    /// <summary>
    ///   Filters fixtures by name pattern.
    /// </summary>
    function FilterByFixture(const Pattern: string): TTestConfigurator;

    /// <summary>
    ///   Includes explicit tests in the run.
    /// </summary>
    function IncludeExplicitTests: TTestConfigurator;

    /// <summary>
    ///   Treats a run that executes zero tests as a success. By default an
    ///   empty run fails, so a filter that matches nothing or [Test] methods
    ///   left out of the public section do not leave the pipeline green.
    ///   Command line: -allow-empty.
    /// </summary>
    function AllowEmptyRun: TTestConfigurator;

    /// <summary>
    ///   Runs up to Count [Parallelizable] fixtures at the same time, each on a
    ///   worker thread. Fixtures without the attribute run one at a time, as
    ///   before. Reports keep the order of a serial run. Command line:
    ///   -parallel:N.
    /// </summary>
    function MaxParallelism(Count: Integer): TTestConfigurator;

    /// <summary>
    ///   Runs every test N times in a row, to find tests that pass and fail
    ///   without a change in the code. The summary and the run_complete event
    ///   list the tests that had both results. Command line: -repeat:N.
    /// </summary>
    function RepeatEachTest(Count: Integer): TTestConfigurator;

    /// <summary>
    ///   Lists the tests the run would execute, one Unit.Class.Test per line,
    ///   and runs none of them. With a file name, writes them as a JSON array
    ///   instead. Filters apply as in a run. Command line: -list, -list:file.
    /// </summary>
    function ListOnly(const FileName: string = ''): TTestConfigurator;

    /// <summary>
    ///   Fails a test that passes but leaves memory blocks allocated after
    ///   [TearDown]. [IgnoreMemoryLeaks] on a test or fixture leaves it out.
    ///   Off in a parallel run. Command line: -leaks.
    /// </summary>
    function DetectMemoryLeaks: TTestConfigurator;

    /// <summary>
    ///   Classes whose instances are a cache filled on first use: an instance
    ///   a test creates, and every block it points to, is not a leak. The RTTI
    ///   pool and the RTL default comparers are left out already.
    /// </summary>
    function IgnoreMemoryLeaksOf(const Classes: array of TClass): TTestConfigurator;

    /// <summary>
    ///   Writes one JSON object per line (NDJSON) as the run goes: run_start,
    ///   test_start, test, run_complete (and run_error if the run stops).
    ///   Each line is written as soon as the event happens, so an agent or a
    ///   CI step can follow the file while the tests run. Command line:
    ///   -events:file.
    /// </summary>
    function ExportToEvents(const FileName: string): TTestConfigurator;

    /// <summary>
    ///   Runs only the tests that failed in the last run, read from the file
    ///   that run left next to the executable (FailedTestsFileName). When the
    ///   file is missing or empty, nothing runs and the exit code is 0.
    ///   Command line: -rerun-failed.
    /// </summary>
    function RerunFailed: TTestConfigurator;

    /// <summary>
    ///   Runs only this test (Unit.Class.Test, Class.Test or Unit.Class). Can
    ///   be called more than once. Command line: -test:Name, repeatable.
    /// </summary>
    function FilterByTest(const FullName: string): TTestConfigurator;
    
    /// <summary>
    ///  Filters tests by a manual selection (Unit.Class.Test).
    /// </summary>
    function FilterBySelection(const Tests: TArray<string>): TTestConfigurator;

    /// <summary>
    ///   Registers a fixture class (for classes in .dpr files).
    /// </summary>
    function RegisterFixture(AClass: TClass): TTestConfigurator;

    /// <summary>
    ///   Registers multiple fixture classes.
    /// </summary>
    function RegisterFixtures(const Classes: array of TClass): TTestConfigurator;

    function IsExternalUIActive: Boolean;
    function IsDashboardActive: Boolean;
    function GetFixtureClasses: TArray<TClass>;

    /// <summary>
    ///   Runs all registered/discovered tests with the configured options.
    ///   Returns True if all tests passed.
    /// </summary>
    function Run: Boolean;

    /// <summary>
    ///   Returns the test summary after running.
    /// </summary>
    function GetSummary: TTestSummary;
  end;

  /// <summary>
  ///   Main entry point for fluent test configuration.
  /// </summary>
  TTest = record
  public
    /// <summary>
    ///   Starts the fluent configuration.
    /// </summary>
    class function Configure: TTestConfigurator; static;

    /// <summary>
    ///   Quick run with defaults - discover and execute all tests.
    /// </summary>
    class function RunAll: Boolean; static;

    /// <summary>
    ///   Quick run with verbose output.
    /// </summary>
    class function RunAllVerbose: Boolean; static;

    /// <summary>
    ///   Quick run a specific fixture.
    /// </summary>
    class function RunFixture(AClass: TClass): Boolean; static;

    /// <summary>
    ///   Quick run tests in a category.
    /// </summary>
    class function RunCategory(const Category: string): Boolean; static;
    
    /// <summary>
    ///   Sets the application ExitCode based on boolean success.
    ///   True = 0 (Success), False = 1 (Error).
    /// </summary>
    class procedure SetExitCode(Success: Boolean); static;
    
    /// <summary>
    ///   Sets application ExitCode to 0 (Success).
    /// </summary>
    class procedure SetResultSuccess; static;
    
    /// <summary>
    ///   Sets application ExitCode to 1 (Error).
    /// </summary>
    class procedure SetResultError; static;
    
    /// <summary>
    ///   Checks if we are running in External UI mode
    /// </summary>
    class function IsExternalUI: Boolean; static;
  end;

function ConfigureTests: TTestConfigurator;

/// <summary>
///   The file where each run records its failed tests, one per line, for
///   -rerun-failed: the executable name with the .failed.txt extension. A run
///   without failures deletes it.
/// </summary>
function FailedTestsFileName: string;

implementation

uses
  {$IFDEF MSWINDOWS}
  Winapi.Windows,
  {$ENDIF}
  System.Classes,
  System.JSON,
  Dext.Testing.Integration,
  Dext.Testing.Memory,
  Dext.Testing.Report,
  //Dext.Testing.Dashboard,

  Dext.Utils;

type
  /// <summary>
  ///   Writes the run as NDJSON: one JSON object per line, written to the
  ///   file as soon as the event happens.
  /// </summary>
  TEventStreamListener = class(TInterfacedObject, ITestListener)
  private
    FStream: TFileStream;
    procedure WriteEvent(Obj: TJSONObject);
    function TestObject(const Info: TTestInfo): TJSONObject;
  public
    constructor Create(const FileName: string);
    destructor Destroy; override;
    procedure OnRunStart(TotalTests: Integer);
    procedure OnRunComplete(const Summary: TTestSummary);
    procedure OnFixtureStart(const FixtureName: string; TestCount: Integer);
    procedure OnFixtureComplete(const FixtureName: string);
    procedure OnTestStart(const UnitName, Fixture, Test: string);
    procedure OnTestComplete(const Info: TTestInfo);
    procedure WriteRunError(E: Exception);
  end;

function ResultName(R: TTestResult): string;
begin
  case R of
    trPassed:  Result := 'passed';
    trFailed:  Result := 'failed';
    trSkipped: Result := 'skipped';
    trTimeout: Result := 'timeout';
    trError:   Result := 'error';
  else
    Result := 'none';
  end;
end;

function CategoriesArray(const Categories: TArray<string>): TJSONArray;
var
  Cat: string;
begin
  Result := TJSONArray.Create;
  for Cat in Categories do
    Result.Add(Cat);
end;

{ TEventStreamListener }

constructor TEventStreamListener.Create(const FileName: string);
var
  Dir: string;
begin
  inherited Create;
  Dir := ExtractFileDir(ExpandFileName(FileName));
  if Dir <> '' then
    ForceDirectories(Dir);
  // Others may read the file while the run writes it
  FStream := TFileStream.Create(FileName, fmCreate or fmShareDenyWrite);
end;

destructor TEventStreamListener.Destroy;
begin
  FStream.Free;
  inherited;
end;

procedure TEventStreamListener.WriteEvent(Obj: TJSONObject);
var
  Bytes: TBytes;
begin
  try
    Bytes := TEncoding.UTF8.GetBytes(Obj.ToJSON + #10);
  finally
    Obj.Free;
  end;
  // Fixtures in parallel finish on worker threads
  TMonitor.Enter(Self);
  try
    // TFileStream does not buffer: the line is in the file when this returns
    FStream.WriteBuffer(Bytes, Length(Bytes));
  finally
    TMonitor.Exit(Self);
  end;
end;

function TEventStreamListener.TestObject(const Info: TTestInfo): TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.AddPair('event', 'test');
  Result.AddPair('unit', Info.UnitName);
  Result.AddPair('class', Info.ClassName);
  Result.AddPair('fixture', Info.FixtureName);
  Result.AddPair('test', Info.TestName);
  Result.AddPair('name', Info.DisplayName);
  Result.AddPair('full_name', Info.UnitName + '.' + Info.ClassName + '.' + Info.DisplayName);
  Result.AddPair('result', ResultName(Info.Result));
  Result.AddPair('duration_ms', TJSONNumber.Create(Round(Info.Duration.TotalMilliseconds)));
  if Length(Info.Categories) > 0 then
    Result.AddPair('categories', CategoriesArray(Info.Categories));
  if Info.ErrorMessage <> '' then
    Result.AddPair('message', Info.ErrorMessage);
  if Info.ExceptionName <> '' then
    Result.AddPair('exception', Info.ExceptionName);
  if Info.HasValues then
  begin
    Result.AddPair('expected', Info.Expected);
    Result.AddPair('actual', Info.Actual);
  end;
  if Info.SmallestCase <> '' then
    Result.AddPair('smallest_case', Info.SmallestCase);
  if Info.StackTrace <> '' then
    Result.AddPair('stack', Info.StackTrace);
end;

procedure TEventStreamListener.OnRunStart(TotalTests: Integer);
var
  Obj: TJSONObject;
begin
  Obj := TJSONObject.Create;
  Obj.AddPair('event', 'run_start');
  Obj.AddPair('total', TJSONNumber.Create(TotalTests));
  WriteEvent(Obj);
end;

procedure TEventStreamListener.OnRunComplete(const Summary: TTestSummary);
var
  Obj: TJSONObject;
  Info: TTestInfo;
  Unstable: TArray<string>;
begin
  // A fixture stage that failed (Constructor, BeforeAll, AfterAll) is not a
  // test the listeners heard about; it is reported here, before the summary
  for Info in TTestRunner.TestResults do
    if (Info.CodeAddress = nil) and (Info.Result = trError) then
    begin
      Obj := TestObject(Info);
      Obj.AddPair('stage', Info.TestName);
      WriteEvent(Obj);
    end;

  Obj := TJSONObject.Create;
  Obj.AddPair('event', 'run_complete');
  Obj.AddPair('total', TJSONNumber.Create(Summary.TotalTests));
  Obj.AddPair('passed', TJSONNumber.Create(Summary.Passed));
  Obj.AddPair('failed', TJSONNumber.Create(Summary.Failed));
  Obj.AddPair('skipped', TJSONNumber.Create(Summary.Skipped));
  Obj.AddPair('duration_ms', TJSONNumber.Create(Round(Summary.TotalDuration.TotalMilliseconds)));
  Obj.AddPair('succeeded', TJSONBool.Create(TTestRunner.Succeeded));
  Unstable := TTestRunner.UnstableTests;
  if Length(Unstable) > 0 then
    Obj.AddPair('unstable', CategoriesArray(Unstable));
  WriteEvent(Obj);
end;

procedure TEventStreamListener.OnFixtureStart(const FixtureName: string; TestCount: Integer);
begin
end;

procedure TEventStreamListener.OnFixtureComplete(const FixtureName: string);
begin
end;

procedure TEventStreamListener.OnTestStart(const UnitName, Fixture, Test: string);
var
  Obj: TJSONObject;
begin
  Obj := TJSONObject.Create;
  Obj.AddPair('event', 'test_start');
  Obj.AddPair('unit', UnitName);
  Obj.AddPair('class', Fixture);
  Obj.AddPair('name', Test);
  WriteEvent(Obj);
end;

procedure TEventStreamListener.OnTestComplete(const Info: TTestInfo);
begin
  WriteEvent(TestObject(Info));
end;

procedure TEventStreamListener.WriteRunError(E: Exception);
var
  Obj: TJSONObject;
begin
  Obj := TJSONObject.Create;
  Obj.AddPair('event', 'run_error');
  Obj.AddPair('exception', E.ClassName);
  Obj.AddPair('message', E.Message);
  WriteEvent(Obj);
end;

function FailedTestsFileName: string;
begin
  Result := ChangeFileExt(ParamStr(0), '.failed.txt');
end;

/// <summary>
///   Records the failed tests of the last run for -rerun-failed, or deletes
///   the file when nothing failed. A test is recorded as Unit.Class.DisplayName,
///   so a failed case ("Metodo(1, 2)") reruns alone. A fixture stage that
///   failed (no test method behind it) is recorded as Unit.Class: the whole
///   fixture reruns.
/// </summary>
procedure SaveFailedTests;
var
  Lines: TStringList;
  Info: TTestInfo;
  Name: string;
begin
  try
    Lines := TStringList.Create;
    try
      for Info in TTestRunner.TestResults do
        if Info.Result in [trFailed, trTimeout, trError] then
        begin
          if Info.CodeAddress = nil then
            Name := Info.UnitName + '.' + Info.ClassName
          else
            Name := Info.UnitName + '.' + Info.ClassName + '.' + Info.DisplayName;
          if Lines.IndexOf(Name) < 0 then
            Lines.Add(Name);
        end;
      if Lines.Count > 0 then
        Lines.SaveToFile(FailedTestsFileName, TEncoding.UTF8)
      else if FileExists(FailedTestsFileName) then
        System.SysUtils.DeleteFile(FailedTestsFileName);
    finally
      Lines.Free;
    end;
  except
    // A read-only folder must not fail the run
    on E: Exception do
      SafeWriteLn('Warning: could not update ' + FailedTestsFileName + ': ' + E.Message);
  end;
end;

function LoadFailedTests: TArray<string>;
var
  Lines: TStringList;
  Line: string;
begin
  Result := nil;
  if not FileExists(FailedTestsFileName) then
    Exit;
  Lines := TStringList.Create;
  try
    Lines.LoadFromFile(FailedTestsFileName, TEncoding.UTF8);
    for Line in Lines do
      if Line.Trim <> '' then
        Result := Result + [Line.Trim];
  finally
    Lines.Free;
  end;
end;

procedure SaveTestList(const FileName: string; const Entries: TArray<TTestListEntry>);
var
  Arr: TJSONArray;
  Obj: TJSONObject;
  Entry: TTestListEntry;
  Lines: TStringList;
  Dir: string;
begin
  Arr := TJSONArray.Create;
  try
    for Entry in Entries do
    begin
      Obj := TJSONObject.Create;
      Obj.AddPair('full_name', Entry.FullName);
      Obj.AddPair('unit', Entry.UnitName);
      Obj.AddPair('class', Entry.ClassName);
      Obj.AddPair('fixture', Entry.FixtureName);
      Obj.AddPair('test', Entry.TestName);
      Obj.AddPair('name', Entry.DisplayName);
      Obj.AddPair('categories', CategoriesArray(Entry.Categories));
      if Entry.IsExplicit then
        Obj.AddPair('explicit', TJSONBool.Create(True));
      if Entry.IgnoreReason <> '' then
        Obj.AddPair('ignored', Entry.IgnoreReason);
      Arr.AddElement(Obj);
    end;
    Dir := ExtractFileDir(ExpandFileName(FileName));
    if Dir <> '' then
      ForceDirectories(Dir);
    Lines := TStringList.Create;
    try
      Lines.Text := Arr.ToJSON;
      Lines.WriteBOM := False;
      Lines.SaveToFile(FileName, TEncoding.UTF8);
    finally
      Lines.Free;
    end;
  finally
    Arr.Free;
  end;
end;

function ConfigureTests: TTestConfigurator;
begin
  Result := TTest.Configure;
end;

{ TTestConfigurator }

function TTestConfigurator.Verbose: TTestConfigurator;
begin
  FVerbosity := ovDefault;
  Result := Self;
end;

function TTestConfigurator.VeryVerbose: TTestConfigurator;
begin
  FVerbosity := ovVerbose;
  Result := Self;
end;

function TTestConfigurator.Compact: TTestConfigurator;
begin
  FVerbosity := ovSilent;
  Result := Self;
end;

function TTestConfigurator.DebugDiscovery: TTestConfigurator;
begin
  FDebugDiscovery := True;
  Result := Self;
end;

//function TTestConfigurator.UseDashboard(Port: Integer; WaitAfterRun: Boolean): TTestConfigurator;
//begin
//  FUseDashboard := True;
//  FDashboardPort := Port;
//  FWaitDashboard := WaitAfterRun;
//  Result := Self;
//end;

function TTestConfigurator.UseExternalUI: TTestConfigurator;
begin
  FUseExternalUI := True;
  Result := Self;
end;

function TTestConfigurator.ExportToJUnit(const FileName: string): TTestConfigurator;
begin
  FJUnitFile := FileName;
  Result := Self;
end;

function TTestConfigurator.ExportToJson(const FileName: string): TTestConfigurator;
begin
  FJsonFile := FileName;
  Result := Self;
end;

function TTestConfigurator.ExportToSonarQube(const FileName: string): TTestConfigurator;
begin
  FSonarQubeFile := FileName;
  Result := Self;
end;

function TTestConfigurator.ExportToXUnit(const FileName: string): TTestConfigurator;
begin
  FXUnitFile := FileName;
  Result := Self;
end;

function TTestConfigurator.ExportToTRX(const FileName: string): TTestConfigurator;
begin
  FTRXFile := FileName;
  Result := Self;
end;

function TTestConfigurator.ExportToHtml(const FileName: string): TTestConfigurator;
begin
  FHTMLFile := FileName;
  Result := Self;
end;

function TTestConfigurator.FilterByCategory(const Category: string): TTestConfigurator;
begin
  SetLength(FCategories, Length(FCategories) + 1);
  FCategories[High(FCategories)] := Category;
  Result := Self;
end;

function TTestConfigurator.ExcludeCategory(const Category: string): TTestConfigurator;
begin
  SetLength(FExcludedCategories, Length(FExcludedCategories) + 1);
  FExcludedCategories[High(FExcludedCategories)] := Category;
  Result := Self;
end;

function TTestConfigurator.FilterByCategories(const Categories: array of string): TTestConfigurator;
var
  I, Start: Integer;
begin
  Start := Length(FCategories);
  SetLength(FCategories, Start + Length(Categories));
  for I := 0 to High(Categories) do
    FCategories[Start + I] := Categories[I];
  Result := Self;
end;

function TTestConfigurator.FilterByName(const Pattern: string): TTestConfigurator;
begin
  FTestPattern := Pattern;
  Result := Self;
end;

function TTestConfigurator.FilterByFixture(const Pattern: string): TTestConfigurator;
begin
  FFixturePattern := Pattern;
  Result := Self;
end;

function TTestConfigurator.IncludeExplicitTests: TTestConfigurator;
begin
  FIncludeExplicit := True;
  Result := Self;
end;

function TTestConfigurator.AllowEmptyRun: TTestConfigurator;
begin
  FAllowEmptyRun := True;
  Result := Self;
end;

function TTestConfigurator.MaxParallelism(Count: Integer): TTestConfigurator;
begin
  FMaxParallelism := Count;
  Result := Self;
end;

function TTestConfigurator.RepeatEachTest(Count: Integer): TTestConfigurator;
begin
  FRepeatRuns := Count;
  Result := Self;
end;

function TTestConfigurator.ListOnly(const FileName: string): TTestConfigurator;
begin
  FListOnly := True;
  FListFile := FileName;
  Result := Self;
end;

function TTestConfigurator.DetectMemoryLeaks: TTestConfigurator;
begin
  FDetectLeaks := True;
  Result := Self;
end;

function TTestConfigurator.IgnoreMemoryLeaksOf(const Classes: array of TClass): TTestConfigurator;
var
  Cls: TClass;
begin
  for Cls in Classes do
    TMemoryLeakMonitor.IgnoreClass(Cls);
  Result := Self;
end;

function TTestConfigurator.ExportToEvents(const FileName: string): TTestConfigurator;
begin
  FEventsFile := FileName;
  Result := Self;
end;

function TTestConfigurator.RerunFailed: TTestConfigurator;
begin
  FRerunFailed := True;
  Result := Self;
end;

function TTestConfigurator.FilterByTest(const FullName: string): TTestConfigurator;
begin
  FSelectedTests := FSelectedTests + [FullName];
  Result := Self;
end;

function TTestConfigurator.FilterBySelection(const Tests: TArray<string>): TTestConfigurator;
begin
  TTestRunner.SetSelectedTests(Tests);
  Result := Self;
end;

function TTestConfigurator.RegisterFixture(AClass: TClass): TTestConfigurator;
begin
  SetLength(FFixtureClasses, Length(FFixtureClasses) + 1);
  FFixtureClasses[High(FFixtureClasses)] := AClass;
  Result := Self;
end;

function TTestConfigurator.RegisterFixtures(const Classes: array of TClass): TTestConfigurator;
var
  I, Start: Integer;
begin
  Start := Length(FFixtureClasses);
  SetLength(FFixtureClasses, Start + Length(Classes));
  for I := 0 to High(Classes) do
    FFixtureClasses[Start + I] := Classes[I];
  Result := Self;
end;

function TTestConfigurator.Run: Boolean;
var
  Filter: TTestFilter;
  Cls: TClass;
  I: Integer;
  P: string;
  Entries: TArray<TTestListEntry>;
  Entry: TTestListEntry;
  Failed: TArray<string>;
  Events: TEventStreamListener;
  PrevSelection: TArray<string>;
  SelectionSet: Boolean;

  procedure Finish;
  begin
    // A selection made by this configurator does not stay for the next run
    if SelectionSet then
      TTestRunner.SetSelectedTests(PrevSelection);
    TTestRunner.ClearListeners;
  end;

begin
  SelectionSet := False;
  // Apply configuration
  TTestRunner.SetVerbosity(FVerbosity);
  TTestRunner.SetDebugDiscovery(FDebugDiscovery);

  // Check for CI/Headless override
  if FindCmdLineSwitch('dext-headless', ['-', '/'], True) or 
     (GetEnvironmentVariable('DEXT_HEADLESS') = '1') then
  begin
    FUseDashboard := False;
    FWaitDashboard := False;
  end;

  // Check for Overrides via Command Line
  for I := 1 to ParamCount do
  begin
    P := ParamStr(I);
    if P.StartsWith('-junit:', True) or P.StartsWith('/junit:', True) then
      FJUnitFile := P.Substring(7).DeQuotedString('"')
    else if P.StartsWith('-html:', True) or P.StartsWith('/html:', True) then
      FHTMLFile := P.Substring(6).DeQuotedString('"')
    else if P.StartsWith('-json:', True) or P.StartsWith('/json:', True) then
      FJsonFile := P.Substring(6).DeQuotedString('"')
      
    // Filter overrides
    else if P.StartsWith('-filter:', True) or P.StartsWith('/filter:', True) then
      FTestPattern := P.Substring(8).DeQuotedString('"')
    else if P.StartsWith('-fixture:', True) or P.StartsWith('/fixture:', True) then
      FFixturePattern := P.Substring(9).DeQuotedString('"')
    else if P.StartsWith('-category:', True) or P.StartsWith('/category:', True) then
      FilterByCategory(P.Substring(10).DeQuotedString('"'))
    else if P.StartsWith('-exclude-category:', True) or P.StartsWith('/exclude-category:', True) then
      ExcludeCategory(P.Substring(18).DeQuotedString('"'))
      
    // Behavior overrides
    else if  (P = '-no-wait') or (P = '/no-wait') then
      FWaitDashboard := False
    else if (P = '-no-dashboard') or (P = '/no-dashboard') then
      FUseDashboard := False
    else if (P = '-externalui') or (P = '/externalui') then
      FUseExternalUI := True
    else if (P = '-allow-empty') or (P = '/allow-empty') then
      FAllowEmptyRun := True
    else if P.StartsWith('-parallel:', True) or P.StartsWith('/parallel:', True) then
      FMaxParallelism := StrToIntDef(P.Substring(10), FMaxParallelism)

    // Output for agents and CI
    else if (P = '-list') or (P = '/list') then
      FListOnly := True
    else if P.StartsWith('-list:', True) or P.StartsWith('/list:', True) then
    begin
      FListOnly := True;
      FListFile := P.Substring(6).DeQuotedString('"');
    end
    else if P.StartsWith('-events:', True) or P.StartsWith('/events:', True) then
      FEventsFile := P.Substring(8).DeQuotedString('"')
    else if (P = '-rerun-failed') or (P = '/rerun-failed') then
      FRerunFailed := True
    else if (P = '-leaks') or (P = '/leaks') then
      FDetectLeaks := True
    else if P.StartsWith('-repeat:', True) or P.StartsWith('/repeat:', True) then
      FRepeatRuns := StrToIntDef(P.Substring(8), FRepeatRuns)
    else if P.StartsWith('-test:', True) or P.StartsWith('/test:', True) then
      FSelectedTests := FSelectedTests + [P.Substring(6).DeQuotedString('"')];
  end;
  TTestRunner.SetAllowEmptyRun(FAllowEmptyRun);
  TTestRunner.SetMaxParallelism(FMaxParallelism);
  TTestRunner.SetDetectMemoryLeaks(FDetectLeaks);
  TTestRunner.SetRepeatRuns(FRepeatRuns);

  // Start External UI
  if FUseExternalUI and not TTestRunner.IsExternalUIActive then
  begin
    // Since the framework no longer directly depends on External UI
    // the integration should be registered externally via uses clause.
    if not TTestRunner.IsExternalUIActive then
      SafeWriteLn('Warning: External UI integration is not active. Please add Dext\Sources\Common\Dext.Testing.* to your uses clause.');
  end;

  // Start Dashboard
  if FUseDashboard then
  begin
    // TDashboardListener auto-registers itself with TTestRunner in Start.
    // The instance is kept alive by TTestRunner's interface list.
    // TDashboardListener.Create(FDashboardPort).Start;
  end;

  // Register fixtures
  for Cls in FFixtureClasses do
  begin
    TTestRunner.RegisterFixture(Cls);
  end;

  // If no fixtures registered, discover automatically
  if (Length(FFixtureClasses) = 0) and (TTestRunner.FixtureCount = 0) then
  begin
    TTestRunner.Discover;
  end;

  // Build filter
  Filter := Default(TTestFilter);
  Filter.Categories := FCategories;
  Filter.ExcludedCategories := FExcludedCategories;
  Filter.TestNamePattern := FTestPattern;
  Filter.FixtureNamePattern := FFixturePattern;
  Filter.IncludeExplicit := FIncludeExplicit;

  // Selection by name: -test: and the failures of the last run
  if FRerunFailed then
  begin
    Failed := LoadFailedTests;
    if Length(Failed) = 0 then
    begin
      SafeWriteLn('No failed tests recorded by the last run (' + FailedTestsFileName + '). Nothing to rerun.');
      TTestRunner.SetAllowEmptyRun(True);
      Finish;
      Exit(True);
    end;
    FSelectedTests := FSelectedTests + Failed;
  end;
  SelectionSet := Length(FSelectedTests) > 0;
  if SelectionSet then
  begin
    PrevSelection := TTestRunner.GetSelectedTests;
    TTestRunner.SetSelectedTests(FSelectedTests);
  end;

  // -list: name the tests the run would execute and run none of them
  if FListOnly then
  begin
    Entries := TTestRunner.ListTests(Filter);
    if FListFile <> '' then
    begin
      SaveTestList(FListFile, Entries);
      SafeWriteLn(Format('%d test(s) listed in %s', [Length(Entries), FListFile]));
    end
    else
      for Entry in Entries do
        SafeWriteLn(Entry.FullName);
    TTestRunner.SetAllowEmptyRun(True);
    Finish;
    Exit(True);
  end;

  Events := nil;
  if FEventsFile <> '' then
  begin
    Events := TEventStreamListener.Create(FEventsFile);
    TTestRunner.RegisterListener(Events);
  end;

  // Run tests
  try
    if (Length(FCategories) > 0) or (Length(FExcludedCategories) > 0) or (FTestPattern <> '') or
       (FFixturePattern <> '') or FIncludeExplicit then
      TTestRunner.RunFiltered(Filter)
    else
      TTestRunner.RunAll;
  except
    on E: Exception do
    begin
      if Events <> nil then
        Events.WriteRunError(E);
      Finish;
      raise;
    end;
  end;

  // What failed, for -rerun-failed
  SaveFailedTests;
  if TTestRunner.Summary.Failed > 0 then
    SafeWriteLn('  Rerun only the failures: ' + ExtractFileName(ParamStr(0)) + ' -rerun-failed');

  // Export reports
  if FJUnitFile <> '' then
    TTestRunner.SaveJUnitReport(FJUnitFile);
  if FJsonFile <> '' then
    TTestRunner.SaveJsonReport(FJsonFile);
  if FXUnitFile <> '' then
    TTestRunner.SaveXUnitReport(FXUnitFile);
  if FTRXFile <> '' then
    TTestRunner.SaveTRXReport(FTRXFile);
  if FSonarQubeFile <> '' then
    TTestRunner.SaveSonarQubeReport(FSonarQubeFile);
  if FHTMLFile <> '' then
    TTestRunner.SaveHTMLReport(FHTMLFile);

  // Return success status
  Result := TTestRunner.Succeeded;

  // Let Sidecar Sinks (Logging) and External UI REST posts flush properly
  // This avoids premature process kill before all data is sent.
  if FUseExternalUI or FUseDashboard then
    Sleep(500);

  if FUseDashboard and FWaitDashboard then
  begin
    {$IFDEF MSWINDOWS}
    if (GetStdHandle(STD_OUTPUT_HANDLE) <> 0) and (GetStdHandle(STD_OUTPUT_HANDLE) <> INVALID_HANDLE_VALUE) then
    begin
      SafeWriteLn;
      SafeWriteLn('Press ENTER to close dashboard and exit...');
      ReadLn;
    end;
    {$ENDIF}
  end;

  // Clean up listeners to prevent memory leaks from late finalization
  Finish;
end;

function TTestConfigurator.IsExternalUIActive: Boolean;
begin
  Result := FUseExternalUI;
end;

function TTestConfigurator.IsDashboardActive: Boolean;
begin
  Result := FUseDashboard;
end;

function TTestConfigurator.GetFixtureClasses: TArray<TClass>;
begin
  Result := FFixtureClasses;
end;

function TTestConfigurator.GetSummary: TTestSummary;
begin
  Result := TTestRunner.Summary;
end;

{ TTest }

class function TTest.Configure: TTestConfigurator;
begin
  Result := Default(TTestConfigurator);
  Result.FVerbosity := ovSilent;  // Default to compact (dot) mode
end;

class function TTest.RunAll: Boolean;
begin
  TTestRunner.Discover;
  TTestRunner.RunAll;
  Result := TTestRunner.Succeeded;
end;

class function TTest.RunAllVerbose: Boolean;
begin
  Result := TTest.Configure
    .Verbose
    .Run;
end;

class function TTest.RunFixture(AClass: TClass): Boolean;
begin
  Result := TTest.Configure
    .RegisterFixture(AClass)
    .Run;
end;

class function TTest.RunCategory(const Category: string): Boolean;
begin
  Result := TTest.Configure
    .FilterByCategory(Category)
    .Run;
end;

class procedure TTest.SetExitCode(Success: Boolean);
begin
  if Success then
    ExitCode := 0
  else
    ExitCode := 1;
end;

class procedure TTest.SetResultSuccess;
begin
  ExitCode := 0;
end;

class procedure TTest.SetResultError;
begin
  ExitCode := 1;
end;

class function TTest.IsExternalUI: Boolean;
begin
  Result := TTestRunner.IsExternalUIActive;
end;

initialization

finalization
  TTestRunner.Clear;
  
end.
