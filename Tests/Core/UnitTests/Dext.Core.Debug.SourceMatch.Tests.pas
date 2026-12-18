unit Dext.Core.Debug.SourceMatch.Tests;

// The MAP resolver gives a stack frame a source line only when the line's
// file belongs to the frame's symbol. A generic method instantiated in
// another unit carries lines of code inlined from a third unit (for example
// Dext.Collections.Comparers.pas inside Testes.Fatura.ShouldAction.Throw<T>);
// those lines must not name the frame's file.

interface

uses
  Dext.Testing,
  Dext.Core.Debug;

type
  [TestFixture]
  TStackSourceMatchTests = class
  public
    [Test]
    procedure Unit_Prefix_Owns_Its_Source;
    [Test]
    procedure Generic_Instantiated_Elsewhere_Does_Not_Own_Inlined_Source;
    [Test]
    procedure Generic_Owns_The_Source_Of_Its_Declaring_Unit;
    [Test]
    procedure Declaring_Unit_Does_Not_Own_Another_Source;
    [Test]
    procedure Declaring_Unit_In_Braces_Owns_Its_Source;
    [Test]
    procedure Unit_Prefix_Must_End_At_A_Dot;
    [Test]
    procedure Match_Ignores_Case_And_Path;
    [Test]
    procedure Program_Source_Owns_Its_Symbols;
  end;

implementation

procedure TStackSourceMatchTests.Unit_Prefix_Owns_Its_Source;
begin
  Should(TStackTrace.SourceBelongsToSymbol('Testes.Fatura.pas',
    'Testes.Fatura.TFaturaTests.Emitir_Com_Valor_Zero_Lanca_Invariante'))
    .BeTrue;
end;

procedure TStackSourceMatchTests.Generic_Instantiated_Elsewhere_Does_Not_Own_Inlined_Source;
begin
  Should(TStackTrace.SourceBelongsToSymbol('Dext.Collections.Comparers.pas',
    'Testes.Fatura.ShouldAction.Throw<Dominio.Excecoes.EInvariantViolation>'))
    .Because('the comparer line was inlined into the instantiation')
    .BeFalse;
end;

procedure TStackSourceMatchTests.Generic_Owns_The_Source_Of_Its_Declaring_Unit;
begin
  // ShouldAction is declared in Dext.Assertions; the MAP tells the resolver.
  Should(TStackTrace.SourceBelongsToSymbol('Dext.Assertions.pas',
    'Testes.Fatura.ShouldAction.Throw<Dominio.Excecoes.EInvariantViolation>',
    'Dext.Assertions')).BeTrue;
end;

procedure TStackSourceMatchTests.Declaring_Unit_Does_Not_Own_Another_Source;
begin
  Should(TStackTrace.SourceBelongsToSymbol('Dext.Collections.Comparers.pas',
    'Testes.Fatura.ShouldAction.Throw<Dominio.Excecoes.EInvariantViolation>',
    'Dext.Assertions')).BeFalse;
end;

procedure TStackSourceMatchTests.Declaring_Unit_In_Braces_Owns_Its_Source;
begin
  Should(TStackTrace.SourceBelongsToSymbol('Dext.Assertions.pas',
    'Testes.Fatura.{Dext.Assertions}ShouldEnum<Dominio.Fatura.TStatusFatura>.Be'))
    .BeTrue;
end;

procedure TStackSourceMatchTests.Unit_Prefix_Must_End_At_A_Dot;
begin
  Should(TStackTrace.SourceBelongsToSymbol('Testes.Fatura.pas',
    'Testes.FaturaExtra.TOther.Run')).BeFalse;
end;

procedure TStackSourceMatchTests.Match_Ignores_Case_And_Path;
begin
  Should(TStackTrace.SourceBelongsToSymbol('C:\src\dext.assertions.pas',
    'Dext.Assertions.ShouldAction.Fail')).BeTrue;
end;

procedure TStackSourceMatchTests.Program_Source_Owns_Its_Symbols;
begin
  Should(TStackTrace.SourceBelongsToSymbol('Chapter03_FirstTest.dpr',
    'Chapter03_FirstTest.Chapter03_FirstTest')).BeTrue;
end;

end.
