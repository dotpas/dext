{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
unit Dext.OpenAPI.ClientGen.Tests;

{$I Dext.inc}

interface

uses
  Dext.Testing.Attributes;

type
  [TestFixture('OpenAPI ClientGen')]
  TDextOpenAPIClientGenTests = class
  public
    [Test]
    procedure GenerateFromSample_EmitsListPetsAndSchemas;
    [Test]
    procedure GenerateFromSample_UsesServerBaseUrl;
    [Test]
    procedure GenerateFromSample_WritesCompilingUnitShape;
  end;

implementation

uses
  System.SysUtils,
  System.IOUtils,
  Dext.Assertions,
  Dext.OpenAPI.ClientGen;

function SampleOpenApiPath: string;
var
  Root: string;
begin
  Result := TPath.GetFullPath(TPath.Combine(
    ExtractFilePath(ParamStr(0)),
    '..\..\..\Tests\Samples\OpenApi.GenerateClient\petstore.openapi.json'));
  if TFile.Exists(Result) then
    Exit;
  Result := TPath.GetFullPath(TPath.Combine(
    GetCurrentDir,
    'Tests\Samples\OpenApi.GenerateClient\petstore.openapi.json'));
  if TFile.Exists(Result) then
    Exit;
  Root := GetEnvironmentVariable('DEXT');
  if Root <> '' then
    Result := TPath.Combine(Root,
      'Tests\Samples\OpenApi.GenerateClient\petstore.openapi.json');
end;

procedure TDextOpenAPIClientGenTests.GenerateFromSample_EmitsListPetsAndSchemas;
var
  Opts: TOpenAPIClientGenOptions;
  Code: string;
begin
  Dext.Assertions.Should(TFile.Exists(SampleOpenApiPath)).BeTrue;
  Opts := TOpenAPIClientGenerator.DefaultOptions;
  Opts.UnitName := 'PetstoreClient';
  Opts.ClientClassName := 'TPetstoreClient';
  Code := TOpenAPIClientGenerator.GenerateFromFile(SampleOpenApiPath, Opts);
  Dext.Assertions.Should(Code.Contains('unit PetstoreClient;')).BeTrue;
  Dext.Assertions.Should(Code.Contains('TPet = record')).BeTrue;
  Dext.Assertions.Should(Code.Contains('function ListPets')).BeTrue;
  Dext.Assertions.Should(Code.Contains('function CreatePet')).BeTrue;
  Dext.Assertions.Should(Code.Contains('function GetPetById')).BeTrue;
  Dext.Assertions.Should(Code.Contains('.QueryParam(''limit''')).BeTrue;
  Dext.Assertions.Should(Code.Contains('{%s}')).BeFalse; // path replace uses petId
  Dext.Assertions.Should(Code.Contains('{petId}')).BeTrue; // template before replace uses StringReplace
end;

procedure TDextOpenAPIClientGenTests.GenerateFromSample_UsesServerBaseUrl;
var
  Opts: TOpenAPIClientGenOptions;
  Code: string;
begin
  Opts := TOpenAPIClientGenerator.DefaultOptions;
  Opts.UnitName := 'PetstoreClient';
  Code := TOpenAPIClientGenerator.GenerateFromFile(SampleOpenApiPath, Opts);
  Dext.Assertions.Should(Code.Contains('https://petstore.example.com/v1')).BeTrue;
end;

procedure TDextOpenAPIClientGenTests.GenerateFromSample_WritesCompilingUnitShape;
var
  Opts: TOpenAPIClientGenOptions;
  Code, OutDir, OutFile: string;
begin
  Opts := TOpenAPIClientGenerator.DefaultOptions;
  Opts.UnitName := 'PetstoreClient';
  Opts.ClientClassName := 'TPetstoreClient';
  Code := TOpenAPIClientGenerator.GenerateFromFile(SampleOpenApiPath, Opts);
  OutDir := TPath.GetDirectoryName(SampleOpenApiPath);
  OutFile := TPath.Combine(OutDir, 'PetstoreClient.pas');
  TFile.WriteAllText(OutFile, Code, TEncoding.UTF8);
  Dext.Assertions.Should(TFile.Exists(OutFile)).BeTrue;
  Dext.Assertions.Should(Code.Contains('Dext.Net.RestClient')).BeTrue;
  Dext.Assertions.Should(Code.Contains('Dext.Net.RestRequest')).BeTrue;
  Dext.Assertions.Should(Code.Contains('end.')).BeTrue;
end;

end.
