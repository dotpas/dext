unit Dext.Web.DataApi.Ref.Tests;

interface

uses
  System.SysUtils,
  System.Variants,
  Dext.Testing.Attributes,
  Dext.Assertions,
  Dext.Collections,
  Dext.Entity,
  Dext.Entity.Attributes,
  Dext.Entity.Dialects,
  Dext.Entity.Drivers.FireDAC,
  Dext.Types.Lazy,
  Dext.Web.DataApi,
  Dext.Testing.WebApplicationFactory,
  FireDAC.Comp.Client,
  FireDAC.Phys.SQLite,
  FireDAC.Phys.SQLiteWrapper.Stat,
  FireDAC.Stan.Def,
  FireDAC.Stan.Async,
  FireDAC.DApt;

type
  {$M+}
  TRefClient = class;
  TRefInvoice = class;

  [Table('ref_clients')]
  TRefClient = class
  private
    FId: Integer;
    FName: string;
    FInvoices: IList<TRefInvoice>;
  public
    [PK, AutoInc, Column('id')]
    property Id: Integer read FId write FId;
    [Column('name')]
    property Name: string read FName write FName;
    [HasMany]
    property Invoices: IList<TRefInvoice> read FInvoices write FInvoices;
  end;

  [Table('ref_invoices')]
  TRefInvoice = class
  private
    FId: Integer;
    FClientId: Integer;
    FClient: Lazy<TRefClient>;
    FContent: TBytes;
  public
    [PK, AutoInc, Column('id')]
    property Id: Integer read FId write FId;
    [Column('client_id')]
    property ClientId: Integer read FClientId write FClientId;
    [BelongsTo, ForeignKey('client_id')]
    property Client: Lazy<TRefClient> read FClient write FClient;
    [Column('content')]
    property Content: TBytes read FContent write FContent;
  end;

  [Table('ref_plain')]
  TRefPlain = class
  private
    FId: Integer;
    FName: string;
  public
    [PK, AutoInc, Column('id')]
    property Id: Integer read FId write FId;
    [Column('name')]
    property Name: string read FName write FName;
  end;
  {$M-}

  [TestFixture('DataAPI OData $ref and $value')]
  TDataApiRefTests = class
  private
    FConn: TFDConnection;
    FDb: TDbContext;
    function ScalarText(const ASql: string): string;
  public
    [Setup]
    procedure Setup;
    [TearDown]
    procedure TearDown;

    [Test('GET $ref returns the related client')]
    procedure Ref_GetSingle_ReturnsRelatedId;
    [Test('PUT $ref loads the related client and changes the link')]
    procedure Ref_PutSingle_ChangesForeignKey;
    [Test('PUT $ref of a missing related row returns 404')]
    procedure Ref_PutMissingRelated_Returns404;
    [Test('GET collection $ref lists invoices of the client')]
    procedure Ref_GetCollection_ListsChildren;
    [Test('POST collection $ref links an existing invoice')]
    procedure Ref_PostCollection_LinksChild;
    [Test('unknown navigation $ref returns 404')]
    procedure Ref_UnknownNavigation_Returns404;
    [Test('GET and PUT $value round-trip the TBytes property')]
    procedure Value_GetPut_RoundTrip;
    [Test('$value is 404 when the entity has no TBytes property')]
    procedure Value_NoBytes_Returns404;
    [Test('$ref requires authentication when the DataAPI requires it')]
    procedure Ref_RequireAuth_Returns401;
    [Test('PATCH still updates only the named field')]
    procedure Patch_StillUpdatesNamedField;
  end;

implementation

uses
  Dext.Web,
  Dext.Web.Interfaces,
  Dext.Web.WebApplication;

function TDataApiRefTests.ScalarText(const ASql: string): string;
begin
  Result := VarToStr(FConn.ExecSQLScalar(ASql));
end;

procedure TDataApiRefTests.Setup;
var
  Client: TRefClient;
  Other: TRefClient;
  Invoice: TRefInvoice;
  Plain: TRefPlain;
begin
  FConn := TFDConnection.Create(nil);
  FConn.DriverName := 'SQLite';
  FConn.Params.Add('Database=:memory:');
  FConn.Connected := True;
  FDb := TDbContext.Create(TFireDACConnection.Create(FConn, False), TSQLiteDialect.Create);
  FDb.Entities<TRefClient>;
  FDb.Entities<TRefInvoice>;
  FDb.Entities<TRefPlain>;
  FDb.EnsureCreated;

  Client := TRefClient.Create;
  Client.Name := 'ada';
  FDb.Entities<TRefClient>.Add(Client);
  Other := TRefClient.Create;
  Other.Name := 'grace';
  FDb.Entities<TRefClient>.Add(Other);
  FDb.SaveChanges;

  Invoice := TRefInvoice.Create;
  Invoice.ClientId := 1;
  Invoice.Content := TEncoding.UTF8.GetBytes('hello');
  FDb.Entities<TRefInvoice>.Add(Invoice);
  FDb.SaveChanges;

  Plain := TRefPlain.Create;
  Plain.Name := 'plain';
  FDb.Entities<TRefPlain>.Add(Plain);
  FDb.SaveChanges;
end;

procedure TDataApiRefTests.TearDown;
begin
  FreeAndNil(FDb);
  FreeAndNil(FConn);
end;

procedure TDataApiRefTests.Ref_GetSingle_ReturnsRelatedId;
var
  Factory: TDextApplicationFactory<TObject>;
  Response: IDextTestHttpResponse;
  Db: TDbContext;
begin
  Db := FDb;
  Factory := TDextApplicationFactory<TObject>.Create
    .WithConfigure(
      procedure(App: TWebApplication)
      begin
        TDataApiHandler.Map(App.Builder.Unwrap, TRefInvoice, '/api/ref-invoices', Db,
          TDataApiOptions.Create);
      end);
  try
    Response := Factory.CreateClient.Get('/api/ref-invoices/1/Client/$ref');
    Should(Response.StatusCode).Be(200);
    Should(Response.Body).Contain('@odata.id');
    Should(Response.Body).Contain('/1');
  finally
    Factory.Free;
  end;
end;

procedure TDataApiRefTests.Ref_PutSingle_ChangesForeignKey;
var
  Factory: TDextApplicationFactory<TObject>;
  Response: IDextTestHttpResponse;
  Db: TDbContext;
begin
  Db := FDb;
  Factory := TDextApplicationFactory<TObject>.Create
    .WithConfigure(
      procedure(App: TWebApplication)
      begin
        TDataApiHandler.Map(App.Builder.Unwrap, TRefInvoice, '/api/ref-invoices', Db,
          TDataApiOptions.Create);
      end);
  try
    Response := Factory.CreateClient.Put('/api/ref-invoices/1/Client/$ref',
      '{"@odata.id":"/api/refclient/2"}');
    Should(Response.StatusCode).Be(204);
    Should(ScalarText('SELECT client_id FROM ref_invoices WHERE id = 1')).Be('2');
  finally
    Factory.Free;
  end;
end;

procedure TDataApiRefTests.Ref_PutMissingRelated_Returns404;
var
  Factory: TDextApplicationFactory<TObject>;
  Response: IDextTestHttpResponse;
  Db: TDbContext;
begin
  Db := FDb;
  Factory := TDextApplicationFactory<TObject>.Create
    .WithConfigure(
      procedure(App: TWebApplication)
      begin
        TDataApiHandler.Map(App.Builder.Unwrap, TRefInvoice, '/api/ref-invoices', Db,
          TDataApiOptions.Create);
      end);
  try
    Response := Factory.CreateClient.Put('/api/ref-invoices/1/Client/$ref',
      '{"@odata.id":"/api/refclient/99"}');
    Should(Response.StatusCode).Be(404);
    Should(ScalarText('SELECT client_id FROM ref_invoices WHERE id = 1')).Be('1');
  finally
    Factory.Free;
  end;
end;

procedure TDataApiRefTests.Ref_GetCollection_ListsChildren;
var
  Factory: TDextApplicationFactory<TObject>;
  Response: IDextTestHttpResponse;
  Db: TDbContext;
begin
  Db := FDb;
  Factory := TDextApplicationFactory<TObject>.Create
    .WithConfigure(
      procedure(App: TWebApplication)
      begin
        TDataApiHandler.Map(App.Builder.Unwrap, TRefClient, '/api/ref-clients', Db,
          TDataApiOptions.Create);
      end);
  try
    Response := Factory.CreateClient.Get('/api/ref-clients/1/Invoices/$ref');
    Should(Response.StatusCode).Be(200);
    Should(Response.Body).Contain('@odata.id');
    Should(Response.Body).Contain('/1');
  finally
    Factory.Free;
  end;
end;

procedure TDataApiRefTests.Ref_PostCollection_LinksChild;
var
  Factory: TDextApplicationFactory<TObject>;
  Response: IDextTestHttpResponse;
  Db: TDbContext;
  Invoice: TRefInvoice;
begin
  Invoice := TRefInvoice.Create;
  Invoice.ClientId := 1;
  Invoice.Content := TEncoding.UTF8.GetBytes('second');
  FDb.Entities<TRefInvoice>.Add(Invoice);
  FDb.SaveChanges;

  Db := FDb;
  Factory := TDextApplicationFactory<TObject>.Create
    .WithConfigure(
      procedure(App: TWebApplication)
      begin
        TDataApiHandler.Map(App.Builder.Unwrap, TRefClient, '/api/ref-clients', Db,
          TDataApiOptions.Create);
      end);
  try
    Response := Factory.CreateClient.Post('/api/ref-clients/2/Invoices/$ref',
      '{"@odata.id":"/api/refinvoice/2"}');
    Should(Response.StatusCode).Be(204);
    Should(ScalarText('SELECT client_id FROM ref_invoices WHERE id = 2')).Be('2');
  finally
    Factory.Free;
  end;
end;

procedure TDataApiRefTests.Ref_UnknownNavigation_Returns404;
var
  Factory: TDextApplicationFactory<TObject>;
  Response: IDextTestHttpResponse;
  Db: TDbContext;
begin
  Db := FDb;
  Factory := TDextApplicationFactory<TObject>.Create
    .WithConfigure(
      procedure(App: TWebApplication)
      begin
        TDataApiHandler.Map(App.Builder.Unwrap, TRefInvoice, '/api/ref-invoices', Db,
          TDataApiOptions.Create);
      end);
  try
    Response := Factory.CreateClient.Get('/api/ref-invoices/1/Missing/$ref');
    Should(Response.StatusCode).Be(404);
  finally
    Factory.Free;
  end;
end;

procedure TDataApiRefTests.Value_GetPut_RoundTrip;
var
  Factory: TDextApplicationFactory<TObject>;
  Client: IDextTestHttpClient;
  Response: IDextTestHttpResponse;
  Db: TDbContext;
begin
  Db := FDb;
  Factory := TDextApplicationFactory<TObject>.Create
    .WithConfigure(
      procedure(App: TWebApplication)
      begin
        TDataApiHandler.Map(App.Builder.Unwrap, TRefInvoice, '/api/ref-invoices', Db,
          TDataApiOptions.Create);
      end);
  try
    Client := Factory.CreateClient;
    Response := Client.Get('/api/ref-invoices/1/$value');
    Should(Response.StatusCode).Be(200);
    Should(Response.Body).Be('hello');
    Response := Client.Put('/api/ref-invoices/1/$value', 'world');
    Should(Response.StatusCode).Be(204);
    Response := Client.Get('/api/ref-invoices/1/$value');
    Should(Response.StatusCode).Be(200);
    Should(Response.Body).Be('world');
  finally
    Factory.Free;
  end;
end;

procedure TDataApiRefTests.Value_NoBytes_Returns404;
var
  Factory: TDextApplicationFactory<TObject>;
  Response: IDextTestHttpResponse;
  Db: TDbContext;
begin
  Db := FDb;
  Factory := TDextApplicationFactory<TObject>.Create
    .WithConfigure(
      procedure(App: TWebApplication)
      begin
        TDataApiHandler.Map(App.Builder.Unwrap, TRefPlain, '/api/ref-plain', Db,
          TDataApiOptions.Create);
      end);
  try
    Response := Factory.CreateClient.Get('/api/ref-plain/1/$value');
    Should(Response.StatusCode).Be(404);
  finally
    Factory.Free;
  end;
end;

procedure TDataApiRefTests.Ref_RequireAuth_Returns401;
var
  Factory: TDextApplicationFactory<TObject>;
  Response: IDextTestHttpResponse;
  Db: TDbContext;
  Options: TDataApiOptions;
begin
  Db := FDb;
  Options := TDataApiOptions.Create;
  Options.RequireAuth(True);
  Factory := TDextApplicationFactory<TObject>.Create
    .WithConfigure(
      procedure(App: TWebApplication)
      begin
        TDataApiHandler.Map(App.Builder.Unwrap, TRefInvoice, '/api/ref-invoices', Db, Options);
      end);
  try
    Response := Factory.CreateClient.Get('/api/ref-invoices/1/Client/$ref');
    Should(Response.StatusCode).Be(401);
  finally
    Factory.Free;
  end;
end;

procedure TDataApiRefTests.Patch_StillUpdatesNamedField;
var
  Factory: TDextApplicationFactory<TObject>;
  Response: IDextTestHttpResponse;
  Db: TDbContext;
begin
  Db := FDb;
  Factory := TDextApplicationFactory<TObject>.Create
    .WithConfigure(
      procedure(App: TWebApplication)
      begin
        TDataApiHandler.Map(App.Builder.Unwrap, TRefPlain, '/api/ref-plain', Db,
          TDataApiOptions.Create);
      end);
  try
    Response := Factory.CreateClient.PatchJson('/api/ref-plain/1', '{"Name":"patched"}');
    Should(Response.StatusCode).Be(200);
    Should(ScalarText('SELECT name FROM ref_plain WHERE id = 1')).Be('patched');
  finally
    Factory.Free;
  end;
end;

end.
