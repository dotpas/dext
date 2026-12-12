{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
unit Dext.Testing.Design.AST.Tests;

{$I Dext.inc}

interface

uses
  Dext.Testing.Attributes;

type
  /// <summary>S75 discovery: AST scanner for Delphi + C++ (GTest / DUnit).</summary>
  [TestFixture('Test Explorer AST')]
  TDextTestingDesignASTTests = class
  public
    [Test]
    procedure ScanCppText_FindsGTestMacros;
    [Test]
    procedure ScanCppText_FindsDUnitPublishedMethods;
    [Test]
    procedure ScanText_FindsDelphiTestFixtureMethods;
  end;

implementation

uses
  System.SysUtils,
  System.Generics.Collections,
  Dext.Assertions,
  Dext.Testing.Design.AST;

function CountMethod(const ATests: TList<TTestLocation>; const AClass, AMethod: string): Integer;
var
  Loc: TTestLocation;
begin
  Result := 0;
  for Loc in ATests do
    if SameText(Loc.ClassName, AClass) and SameText(Loc.MethodName, AMethod) then
      Inc(Result);
end;

procedure TDextTestingDesignASTTests.ScanCppText_FindsGTestMacros;
var
  Tests: TList<TTestLocation>;
  // Snippet shaped like Tests/Samples/Cpp.GTestSmoke/SmokeGTestSuite.cpp
  Src: string;
begin
  Src :=
    'TEST(SmokeSuite, OnePlusOne)' + sLineBreak +
    '{' + sLineBreak +
    '  EXPECT_EQ(2, 1 + 1);' + sLineBreak +
    '}' + sLineBreak +
    'TEST(SmokeSuite, IntentionalFail)' + sLineBreak +
    '{' + sLineBreak +
    '  EXPECT_EQ(2, 1 + 2);' + sLineBreak +
    '}' + sLineBreak +
    'TEST_F(FixtureSuite, UsesFixture) {}' + sLineBreak;

  Tests := nil;
  try
    Dext.Assertions.Should(TTestASTScanner.ScanCppText(Src, Tests)).BeTrue;
    Dext.Assertions.Should(CountMethod(Tests, 'SmokeSuite', 'OnePlusOne')).Be(1);
    Dext.Assertions.Should(CountMethod(Tests, 'SmokeSuite', 'IntentionalFail')).Be(1);
    Dext.Assertions.Should(CountMethod(Tests, 'FixtureSuite', 'UsesFixture')).Be(1);
  finally
    Tests.Free;
  end;
end;

procedure TDextTestingDesignASTTests.ScanCppText_FindsDUnitPublishedMethods;
var
  Tests: TList<TTestLocation>;
  // Snippet shaped like Tests/Samples/Cpp.DUnitSmoke/SmokeTestCase.h
  Src: string;
begin
  Src :=
    'class TSmokeTestCase : public TTestCase' + sLineBreak +
    '{' + sLineBreak +
    'public:' + sLineBreak +
    '  virtual void __fastcall SetUp();' + sLineBreak +
    '__published:' + sLineBreak +
    '  void __fastcall TestOnePlusOne();' + sLineBreak +
    '  void __fastcall TestIntentionalFail();' + sLineBreak +
    '};' + sLineBreak +
    'void __fastcall TSmokeTestCase::TestDeepCallFail()' + sLineBreak +
    '{' + sLineBreak +
    '}' + sLineBreak;

  Tests := nil;
  try
    Dext.Assertions.Should(TTestASTScanner.ScanCppText(Src, Tests)).BeTrue;
    Dext.Assertions.Should(CountMethod(Tests, 'TSmokeTestCase', 'TestOnePlusOne')).Be(1);
    Dext.Assertions.Should(CountMethod(Tests, 'TSmokeTestCase', 'TestIntentionalFail')).Be(1);
    Dext.Assertions.Should(CountMethod(Tests, 'TSmokeTestCase', 'TestDeepCallFail')).Be(1);
  finally
    Tests.Free;
  end;
end;

procedure TDextTestingDesignASTTests.ScanText_FindsDelphiTestFixtureMethods;
var
  Tests: TList<TTestLocation>;
  Src: string;
begin
  Src :=
    'unit Sample;' + sLineBreak +
    'interface' + sLineBreak +
    'type' + sLineBreak +
    '  [TestFixture]' + sLineBreak +
    '  TSampleTests = class' + sLineBreak +
    '  public' + sLineBreak +
    '    [Test]' + sLineBreak +
    '    procedure ShouldPass;' + sLineBreak +
    '    [Test] procedure InlineTest;' + sLineBreak +
    '  end;' + sLineBreak +
    'implementation' + sLineBreak +
    'procedure TSampleTests.ShouldPass;' + sLineBreak +
    'begin' + sLineBreak +
    'end;' + sLineBreak;

  Tests := nil;
  try
    Dext.Assertions.Should(TTestASTScanner.ScanText(Src, Tests)).BeTrue;
    Dext.Assertions.Should(CountMethod(Tests, 'TSampleTests', 'ShouldPass')).Be(1);
    Dext.Assertions.Should(CountMethod(Tests, 'TSampleTests', 'InlineTest')).Be(1);
  finally
    Tests.Free;
  end;
end;

end.
