unit Dext.Web.DataApi.Patch.Tests;

interface

uses
  System.SysUtils,
  System.Variants,
  Dext.Testing.Attributes,
  Dext.Assertions,
  Dext.Entity,
  Dext.Entity.Attributes,
  Dext.Entity.Dialects,
  Dext.Entity.Drivers.FireDAC,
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
  [Table('patch_items')]
  TPatchItem = class
  private
    FId: Integer;
    FName: string;
    FValue: Integer;
  public
    [PK, AutoInc, Column('id')]
    property Id: Integer read FId write FId;
    [Column('name')]
    property Name: string read FName write FName;
    [Column('item_value')]
    property Value: Integer read FValue write FValue;
  end;
  {$M-}

  /// <summary>
  ///   DataAPI PATCH loads the row named by the URL and writes only the JSON
  ///   fields that the body contains. PUT still replaces from the body.
  /// </summary>
  [TestFixture('DataAPI PATCH updates only the fields in the body')]
  TDataApiPatchTests = class
  private
    FConn: TFDConnection;
    FDb: TDbContext;
    function ScalarText(const ASql: string): string;
  public
    [Setup]
    procedure Setup;
    [TearDown]
    procedure TearDown;

    [Test('PATCH changes the named field and keeps the omitted field')]
    procedure Patch_ChangesNamedField_KeepsOmittedField;
    [Test('PATCH of a missing id returns 404')]
    procedure Patch_MissingId_Returns404;
    [Test('PATCH whose body id differs from the URL returns 400 and keeps the row')]
    procedure Patch_BodyIdMismatch_Returns400;
    [Test('Allow without amPatch answers 405 for PATCH')]
    procedure AllowWithoutPatch_DoesNotRegisterPatch;
  end;

implementation

uses
  Dext.Web,
  Dext.Web.Interfaces,
  Dext.Web.WebApplication;

function TDataApiPatchTests.ScalarText(const ASql: string): string;
begin
  Result := VarToStr(FConn.ExecSQLScalar(ASql));
end;

procedure TDataApiPatchTests.Setup;
var
  Item: TPatchItem;
begin
  FConn := TFDConnection.Create(nil);
  FConn.DriverName := 'SQLite';
  FConn.Params.Add('Database=:memory:');
  FConn.Connected := True;
  FDb := TDbContext.Create(TFireDACConnection.Create(FConn, False), TSQLiteDialect.Create);
  FDb.Entities<TPatchItem>;
  FDb.EnsureCreated;
  Item := TPatchItem.Create;
  Item.Name := 'seed';
  Item.Value := 10;
  FDb.Entities<TPatchItem>.Add(Item);
  FDb.SaveChanges;
end;

procedure TDataApiPatchTests.TearDown;
begin
  FreeAndNil(FDb);
  FreeAndNil(FConn);
end;

procedure TDataApiPatchTests.Patch_ChangesNamedField_KeepsOmittedField;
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
        TDataApiHandler.Map(App.Builder.Unwrap, TPatchItem, '/api/patch-items', Db,
          TDataApiOptions.Create);
      end);
  try
    Client := Factory.CreateClient;
    Response := Client.PatchJson('/api/patch-items/1', '{"Name":"patched"}');
    Should(Response.StatusCode).Be(200);
    Should(Response.Body).Contain('patched');
    Should(ScalarText('SELECT name FROM patch_items WHERE id = 1')).Be('patched');
    Should(ScalarText('SELECT item_value FROM patch_items WHERE id = 1')).Be('10');
  finally
    Factory.Free;
  end;
end;

procedure TDataApiPatchTests.Patch_MissingId_Returns404;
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
        TDataApiHandler.Map(App.Builder.Unwrap, TPatchItem, '/api/patch-items', Db,
          TDataApiOptions.Create);
      end);
  try
    Client := Factory.CreateClient;
    Response := Client.PatchJson('/api/patch-items/99', '{"Name":"nope"}');
    Should(Response.StatusCode).Be(404);
    Should(ScalarText('SELECT name FROM patch_items WHERE id = 1')).Be('seed');
  finally
    Factory.Free;
  end;
end;

procedure TDataApiPatchTests.Patch_BodyIdMismatch_Returns400;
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
        TDataApiHandler.Map(App.Builder.Unwrap, TPatchItem, '/api/patch-items', Db,
          TDataApiOptions.Create);
      end);
  try
    Client := Factory.CreateClient;
    Response := Client.PatchJson('/api/patch-items/1', '{"Id":2,"Name":"stolen"}');
    Should(Response.StatusCode).Be(400);
    Should(ScalarText('SELECT name FROM patch_items WHERE id = 1')).Be('seed');
    Should(ScalarText('SELECT COUNT(*) FROM patch_items WHERE id = 2')).Be('0');
  finally
    Factory.Free;
  end;
end;

procedure TDataApiPatchTests.AllowWithoutPatch_DoesNotRegisterPatch;
var
  Factory: TDextApplicationFactory<TObject>;
  Client: IDextTestHttpClient;
  Response: IDextTestHttpResponse;
  Db: TDbContext;
  Options: TDataApiOptions;
begin
  Db := FDb;
  Options := TDataApiOptions.Create;
  Options.Allow([amGet, amGetList, amPost, amPut, amDelete]);
  Factory := TDextApplicationFactory<TObject>.Create
    .WithConfigure(
      procedure(App: TWebApplication)
      begin
        TDataApiHandler.Map(App.Builder.Unwrap, TPatchItem, '/api/patch-items', Db, Options);
      end);
  try
    Client := Factory.CreateClient;
    Response := Client.PatchJson('/api/patch-items/1', '{"Name":"patched"}');
    Should(Response.StatusCode).Be(405);
    Should(ScalarText('SELECT name FROM patch_items WHERE id = 1')).Be('seed');
  finally
    Factory.Free;
  end;
end;

end.
