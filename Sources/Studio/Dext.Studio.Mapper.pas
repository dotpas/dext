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
{  S15 — Visual mapper session MVP (no OTA DLL; drives dext-schema.yaml).   }
{                                                                           }
{***************************************************************************}
unit Dext.Studio.Mapper;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.Classes,
  Dext.Studio.Schema,
  Dext.Collections;

type
  TStudioMapperSelection = record
    TableDbName: string;
    Included: Boolean;
  end;

  /// <summary>
  ///   In-memory visual mapper state for Studio. OTA Expert will bind UI to
  ///   this session; unit tests exercise selection → schema round-trip.
  /// </summary>
  TStudioMapperSession = class
  private
    FSchema: TDextStudioSchema;
    FOwnsSchema: Boolean;
    FSelections: IList<TStudioMapperSelection>;
  public
    constructor Create(ASchema: TDextStudioSchema = nil);
    destructor Destroy; override;
    procedure SelectTable(const ADbName: string; AIncluded: Boolean = True);
    procedure ApplySelectionsToSchema;
    function SelectedCount: Integer;
    property Schema: TDextStudioSchema read FSchema;
  end;

implementation

constructor TStudioMapperSession.Create(ASchema: TDextStudioSchema);
begin
  inherited Create;
  FOwnsSchema := ASchema = nil;
  if ASchema <> nil then
    FSchema := ASchema
  else
    FSchema := TDextStudioSchema.Create;
  FSelections := TCollections.CreateList<TStudioMapperSelection>;
end;

destructor TStudioMapperSession.Destroy;
begin
  if FOwnsSchema then
    FSchema.Free;
  inherited;
end;

procedure TStudioMapperSession.SelectTable(const ADbName: string; AIncluded: Boolean);
var
  S: TStudioMapperSelection;
begin
  S.TableDbName := ADbName;
  S.Included := AIncluded;
  FSelections.Add(S);
end;

procedure TStudioMapperSession.ApplySelectionsToSchema;
var
  S: TStudioMapperSelection;
  T: TDextSchemaTable;
begin
  for S in FSelections do
  begin
    T := FSchema.FindTable(S.TableDbName);
    if T = nil then
      T := FSchema.AddTable(S.TableDbName, S.TableDbName, S.Included)
    else
      T.Included := S.Included;
  end;
end;

function TStudioMapperSession.SelectedCount: Integer;
begin
  Result := FSelections.Count;
end;

end.
