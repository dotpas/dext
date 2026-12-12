{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
unit DextStudioTier2Tests;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.IOUtils,
  Dext.Assertions,
  Dext.Testing,
  Dext.Testing.Attributes,
  Dext.Studio.Schema,
  Dext.Audit,
  Dext.Sagas,
  Dext.Notifier,
  Dext.Sbom;

type
  [TestFixture('Studio S15 + Tier2 MVP')]
  TDextStudioTier2Tests = class
  public
    [Test]
    procedure StudioSchema_RoundTripYaml;
    [Test]
    procedure Audit_MemoryLogger_RecordsEntries;
    [Test]
    procedure Saga_CompensatesOnFailure;
    [Test]
    procedure Notifier_Memory_StoresMessages;
    [Test]
    procedure Sbom_ToJson_IncludesComponents;
  end;

implementation

procedure TDextStudioTier2Tests.StudioSchema_RoundTripYaml;
var
  Schema, Loaded: TDextStudioSchema;
  Table: TDextSchemaTable;
  Yaml, Path: string;
begin
  Schema := TDextStudioSchema.Create;
  try
    Schema.ConnectionName := 'AppDb';
    Schema.TargetTemplate := 'POCO';
    Schema.Glossary.AddOrSetValue('CLI_NOME', 'CustomerName');
    Table := Schema.AddTable('TB_CUSTOMER', 'Customer');
    Table.AddColumn('CLI_NOME', 'CustomerName', 'string');
    Table.AddColumn('SYS_SYNC', 'SysSync', 'TDateTime', False);
    Yaml := Schema.ToYaml;
    Dext.Assertions.Should(Yaml.Contains('TB_CUSTOMER')).BeTrue;
    Dext.Assertions.Should(Yaml.Contains('CustomerName')).BeTrue;

    Path := TPath.Combine(TPath.GetTempPath, 'dext-schema-' + TGUID.NewGuid.ToString.Trim(['{', '}']) + '.yaml');
    try
      Schema.SaveToFile(Path);
      Loaded := TDextStudioSchema.LoadFromFile(Path);
      try
        Dext.Assertions.Should(Loaded.ConnectionName).Be('AppDb');
        Dext.Assertions.Should(Loaded.FindTable('TB_CUSTOMER') <> nil).BeTrue;
        Dext.Assertions.Should(Loaded.FindTable('TB_CUSTOMER').EntityName).Be('Customer');
        Dext.Assertions.Should(Loaded.FindTable('TB_CUSTOMER').Columns.Count).Be(2);
        Dext.Assertions.Should(Loaded.Glossary.ContainsKey('CLI_NOME')).BeTrue;
      finally
        Loaded.Free;
      end;
    finally
      if TFile.Exists(Path) then
        TFile.Delete(Path);
    end;
  finally
    Schema.Free;
  end;
end;

procedure TDextStudioTier2Tests.Audit_MemoryLogger_RecordsEntries;
var
  Log: IAuditLogger;
  Mem: TMemoryAuditLogger;
begin
  Mem := TMemoryAuditLogger.Create;
  Log := Mem;
  Log.Write('cesar', 'update', 'orders/1', 'status=paid');
  Dext.Assertions.Should(Log.Count).Be(1);
  Dext.Assertions.Should(Mem.Entries[0].Action).Be('update');
end;

procedure TDextStudioTier2Tests.Saga_CompensatesOnFailure;
var
  Saga: TSagaCoordinator;
  Outcome: TSagaOutcome;
  ReserveDone, ChargeDone, ReserveComp: Boolean;
begin
  ReserveDone := False;
  ChargeDone := False;
  ReserveComp := False;
  Saga := TSagaCoordinator.Create;
  try
    Saga.AddStep('reserve',
      function: TSagaStepResult
      begin
        ReserveDone := True;
        Result := ssrOk;
      end,
      procedure
      begin
        ReserveComp := True;
        ReserveDone := False;
      end);
    Saga.AddStep('charge',
      function: TSagaStepResult
      begin
        ChargeDone := True;
        Result := ssrFailed;
      end);
    Outcome := Saga.Run;
    Dext.Assertions.Should(Outcome.Succeeded).BeFalse;
    Dext.Assertions.Should(Outcome.FailedStep).Be('charge');
    Dext.Assertions.Should(Outcome.CompensatedSteps).Be(1);
    Dext.Assertions.Should(ReserveComp).BeTrue;
    Dext.Assertions.Should(ReserveDone).BeFalse;
    Dext.Assertions.Should(ChargeDone).BeTrue;
  finally
    Saga.Free;
  end;
end;

procedure TDextStudioTier2Tests.Notifier_Memory_StoresMessages;
var
  N: INotifier;
  Mem: TMemoryNotifier;
begin
  Mem := TMemoryNotifier.Create;
  N := Mem;
  N.Notify(nsWarning, 'Deploy', 'dry-run only');
  Dext.Assertions.Should(N.Count).Be(1);
  Dext.Assertions.Should(Mem.Messages[0].Title).Be('Deploy');
end;

procedure TDextStudioTier2Tests.Sbom_ToJson_IncludesComponents;
var
  B: TDextSbomBuilder;
  Json: string;
begin
  B := TDextSbomBuilder.Create('dext-test', '1.0.0');
  try
    B.AddComponent('Dext.Core', '1.0.0');
    B.AddComponent('Dext.Web', '1.0.0');
    Json := B.ToJson;
    Dext.Assertions.Should(Json.Contains('CycloneDX')).BeTrue;
    Dext.Assertions.Should(Json.Contains('Dext.Core')).BeTrue;
    Dext.Assertions.Should(B.Components.Count).Be(2);
  finally
    B.Free;
  end;
end;

end.
