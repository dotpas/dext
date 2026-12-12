{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
unit DextOpenLocalRemainderTests;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.IOUtils,
  System.Classes,
  System.Rtti,
  Dext.Assertions,
  Dext.Testing,
  Dext.Testing.Attributes,
  Dext.Cloud.Queue,
  Dext.Cloud.Queue.Amqp,
  Dext.Search.SqlDialect,
  Dext.Web.Gateway,
  Dext.Web.Gateway.Upstream,
  Dext.Web.DataApi.OData,
  Dext.DI.ServiceKeys,
  Dext.DI.Attributes,
  Dext.DI.Interfaces,
  Dext.DI.Core,
  Dext.Resilience,
  Dext.Threading.Async.Scheduler,
  Dext.Threading.CancellationToken,
  Dext.Core.FastItoa,
  Dext.UI.Renderer.Skia,
  Dext.UI.Renderer.Web,
  Dext.UI.Renderer,
  Dext.AI.Hubs.Streaming,
  Dext.Aspire.AppHost,
  Dext.Aspire.Runtime,
  Dext.Studio.Mapper,
  Dext.Studio.Schema,
  Dext.Tier2.Stubs,
  Dext.Entity.Migrations.Differ,
  Dext.Entity.Migrations.Model,
  Dext.Entity.Migrations.Operations,
  Dext.Hosting.CLI.Commands.Add,
  Dext.Hosting.CLI.Args,
  Dext.AzureFunctions.Handler,
  Dext.AzureFunctions.HttpHost,
  Dext.Collections;

type
  [TestFixture('Open local remainder')]
  TDextOpenLocalRemainderTests = class
  public
    [Test] procedure Amqp_SendReceive_RoundTrip;
    [Test] procedure FtsDialect_SqlFragments;
    [Test] procedure Gateway_HubWsAndGrpc_Stubs;
    [Test] procedure OData_ExpandNesting_Paths;
    [Test] procedure KeyedDi_NonStringKeys;
    [Test] procedure Differ_FkOnDeleteOnUpdate;
    [Test] procedure Retry_JitterAndScheduler;
    [Test] procedure FastItoa_SimdBackendName;
    [Test] procedure Ui_SkiaAndWeb_BackendNames;
    [Test] procedure AiHubs_StreamText_Tokens;
    [Test] procedure Aspire_DashboardHtml;
    [Test] procedure StudioMapper_ApplySelections;
    [Test] procedure Tier2_Stubs_Smoke;
    [Test] procedure CliAdd_McpTools_WritesFile;
    [Test] procedure AzureHttpHost_BindsLocalhost;
  end;

implementation

procedure TDextOpenLocalRemainderTests.Amqp_SendReceive_RoundTrip;
var
  Q: IDextQueueProvider;
  Id: string;
  Msgs: TArray<TDextQueueMessage>;
begin
  Q := TAmqpQueueProvider.Create(TDextAmqpConfig.Local);
  Id := Q.SendAsync('orders', 'hello-amqp').Await;
  Dext.Assertions.Should(Id <> '').BeTrue;
  Msgs := Q.ReceiveAsync('orders', 1, 0).Await;
  Dext.Assertions.Should(Length(Msgs)).Be(1);
  Dext.Assertions.Should(Msgs[0].Body).Be('hello-amqp');
end;

procedure TDextOpenLocalRemainderTests.FtsDialect_SqlFragments;
begin
  Dext.Assertions.Should(TDextFtsSql.CreateIndexSql(fdPostgres, 'docs', 'body', 'ix_docs')
    .Contains('to_tsvector')).BeTrue;
  Dext.Assertions.Should(TDextFtsSql.MatchSql(fdSqlServer, 'docs', 'body', '@q')
    .Contains('CONTAINS')).BeTrue;
  Dext.Assertions.Should(TDextFtsSql.MatchSql(fdMySql, 'docs', 'body', '?')
    .Contains('MATCH')).BeTrue;
end;

procedure TDextOpenLocalRemainderTests.Gateway_HubWsAndGrpc_Stubs;
var
  Hub: THubWsGatewayUpstream;
  Grpc: TGrpcGatewayUpstream;
  Up: IGatewayUpstream;
  Resp: TGatewayUpstreamResponse;
begin
  Hub := THubWsGatewayUpstream.Create;
  Up := Hub;
  Resp := Up.Send('GET', 'http://hub/chat', nil, '');
  Dext.Assertions.Should(Resp.StatusCode).Be(101);
  Dext.Assertions.Should(Hub.Calls.Count).Be(1);
  Grpc := TGrpcGatewayUpstream.Create;
  Up := Grpc;
  Resp := Up.Send('POST', 'http://grpc/dext.v1.Svc/Method', nil, '');
  Dext.Assertions.Should(Resp.ContentType.Contains('grpc')).BeTrue;
end;

procedure TDextOpenLocalRemainderTests.OData_ExpandNesting_Paths;
var
  Paths: TArray<string>;
begin
  Paths := TOdataQuery.ExpandPaths('Orders($expand=Items),Customer');
  Dext.Assertions.Should(Length(Paths) >= 3).BeTrue;
  Dext.Assertions.Should(Paths[0]).Be('Orders');
  Dext.Assertions.Should(Paths[1]).Be('Orders.Items');
  Dext.Assertions.Should(Paths[2]).Be('Customer');
end;

procedure TDextOpenLocalRemainderTests.KeyedDi_NonStringKeys;
var
  Key: string;
  N: Integer;
  Attr: FromKeyedServicesAttribute;
begin
  Key := TServiceKey.FromInteger(42);
  Dext.Assertions.Should(Key).Be('i:42');
  Dext.Assertions.Should(TServiceKey.TryParseInteger(Key, N)).BeTrue;
  Dext.Assertions.Should(N).Be(42);
  Attr := FromKeyedServicesAttribute.Create(7);
  try
    Dext.Assertions.Should(Attr.ServiceKey).Be('i:7');
  finally
    Attr.Free;
  end;
end;

procedure TDextOpenLocalRemainderTests.Differ_FkOnDeleteOnUpdate;
var
  Curr, Prev: TSnapshotModel;
  CurrT, PrevT: TSnapshotTable;
  Fk: TSnapshotForeignKey;
  Ops: IList<TMigrationOperation>;
  Op: TMigrationOperation;
  Found: Boolean;
begin
  Prev := TSnapshotModel.Create;
  Curr := TSnapshotModel.Create;
  try
    PrevT := TSnapshotTable.Create;
    PrevT.Name := 'Orders';
    Prev.Tables.Add(PrevT);
    CurrT := TSnapshotTable.Create;
    CurrT.Name := 'Orders';
    Curr.Tables.Add(CurrT);
    Fk := TSnapshotForeignKey.Create;
    Fk.Name := 'FK_Orders_Customer';
    Fk.Columns := TArray<string>.Create('CustomerId');
    Fk.ReferencedTable := 'Customers';
    Fk.ReferencedColumns := TArray<string>.Create('Id');
    Fk.OnDelete := 'CASCADE';
    Fk.OnUpdate := 'CASCADE';
    CurrT.ForeignKeys.Add(Fk);
    Ops := TModelDiffer.Diff(Curr, Prev);
    Found := False;
    for Op in Ops do
      if Op is TAddForeignKeyOperation then
      begin
        Found := True;
        Dext.Assertions.Should(TAddForeignKeyOperation(Op).OnDelete).Be('CASCADE');
        Dext.Assertions.Should(TAddForeignKeyOperation(Op).OnUpdate).Be('CASCADE');
      end;
    Dext.Assertions.Should(Found).BeTrue;
  finally
    Curr.Free;
    Prev.Free;
  end;
end;

procedure TDextOpenLocalRemainderTests.Retry_JitterAndScheduler;
var
  Opts: TRetryOptions;
  Pipe: TResiliencePipeline;
  Sched: IAsyncScheduler;
  Raised: Boolean;
  TimeoutOpts: TTimeoutOptions;
begin
  Opts := TRetryOptions.Create(2, 10);
  Opts.Jitter := True;
  Opts.ShouldRetry :=
    function(const E: Exception): Boolean
    begin
      Result := True;
    end;
  Sched := TTestScheduler.Create;
  Opts.Scheduler := Sched;
  Dext.Assertions.Should(Opts.Jitter).BeTrue;
  Dext.Assertions.Should(Opts.Scheduler <> nil).BeTrue;
  Dext.Assertions.Should(Assigned(Opts.ShouldRetry)).BeTrue;
  Opts.Scheduler := nil;
  Sched := nil;

  TimeoutOpts := TTimeoutOptions.Create(20, True);
  Dext.Assertions.Should(TimeoutOpts.HardAbort).BeTrue;
  Pipe := TResiliencePipeline.Create.AddTimeout(TimeoutOpts);
  Raised := False;
  try
    Pipe.Execute(
      procedure
      begin
        Sleep(500);
      end);
  except
    on E: ETimeoutException do
    begin
      Raised := True;
      Dext.Assertions.Should(
        E.Message.Contains('hard-abort') or E.Message.Contains('timed out')).BeTrue;
    end;
  end;
  Dext.Assertions.Should(Raised).BeTrue;
  // Let the hard-aborted worker finish before the fixture tears down.
  Sleep(600);
end;

procedure TDextOpenLocalRemainderTests.FastItoa_SimdBackendName;
var
  Buf: array[0..31] of Byte;
  N: Integer;
begin
  Dext.Assertions.Should(TFastItoa.SimdBackendName <> '').BeTrue;
  Dext.Assertions.Should(TFastItoa.TryWriteUInt64Simd(12345, @Buf[0], Length(Buf), N)).BeTrue;
  Dext.Assertions.Should(N).Be(5);
end;

procedure TDextOpenLocalRemainderTests.Ui_SkiaAndWeb_BackendNames;
var
  Skia: IDextUiRenderer;
  Web: IDextUiRenderer;
begin
  Skia := TSkiaUiRenderer.Create;
  Web := TWebUiRenderer.Create;
  Dext.Assertions.Should(Skia.BackendName).Be('skia');
  Dext.Assertions.Should(Web.BackendName).Be('web');
end;

procedure TDextOpenLocalRemainderTests.AiHubs_StreamText_Tokens;
var
  S: TDextAIHubStreamer;
begin
  S := TDextAIHubStreamer.Create;
  try
    S.StreamText('one two three');
    Dext.Assertions.Should(S.Events.Count).Be(4); // 3 tokens + done
    Dext.Assertions.Should(S.Events[0].Kind).Be('token');
    Dext.Assertions.Should(S.Events[3].Kind).Be('done');
  finally
    S.Free;
  end;
end;

procedure TDextOpenLocalRemainderTests.Aspire_DashboardHtml;
var
  B: TDistributedApplicationBuilder;
  App: IDistributedApplication;
  Rt: TAspireProcessRuntime;
  Html: string;
begin
  B := TDistributedApplicationBuilder.Create;
  try
    B.AddRedis('cache');
    B.AddProject('api', 'missing.exe');
    App := B.Build;
    Rt := TAspireProcessRuntime.Create;
    try
      Dext.Assertions.Should(Rt.TryStartProject(nil)).BeFalse;
      Html := Rt.DashboardHtml(App);
      Dext.Assertions.Should(Html.Contains('Aspire Dashboard')).BeTrue;
      Dext.Assertions.Should(Html.Contains('cache')).BeTrue;
    finally
      Rt.Free;
    end;
  finally
    B.Free;
  end;
end;

procedure TDextOpenLocalRemainderTests.StudioMapper_ApplySelections;
var
  M: TStudioMapperSession;
  Layout: TStudioMapperLayout;
  Preview: string;
begin
  M := TStudioMapperSession.Create;
  try
    M.SelectTable('TB_ORDERS', True);
    M.SelectColumn('TB_ORDERS', 'ORD_ID', 'Id', 'Integer');
    M.SelectColumn('TB_ORDERS', 'ORD_TOTAL', 'Total', 'Currency');
    M.SetTableLayout('TB_ORDERS', 120, 80);
    M.SuggestGlossary('ORD_TOTAL', 'Total');
    M.ApplyColumnsToSchema;
    Dext.Assertions.Should(M.Schema.FindTable('TB_ORDERS') <> nil).BeTrue;
    Dext.Assertions.Should(M.Schema.FindTable('TB_ORDERS').Columns.Count).Be(2);
    Dext.Assertions.Should(M.SelectedCount).Be(1);
    Dext.Assertions.Should(M.SelectedColumnCount).Be(2);
    Dext.Assertions.Should(M.GetTableLayout('TB_ORDERS', Layout)).BeTrue;
    Dext.Assertions.Should(Layout.X).Be(120);
    Dext.Assertions.Should(M.Schema.Glossary.ContainsKey('ORD_TOTAL')).BeTrue;
    Preview := M.PreviewEntities;
    Dext.Assertions.Should(Preview).Contain('TB_ORDERS');
    Dext.Assertions.Should(Preview).Contain('property Id');
  finally
    M.Free;
  end;
end;

procedure TDextOpenLocalRemainderTests.Tier2_Stubs_Smoke;
var
  Tls: TTlsHotReloadStub;
  Contract, Loaded: TContractTestStub;
  Frame: TGrpcWebFrame;
  Unwrapped: TBytes;
  Resp: string;
  Tunnel: TDevTunnelStub;
  Lease: TDevTunnelLease;
  Info: THttp3ConnectionInfo;
  ReloadSeen: Integer;
begin
  Frame := TGrpcWebStub.WrapFrame(TEncoding.UTF8.GetBytes('ping'));
  Dext.Assertions.Should(Frame.ContentType.Contains('grpc-web')).BeTrue;
  Dext.Assertions.Should(Length(Frame.Encoded) >= 5).BeTrue;
  Unwrapped := TGrpcWebStub.UnwrapFrame(Frame.Encoded);
  Dext.Assertions.Should(TEncoding.UTF8.GetString(Unwrapped)).Be('ping');
  Dext.Assertions.Should(TGrpcWebStub.ReflectionHasService('dext.health.v1.Health')).BeTrue;

  ReloadSeen := 0;
  Tls := TTlsHotReloadStub.Create('cert.pem');
  try
    Tls.OnReloaded :=
      procedure(const APath: string; AGen: Integer)
      begin
        ReloadSeen := AGen;
      end;
    Dext.Assertions.Should(Tls.NotifyContent('pem-v1')).Be(1);
    Dext.Assertions.Should(Tls.NotifyContent('pem-v1')).Be(1); // same hash
    Dext.Assertions.Should(Tls.NotifyContent('pem-v2')).Be(2);
    Dext.Assertions.Should(ReloadSeen).Be(2);
  finally
    Tls.Free;
  end;

  Info := THttp3Stub.ConnectionInfo(443);
  Dext.Assertions.Should(Info.AltSvc.Contains('h3=')).BeTrue;
  Dext.Assertions.Should(Info.Alpn).Be('h3');

  Contract := TContractTestStub.Create;
  try
    Dext.Assertions.Should(Contract.VerifyInteraction('api', 'web', 'GET /ping')).BeTrue;
    Contract.AddInteraction('api', 'web', 'GET /ping', '{"ok":true}');
    Dext.Assertions.Should(Contract.Match('api', 'GET /ping', Resp)).BeTrue;
    Dext.Assertions.Should(Resp).Contain('ok');
    Loaded := TContractTestStub.FromJson(Contract.ToJson);
    try
      Dext.Assertions.Should(Loaded.Interactions.Count).Be(1);
    finally
      Loaded.Free;
    end;
  finally
    Contract.Free;
  end;

  Tunnel := TDevTunnelStub.Create;
  try
    Lease := Tunnel.Reserve(8080);
    Dext.Assertions.Should(Lease.PublicUrl.Contains('8080')).BeTrue;
    Dext.Assertions.Should(Tunnel.IsActive(8080)).BeTrue;
    Dext.Assertions.Should(Tunnel.Stop(8080)).BeTrue;
    Dext.Assertions.Should(Tunnel.IsActive(8080)).BeFalse;
  finally
    Tunnel.Free;
  end;
  Dext.Assertions.Should(TDevTunnelStub.LocalUrl(8080).Contains('8080')).BeTrue;
end;

procedure TDextOpenLocalRemainderTests.CliAdd_McpTools_WritesFile;
var
  Cmd: TAddCommand;
  Args: TCommandLineArgs;
  Dir, Path: string;
begin
  Dir := TPath.Combine(TPath.GetTempPath, 'dext-add-' + TGUID.NewGuid.ToString.Trim(['{', '}']));
  TDirectory.CreateDirectory(Dir);
  try
    Cmd := TAddCommand.Create;
    Args := TCommandLineArgs.Create;
    try
      Args.Parse(TArray<string>.Create('add', 'mcp-tools', '--output', Dir));
      Cmd.Execute(Args);
      Path := TPath.Combine(Dir, 'Mcp\McpTools.pas');
      Dext.Assertions.Should(TFile.Exists(Path)).BeTrue;
      Dext.Assertions.Should(TFile.ReadAllText(Path).Contains('RegisterMcpTools')).BeTrue;
    finally
      Args.Free;
      Cmd.Free;
    end;
  finally
    TDirectory.Delete(Dir, True);
  end;
end;

procedure TDextOpenLocalRemainderTests.AzureHttpHost_BindsLocalhost;
var
  Host: TAzureFunctionsHttpHost;
  Port: Integer;
begin
  Port := 18080 + (Random(1000));
  Host := TAzureFunctionsHttpHost.Create(
    function(const Inv: TAzureFunctionInvocation): string
    begin
      Result := TInMemoryAzureFunctionsHost.HttpOkJson('"ok"');
    end, Port);
  try
    Host.Start;
    Dext.Assertions.Should(Host.Active).BeTrue;
    Dext.Assertions.Should(Host.Port).Be(Port);
    Host.Stop;
    Dext.Assertions.Should(Host.Active).BeFalse;
  finally
    Host.Free;
  end;
end;

end.
