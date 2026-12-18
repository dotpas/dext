unit Dext.Testing.Design.LlvmCovFilter.Tests;

// The Test Explorer passes -ignore-filename-regex to llvm-cov export so the
// Google Test library stays out of the C++ coverage report. The old pattern
// was the bare word "gtest", which also dropped every source of a project
// whose folder name contains it (appendix-b-cpp-gtest\Fatura.cpp).

interface

uses
  System.SysUtils,
  System.RegularExpressions,
  Dext.Testing,
  Dext.Testing.Design.Coverage.Runner;

type
  [TestFixture('llvm-cov ignore-filename-regex')]
  TLlvmCovFilterTests = class
  private
    function Ignored(const Path: string): Boolean;
  public
    [Test]
    procedure Project_Sources_Under_A_Gtest_Folder_Name_Are_Kept;
    [Test]
    procedure GoogleTest_Library_Sources_Are_Ignored;
    [Test]
    procedure Windows_Sdk_And_MinGw_Headers_Are_Ignored;
    [Test]
    procedure Dext_Adapter_Headers_Are_Kept;
    [Test]
    procedure Cmd_Argument_Escapes_The_Pipes;
  end;

implementation

function TLlvmCovFilterTests.Ignored(const Path: string): Boolean;
begin
  Result := TRegEx.IsMatch(Path, LlvmCovIgnoreFilenameRegex);
end;

procedure TLlvmCovFilterTests.Project_Sources_Under_A_Gtest_Folder_Name_Are_Kept;
begin
  Should(Ignored('C:\book\examples\appendix-b-cpp-gtest\Fatura.cpp')).BeFalse;
  Should(Ignored('C:\book\examples\appendix-b-cpp-gtest\FaturaTests.cpp')).BeFalse;
  Should(Ignored('C:\dext\Tests\Samples\Cpp.GTestSmoke\SmokeGTestSuite.cpp')).BeFalse;
end;

procedure TLlvmCovFilterTests.GoogleTest_Library_Sources_Are_Ignored;
begin
  Should(Ignored('C:\Users\Public\Documents\Embarcadero\Studio\37.0\' +
    'CatalogRepository\GoogleTest-13-cb\1.17\googletest\include\gtest\gtest.h'))
    .BeTrue;
  Should(Ignored('C:\repo\googlemock\include\gmock\gmock.h')).BeTrue;
  Should(Ignored('/home/ci/googletest/src/gtest-all.cc')).BeTrue;
end;

procedure TLlvmCovFilterTests.Windows_Sdk_And_MinGw_Headers_Are_Ignored;
begin
  Should(Ignored('C:\Studio\37.0\include\windows\sdk\winnt.h')).BeTrue;
  Should(Ignored('C:\Studio\37.0\include\x86_64-w64-mingw32\c++\v1\vector'))
    .BeTrue;
end;

procedure TLlvmCovFilterTests.Dext_Adapter_Headers_Are_Kept;
begin
  Should(Ignored('C:\dev\Dext\Sources\Testing\Cpp\DextGTestAdapter.hpp'))
    .BeFalse;
end;

procedure TLlvmCovFilterTests.Cmd_Argument_Escapes_The_Pipes;
var
  Arg: string;
begin
  Arg := LlvmCovIgnoreArgForCmd;
  Should(Arg).Contain('^|');
  Should(StringReplace(Arg, '^|', '|', [rfReplaceAll]))
    .Be(LlvmCovIgnoreFilenameRegex);
end;

end.
