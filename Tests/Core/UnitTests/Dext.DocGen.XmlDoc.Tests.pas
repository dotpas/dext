{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
unit Dext.DocGen.XmlDoc.Tests;

{$I Dext.inc}

interface

uses
  Dext.Testing.Attributes;

type
  [TestFixture('dext doc XMLDoc')]
  TDextDocGenXmlDocTests = class
  public
    [Test]
    procedure ParseAbove_ExtractsSummaryParamsReturnsRemarks;
    [Test]
    procedure ParseAbove_PreservesTopToBottomOrder;
    [Test]
    procedure ToMarkdown_IncludesParamList;
  end;

  [TestFixture('dext doc exports')]
  TDextDocGenExportTests = class
  public
    [Test]
    procedure Generate_DocGenSample_MarkdownAndOpenApi;
  end;

implementation

uses
  System.SysUtils,
  System.IOUtils,
  System.JSON,
  System.Classes,
  Dext.Assertions,
  Dext.Hosting.CLI.Tools.DocGen.XmlDoc,
  Dext.Hosting.CLI.Tools.DocGen;

function RepoRoot: string;
begin
  Result := GetEnvironmentVariable('DEXT');
  if Result = '' then
    Result := GetCurrentDir;
end;

function SampleUnitPath: string;
begin
  Result := TPath.Combine(RepoRoot, 'Tests\Samples\DocGen\DocGenSample.pas');
end;

procedure TDextDocGenXmlDocTests.ParseAbove_ExtractsSummaryParamsReturnsRemarks;
var
  Lines: TArray<string>;
  Parts: TXmlDocParts;
begin
  Lines := TArray<string>.Create(
    '  /// <summary>',
    '  ///   Creates a box with the given value.',
    '  /// </summary>',
    '  /// <param name="AValue">The value to store inside the box.</param>',
    '  /// <returns>Nothing; constructor.</returns>',
    '  /// <remarks>Used by tests.</remarks>',
    '  constructor Create(const AValue: T);'
  );
  // Declaration on line 7 (1-based)
  Parts := TXmlDocParser.ParseAbove(Lines, 7);
  Dext.Assertions.Should(Parts.Summary.Contains('Creates a box')).BeTrue;
  Dext.Assertions.Should(Length(Parts.Params)).Be(1);
  Dext.Assertions.Should(Parts.Params[0].Name).Be('AValue');
  Dext.Assertions.Should(Parts.Params[0].Description.Contains('value to store')).BeTrue;
  Dext.Assertions.Should(Parts.Returns.Contains('Nothing')).BeTrue;
  Dext.Assertions.Should(Parts.Remarks.Contains('Used by tests')).BeTrue;
end;

procedure TDextDocGenXmlDocTests.ParseAbove_PreservesTopToBottomOrder;
var
  Lines: TArray<string>;
  Parts: TXmlDocParts;
begin
  Lines := TArray<string>.Create(
    '  /// <summary>',
    '  ///   First sentence.',
    '  ///   Second sentence.',
    '  /// </summary>',
    '  procedure Foo;'
  );
  Parts := TXmlDocParser.ParseAbove(Lines, 5);
  Dext.Assertions.Should(Parts.Summary.Contains('First sentence')).BeTrue;
  Dext.Assertions.Should(Parts.Summary.Contains('Second sentence')).BeTrue;
  Dext.Assertions.Should(Parts.Summary.IndexOf('First') < Parts.Summary.IndexOf('Second')).BeTrue;
end;

procedure TDextDocGenXmlDocTests.ToMarkdown_IncludesParamList;
var
  Parts: TXmlDocParts;
  Md: string;
begin
  Parts.Summary := 'Creates a box.';
  SetLength(Parts.Params, 1);
  Parts.Params[0].Name := 'AValue';
  Parts.Params[0].Description := 'Stored value';
  Parts.Returns := 'Instance';
  Parts.Remarks := '';
  Md := Parts.ToMarkdown;
  Dext.Assertions.Should(Md.Contains('**Parameters**')).BeTrue;
  Dext.Assertions.Should(Md.Contains('`AValue`')).BeTrue;
  Dext.Assertions.Should(Md.Contains('**Returns**')).BeTrue;
end;

procedure TDextDocGenExportTests.Generate_DocGenSample_MarkdownAndOpenApi;
var
  OutDir, MdFile, OasFile, MdText, OasText: string;
  Files: TStringList;
  Gen: TDextDocGenerator;
  Root: TJSONValue;
  Schemas: TJSONObject;
begin
  Dext.Assertions.Should(TFile.Exists(SampleUnitPath)).BeTrue;
  OutDir := TPath.Combine(TPath.GetTempPath, 'dext-docgen-test-' +
    IntToHex(Random(MaxInt), 8));
  ForceDirectories(OutDir);
  Files := TStringList.Create;
  try
    Files.Add(SampleUnitPath);
    Gen := TDextDocGenerator.Create('<html>{{TITLE}}{{PROJECT_TITLE}}{{MAIN_CONTENT}}</html>',
      OutDir, 'DocGen Sample');
    try
      Gen.ExportMarkdown := True;
      Gen.ExportOpenApi := True;
      Gen.Generate(TPath.GetDirectoryName(SampleUnitPath), Files);
    finally
      Gen.Free;
    end;

    MdFile := TPath.Combine(TPath.Combine(OutDir, 'md'), 'DocGenSample.md');
    OasFile := TPath.Combine(OutDir, 'openapi-types.json');
    Dext.Assertions.Should(TFile.Exists(MdFile)).BeTrue;
    Dext.Assertions.Should(TFile.Exists(OasFile)).BeTrue;

    MdText := TFile.ReadAllText(MdFile);
    Dext.Assertions.Should(MdText.Contains('TBox<T>') or MdText.Contains('TBox&lt;T&gt;')).BeTrue;
    Dext.Assertions.Should(MdText.Contains('MapToLabel') or MdText.Contains('GetValue')).BeTrue;
    Dext.Assertions.Should(MdText.Contains('generic box') or MdText.Contains('Creates a box')).BeTrue;

    OasText := TFile.ReadAllText(OasFile);
    Dext.Assertions.Should(OasText.Contains('TBox<T>')).BeTrue;
    Dext.Assertions.Should(OasText.Contains('TBox<string>') or OasText.Contains('x-delphi-return')).BeTrue;

    Root := TJSONObject.ParseJSONValue(OasText);
    try
      Dext.Assertions.Should(Root is TJSONObject).BeTrue;
      Schemas := ((Root as TJSONObject).GetValue('components') as TJSONObject)
        .GetValue('schemas') as TJSONObject;
      Dext.Assertions.Should(Schemas <> nil).BeTrue;
      Dext.Assertions.Should(Schemas.GetValue('TBox<T>') <> nil).BeTrue;
      Dext.Assertions.Should(Schemas.GetValue('TLabelPair') <> nil).BeTrue;
    finally
      Root.Free;
    end;
  finally
    Files.Free;
    try
      TDirectory.Delete(OutDir, True);
    except
    end;
  end;
end;

end.
