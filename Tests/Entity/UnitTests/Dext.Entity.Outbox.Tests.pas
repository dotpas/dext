{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
unit Dext.Entity.Outbox.Tests;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  Dext.Assertions,
  Dext.Testing,
  Dext.Testing.Attributes,
  Dext.Entity,
  Dext.Entity.Attributes,
  Dext.Entity.Core,
  Dext.Entity.Context,
  Dext.Entity.Dialects,
  Dext.Entity.Outbox,
  Dext.Entity.Drivers.FireDAC,
  Dext.Collections,
  FireDAC.Comp.Client,
  FireDAC.Phys.SQLite,
  FireDAC.Stan.Def;

type
  {$M+}
  [Table('orders')]
  TOutboxOrder = class
  private
    FId: Integer;
    FCode: string;
  public
    [PK]
    property Id: Integer read FId write FId;
    property Code: string read FCode write FCode;
  end;
  {$M-}

  TOutboxTestContext = class(TDbContext)
  public
    function Orders: IDbSet<TOutboxOrder>;
    function Outbox: IDbSet<TOutboxMessage>;
  end;

  TSpyPublisher = class(TInterfacedObject, IOutboxPublisher)
  public
    PublishedIds: IList<string>;
    FailNext: Boolean;
    constructor Create;
    procedure Publish(const AMessage: TOutboxMessage);
  end;

  [TestFixture('Dext Entity Outbox')]
  TDextOutboxTests = class
  private
    FConn: TFDConnection;
    FDb: TOutboxTestContext;
  public
    [Setup]
    procedure Setup;
    [TearDown]
    procedure TearDown;
    [Test]
    procedure Enqueue_SaveChanges_PersistsPendingRow;
    [Test]
    procedure ProcessPending_PublishesOnceAndMarksPublished;
    [Test]
    procedure ProcessPending_OnPublishFailure_IncrementsAttempts;
    [Test]
    procedure Enqueue_WithoutSave_LeavesTableEmpty;
  end;

implementation

{ TOutboxTestContext }

function TOutboxTestContext.Orders: IDbSet<TOutboxOrder>;
begin
  Result := Entities<TOutboxOrder>;
end;

function TOutboxTestContext.Outbox: IDbSet<TOutboxMessage>;
begin
  Result := Entities<TOutboxMessage>;
end;

{ TSpyPublisher }

constructor TSpyPublisher.Create;
begin
  inherited Create;
  PublishedIds := TCollections.CreateList<string>;
  FailNext := False;
end;

procedure TSpyPublisher.Publish(const AMessage: TOutboxMessage);
begin
  if FailNext then
  begin
    FailNext := False;
    raise Exception.Create('publish failed');
  end;
  PublishedIds.Add(AMessage.MessageId);
end;

{ TDextOutboxTests }

procedure TDextOutboxTests.Setup;
begin
  FConn := TFDConnection.Create(nil);
  FConn.DriverName := 'SQLite';
  FConn.Params.Add('Database=:memory:');
  FConn.Connected := True;
  FConn.ExecSQL(
    'CREATE TABLE orders (Id INTEGER PRIMARY KEY, Code TEXT)');
  FConn.ExecSQL(
    'CREATE TABLE dext_outbox (Id INTEGER PRIMARY KEY AUTOINCREMENT, ' +
    'MessageId TEXT, EventType TEXT, Payload TEXT, Status INTEGER, Attempts INTEGER, ' +
    'CreatedAt DATETIME, ProcessedAt DATETIME, LastError TEXT)');

  FDb := TOutboxTestContext.Create(
    TFireDACConnection.Create(FConn, False), TSQLiteDialect.Create);
  FDb.AddInterceptor(TOutboxInterceptor.Create);
end;

procedure TDextOutboxTests.TearDown;
begin
  FreeAndNil(FDb);
  FreeAndNil(FConn);
end;

procedure TDextOutboxTests.Enqueue_SaveChanges_PersistsPendingRow;
var
  Order: TOutboxOrder;
  Rows: IList<TOutboxMessage>;
begin
  Order := TOutboxOrder.Create;
  Order.Id := 1;
  Order.Code := 'A-1';
  FDb.Orders.Add(Order);
  TOutbox.Enqueue(FDb, 'OrderCreated', '{"id":1}');
  FDb.SaveChanges;

  Rows := FDb.Outbox.ToList;
  Dext.Assertions.Should(Rows.Count).Be(1);
  Dext.Assertions.Should(Rows[0].EventType).Be('OrderCreated');
  Dext.Assertions.Should(Rows[0].Status).Be(OutboxPending);
  Dext.Assertions.Should(Rows[0].MessageId <> '').BeTrue;
end;

procedure TDextOutboxTests.ProcessPending_PublishesOnceAndMarksPublished;
var
  Order: TOutboxOrder;
  Spy: IOutboxPublisher;
  SpyObj: TSpyPublisher;
  Rows: IList<TOutboxMessage>;
begin
  Order := TOutboxOrder.Create;
  Order.Id := 2;
  Order.Code := 'B-2';
  FDb.Orders.Add(Order);
  TOutbox.Enqueue(FDb, 'OrderCreated', '{"id":2}');
  FDb.SaveChanges;

  SpyObj := TSpyPublisher.Create;
  Spy := SpyObj;
  Dext.Assertions.Should(TOutbox.ProcessPending(FDb, Spy)).Be(1);
  Dext.Assertions.Should(SpyObj.PublishedIds.Count).Be(1);
  Dext.Assertions.Should(TOutbox.ProcessPending(FDb, Spy)).Be(0);
  Dext.Assertions.Should(SpyObj.PublishedIds.Count).Be(1);

  Rows := FDb.Outbox.ToList;
  Dext.Assertions.Should(Rows[0].Status).Be(OutboxPublished);
end;

procedure TDextOutboxTests.ProcessPending_OnPublishFailure_IncrementsAttempts;
var
  Order: TOutboxOrder;
  Spy: IOutboxPublisher;
  SpyObj: TSpyPublisher;
  Rows: IList<TOutboxMessage>;
begin
  Order := TOutboxOrder.Create;
  Order.Id := 3;
  Order.Code := 'C-3';
  FDb.Orders.Add(Order);
  TOutbox.Enqueue(FDb, 'OrderCreated', '{"id":3}');
  FDb.SaveChanges;

  SpyObj := TSpyPublisher.Create;
  SpyObj.FailNext := True;
  Spy := SpyObj;
  Dext.Assertions.Should(TOutbox.ProcessPending(FDb, Spy)).Be(0);

  Rows := FDb.Outbox.ToList;
  Dext.Assertions.Should(Rows[0].Status).Be(OutboxPending);
  Dext.Assertions.Should(Rows[0].Attempts).Be(1);
  Dext.Assertions.Should(Rows[0].LastError).Be('publish failed');
end;

procedure TDextOutboxTests.Enqueue_WithoutSave_LeavesTableEmpty;
var
  Count: Integer;
begin
  TOutbox.Enqueue(FDb, 'Never', '{}');
  Count := FConn.ExecSQLScalar('SELECT COUNT(*) FROM dext_outbox');
  Dext.Assertions.Should(Count).Be(0);
end;

end.
