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
{  Tier 2 MVP — SBOM / dext audit inventory stub (CycloneDX-shaped JSON).   }
{                                                                           }
{***************************************************************************}
unit Dext.Sbom;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  Dext.Collections;

type
  TSbomComponent = record
    Name: string;
    Version: string;
    TypeName: string;
  end;

  /// <summary>Builds a minimal CycloneDX-like JSON document for `dext audit`.</summary>
  TDextSbomBuilder = class
  private
    FComponents: IList<TSbomComponent>;
    FName: string;
    FVersion: string;
  public
    constructor Create(const AName: string = 'dext'; const AVersion: string = '0.0.0');
    procedure AddComponent(const AName, AVersion: string;
      const ATypeName: string = 'library');
    /// <summary>Scans <paramref name="APackagesDir"/> for <c>*.dpk</c> basenames.</summary>
    function AddPackagesFromDir(const APackagesDir: string): Integer;
    function ToJson: string;
    property Components: IList<TSbomComponent> read FComponents;
  end;

implementation

constructor TDextSbomBuilder.Create(const AName, AVersion: string);
begin
  inherited Create;
  FName := AName;
  FVersion := AVersion;
  FComponents := TCollections.CreateList<TSbomComponent>;
end;

procedure TDextSbomBuilder.AddComponent(const AName, AVersion, ATypeName: string);
var
  C: TSbomComponent;
begin
  if AName = '' then
    raise EArgumentException.Create('AName is required');
  C.Name := AName;
  C.Version := AVersion;
  C.TypeName := ATypeName;
  FComponents.Add(C);
end;

function TDextSbomBuilder.AddPackagesFromDir(const APackagesDir: string): Integer;
var
  Files: TArray<string>;
  F, Base: string;
begin
  Result := 0;
  if (APackagesDir = '') or not TDirectory.Exists(APackagesDir) then
    Exit;
  Files := TDirectory.GetFiles(APackagesDir, '*.dpk', TSearchOption.soTopDirectoryOnly);
  for F in Files do
  begin
    Base := TPath.GetFileNameWithoutExtension(F);
    AddComponent(Base, FVersion, 'library');
    Inc(Result);
  end;
end;

function TDextSbomBuilder.ToJson: string;
var
  SB: TStringBuilder;
  I: Integer;
  C: TSbomComponent;
begin
  SB := TStringBuilder.Create;
  try
    SB.Append('{"bomFormat":"CycloneDX","specVersion":"1.5","metadata":{');
    SB.AppendFormat('"component":{"type":"application","name":"%s","version":"%s"}},',
      [FName, FVersion]);
    SB.Append('"components":[');
    for I := 0 to FComponents.Count - 1 do
    begin
      if I > 0 then
        SB.Append(',');
      C := FComponents[I];
      SB.AppendFormat('{"type":"%s","name":"%s","version":"%s"}',
        [C.TypeName, C.Name, C.Version]);
    end;
    SB.Append(']}');
    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

end.
