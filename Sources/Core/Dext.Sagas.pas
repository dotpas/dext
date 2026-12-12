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
{  Tier 2 MVP — in-memory business saga coordinator (compensate on fail).   }
{                                                                           }
{***************************************************************************}
unit Dext.Sagas;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.Classes,
  Dext.Collections;

type
  TSagaStepResult = (ssrOk, ssrFailed);

  TSagaStep = reference to function: TSagaStepResult;
  TSagaCompensate = reference to procedure;

  TSagaStepDef = record
    Name: string;
    Execute: TSagaStep;
    Compensate: TSagaCompensate;
  end;

  TSagaOutcome = record
    Succeeded: Boolean;
    FailedStep: string;
    CompensatedSteps: Integer;
  end;

  /// <summary>Runs steps in order; on failure runs compensations in reverse.</summary>
  TSagaCoordinator = class
  private
    FSteps: IList<TSagaStepDef>;
  public
    constructor Create;
    procedure AddStep(const AName: string; const AExecute: TSagaStep;
      const ACompensate: TSagaCompensate = nil);
    function Run: TSagaOutcome;
  end;

implementation

constructor TSagaCoordinator.Create;
begin
  inherited Create;
  FSteps := TCollections.CreateList<TSagaStepDef>;
end;

procedure TSagaCoordinator.AddStep(const AName: string; const AExecute: TSagaStep;
  const ACompensate: TSagaCompensate);
var
  Def: TSagaStepDef;
begin
  if AName = '' then
    raise EArgumentException.Create('AName is required');
  if not Assigned(AExecute) then
    raise EArgumentNilException.Create('AExecute');
  Def.Name := AName;
  Def.Execute := AExecute;
  Def.Compensate := ACompensate;
  FSteps.Add(Def);
end;

function TSagaCoordinator.Run: TSagaOutcome;
var
  I, J: Integer;
  Def: TSagaStepDef;
begin
  Result.Succeeded := True;
  Result.FailedStep := '';
  Result.CompensatedSteps := 0;
  for I := 0 to FSteps.Count - 1 do
  begin
    Def := FSteps[I];
    if Def.Execute() <> ssrOk then
    begin
      Result.Succeeded := False;
      Result.FailedStep := Def.Name;
      for J := I - 1 downto 0 do
      begin
        Def := FSteps[J];
        if Assigned(Def.Compensate) then
        begin
          Def.Compensate();
          Inc(Result.CompensatedSteps);
        end;
      end;
      Exit;
    end;
  end;
end;

end.
