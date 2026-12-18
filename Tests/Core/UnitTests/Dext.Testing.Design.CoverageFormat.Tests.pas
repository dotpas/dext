unit Dext.Testing.Design.CoverageFormat.Tests;

// The % column of the Test Explorer's Coverage tab. It used to hold a text
// bar of ten block characters plus the number, which the 50 px column cut
// to its first characters: the number never showed.

interface

uses
  System.SysUtils,
  Dext.Testing,
  Dext.Testing.Design.Coverage.Runner;

type
  [TestFixture('Coverage tab % column')]
  TCoverageFormatTests = class
  public
    [Test]
    procedure Percent_Has_One_Decimal_And_The_Sign;
    [Test]
    procedure Percent_Uses_The_Decimal_Separator_Of_The_Settings;
    [Test]
    procedure Percent_Has_No_Bar_Characters;
  end;

implementation

procedure TCoverageFormatTests.Percent_Has_One_Decimal_And_The_Sign;
var
  Fmt: TFormatSettings;
begin
  Fmt := TFormatSettings.Invariant;
  Should(FormatCoveragePercent(25.185, Fmt)).Be('25.2%');
  Should(FormatCoveragePercent(100, Fmt)).Be('100.0%');
  Should(FormatCoveragePercent(0, Fmt)).Be('0.0%');
end;

procedure TCoverageFormatTests.Percent_Uses_The_Decimal_Separator_Of_The_Settings;
var
  Fmt: TFormatSettings;
begin
  Fmt := TFormatSettings.Create('pt-BR');
  Should(FormatCoveragePercent(25.185, Fmt)).Be('25,2%');
end;

procedure TCoverageFormatTests.Percent_Has_No_Bar_Characters;
var
  Text: string;
begin
  Text := FormatCoveragePercent(63.79, TFormatSettings.Invariant);
  Should(Text.Contains(#$2588) or Text.Contains(#$2591))
    .Because('the column is too narrow for a bar')
    .BeFalse;
end;

end.
