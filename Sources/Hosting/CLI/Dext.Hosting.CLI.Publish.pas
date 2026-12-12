{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-12-12                                                      }
{                                                                           }
{  S80 — Package helpers for `dext publish lambda` (local/unit path).       }
{                                                                           }
{***************************************************************************}
unit Dext.Hosting.CLI.Publish;

interface

uses
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  System.Zip;

type
  /// <summary>Result of packaging a Lambda bootstrap binary.</summary>
  TDextLambdaPublishResult = record
    ZipPath: string;
    DryRun: Boolean;
    BootstrapPath: string;
    FunctionName: string;
  end;

  /// <summary>
  ///   Packages a Linux <c>bootstrap</c> binary into a zip for provided.al2023.
  ///   Live AWS deploy stays in Scripts/lambda/deploy-function.ps1 (operator-gated).
  /// </summary>
  TDextLambdaPublisher = class
  public
    /// <summary>
    ///   Copies <paramref name="ABootstrapPath"/> into a zip as entry <c>bootstrap</c>.
    /// </summary>
    class function PackageBootstrap(const ABootstrapPath, AOutZip: string)
      : string; static;
    /// <summary>
    ///   Validates paths and packages. When <c>ADryRun</c> is True, never invokes AWS CLI.
    /// </summary>
    class function Publish(const ABootstrapPath, AOutZip, AFunctionName: string;
      ADryRun: Boolean = True): TDextLambdaPublishResult; static;
  end;

implementation

class function TDextLambdaPublisher.PackageBootstrap(const ABootstrapPath,
  AOutZip: string): string;
var
  Zip: TZipFile;
  OutDir, StageDir, Staged: string;
  Bytes: TBytes;
begin
  if Trim(ABootstrapPath) = '' then
    raise EArgumentException.Create('Bootstrap path is required');
  if not TFile.Exists(ABootstrapPath) then
    raise Exception.CreateFmt('Bootstrap not found: %s', [ABootstrapPath]);
  if Trim(AOutZip) = '' then
    raise EArgumentException.Create('Output zip path is required');

  OutDir := TPath.GetDirectoryName(ExpandFileName(AOutZip));
  if OutDir <> '' then
    TDirectory.CreateDirectory(OutDir);

  StageDir := TPath.Combine(OutDir, 'stage-bootstrap-' + TGUID.NewGuid.ToString.Trim(['{', '}']));
  TDirectory.CreateDirectory(StageDir);
  try
    Staged := TPath.Combine(StageDir, 'bootstrap');
    TFile.Copy(ABootstrapPath, Staged, True);

    if TFile.Exists(AOutZip) then
      TFile.Delete(AOutZip);

    Zip := TZipFile.Create;
    try
      Zip.Open(AOutZip, zmWrite);
      Bytes := TFile.ReadAllBytes(Staged);
      Zip.Add(Bytes, 'bootstrap');
    finally
      Zip.Free;
    end;
  finally
    TDirectory.Delete(StageDir, True);
  end;

  Result := ExpandFileName(AOutZip);
end;

class function TDextLambdaPublisher.Publish(const ABootstrapPath, AOutZip,
  AFunctionName: string; ADryRun: Boolean): TDextLambdaPublishResult;
var
  Zip: string;
  FuncName: string;
begin
  FuncName := AFunctionName;
  if FuncName = '' then
    FuncName := 'dext-hello';
  Zip := AOutZip;
  if Zip = '' then
    Zip := TPath.Combine(GetCurrentDir, 'Output\lambda\' + FuncName + '-bootstrap.zip');

  Result.BootstrapPath := ExpandFileName(ABootstrapPath);
  Result.FunctionName := FuncName;
  Result.DryRun := ADryRun;
  Result.ZipPath := PackageBootstrap(Result.BootstrapPath, Zip);

  if not ADryRun then
    raise Exception.Create(
      'Live AWS deploy is operator-gated. Use --dry-run or Scripts/lambda/deploy-function.ps1 with DEXT_LAMBDA_ROLE_ARN.');
end;

end.
