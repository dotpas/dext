unit Dext.Web.MapPatch.Tests;

interface

uses
  System.SysUtils,
  Dext.Testing.Attributes,
  Dext.Web.ModelBinding;

type
  // Id comes from the route, Status from the JSON body.
  TPatchStatusRequest = record
    [FromRoute('id')]
    Id: Integer;
    Status: string;
  end;

  // Body only: the id comes as a separate handler parameter.
  TPatchBody = record
    Status: string;
  end;

  /// <summary>
  ///   MapPatch maps HTTP PATCH with the same binding as MapPut: route and
  ///   body bound into one record, a result returned by the handler, and the
  ///   route registered with the PATCH verb, so PUT and GET on the same path
  ///   do not reach it.
  /// </summary>
  [TestFixture('MapPatch maps HTTP PATCH routes')]
  TMapPatchTests = class
  public
    [Test('PATCH with a route parameter and a JSON body returns Results.Ok')]
    procedure PatchRouteAndBody_ReturnsOk;
    [Test('MapPatch<T> (procedure handler) binds route and body')]
    procedure PatchProcedureHandler_BindsRequest;
    [Test('MapPatch with a static handler answers PATCH')]
    procedure PatchStaticHandler_Answers;
    [Test('PUT on a PATCH route does not match: 405, Allow lists PATCH')]
    procedure PutOnPatchRoute_Is405;
    [Test('GET on a PATCH route does not match: 405')]
    procedure GetOnPatchRoute_Is405;
    [Test('The route metadata shows the PATCH verb')]
    procedure RouteMetadata_ShowsPatch;
    [Test('MapPatch<T> records the request type for OpenAPI')]
    procedure RouteMetadata_RecordsRequestType;
    // The in-process test context used to drop the route parameters the
    // router handed it, so a [FromRoute] field kept its default.
    [Test('TDextApplicationFactory: route parameters reach the binder (PUT)')]
    procedure Factory_RouteParamsReachBinder;
    [Test('Result variant records the body type, not IResult as the response')]
    procedure RouteMetadata_ResultVariantRecordsBody;
    [Test('Two parameters: the record is the body, the route value is not')]
    procedure RouteMetadata_TwoArgsBodyIsTheRecord;
    [Test('Default CORS options allow PATCH')]
    procedure Cors_DefaultAllowsPatch;
  end;

implementation

uses
  System.TypInfo,
  Dext.Assertions,
  Dext.Web,
  Dext.Web.Interfaces,
  Dext.Web.Cors,
  Dext.Web.Results,
  Dext.Web.WebApplication,
  Dext.Testing.WebApplicationFactory;

const
  StatusPath = '/invoices/{id}/status';
  ProcPath = '/orders/{id}/status';
  StaticPath = '/static/patch';
  PutPath = '/put-baseline/{id}/status';
  TwoArgsPatchPath = '/two-args/{id}/status';
  TwoArgsPostPath = '/two-args-post/{id}/status';

var
  ProcRan: Boolean;
  ProcReceived: TPatchStatusRequest;
  Routes: TArray<TEndpointMetadata>;

function CreateFactory: TDextApplicationFactory<TObject>;
begin
  ProcRan := False;
  ProcReceived := Default(TPatchStatusRequest);
  Routes := nil;
  Result := TDextApplicationFactory<TObject>.Create
    .WithConfigure(
      procedure(App: TWebApplication)
      begin
        App.Builder.MapPatch<TPatchStatusRequest, IResult>(StatusPath,
          function(Req: TPatchStatusRequest): IResult
          begin
            Result := Results.Ok(Format('{"id":%d,"status":"%s"}', [Req.Id, Req.Status]));
          end);
        App.Builder.MapPut<TPatchStatusRequest, IResult>(PutPath,
          function(Req: TPatchStatusRequest): IResult
          begin
            Result := Results.Ok(Format('{"id":%d,"status":"%s"}', [Req.Id, Req.Status]));
          end);
        App.Builder.MapPatch<TPatchStatusRequest>(ProcPath,
          procedure(Req: TPatchStatusRequest)
          begin
            ProcRan := True;
            ProcReceived := Req;
          end);
        App.Builder.MapPatch(StaticPath,
          procedure(Ctx: IHttpContext)
          begin
            Ctx.Response.Write('static-patch');
          end);
        App.Builder.MapPatch<Integer, TPatchBody, IResult>(TwoArgsPatchPath,
          function(Id: Integer; Body: TPatchBody): IResult
          begin
            Result := Results.Ok(Body.Status);
          end);
        App.Builder.MapPost<Integer, TPatchBody>(TwoArgsPostPath,
          procedure(Id: Integer; Body: TPatchBody)
          begin
          end);
        Routes := App.GetApplicationBuilder.GetRoutes;
      end);
end;

function FindRoute(const APath: string; out ARoute: TEndpointMetadata): Boolean;
var
  R: TEndpointMetadata;
begin
  for R in Routes do
    if R.Path = APath then
    begin
      ARoute := R;
      Exit(True);
    end;
  Result := False;
end;

{ TMapPatchTests }

procedure TMapPatchTests.PatchRouteAndBody_ReturnsOk;
var
  Factory: TDextApplicationFactory<TObject>;
  Resp: IDextTestHttpResponse;
begin
  Factory := CreateFactory;
  try
    Resp := Factory.CreateClient.PatchJson('/invoices/7/status', '{"status":"Paid"}');
    Should(Resp.StatusCode).Be(200);
    Should(Resp.Body).Contain('"id":7');
    Should(Resp.Body).Contain('"status":"Paid"');
  finally
    Factory.Free;
  end;
end;

procedure TMapPatchTests.PatchProcedureHandler_BindsRequest;
var
  Factory: TDextApplicationFactory<TObject>;
  Resp: IDextTestHttpResponse;
begin
  Factory := CreateFactory;
  try
    Resp := Factory.CreateClient.PatchJson('/orders/12/status', '{"status":"Shipped"}');
    Should(Resp.StatusCode).BeLessThan(300);
    Should(ProcRan).BeTrue;
    Should(ProcReceived.Id).Be(12);
    Should(ProcReceived.Status).Be('Shipped');
  finally
    Factory.Free;
  end;
end;

procedure TMapPatchTests.PatchStaticHandler_Answers;
var
  Factory: TDextApplicationFactory<TObject>;
  Resp: IDextTestHttpResponse;
begin
  Factory := CreateFactory;
  try
    Resp := Factory.CreateClient.Patch(StaticPath);
    Should(Resp.StatusCode).Be(200);
    Should(Resp.Body).Be('static-patch');
  finally
    Factory.Free;
  end;
end;

procedure TMapPatchTests.PutOnPatchRoute_Is405;
var
  Factory: TDextApplicationFactory<TObject>;
  Resp: IDextTestHttpResponse;
begin
  Factory := CreateFactory;
  try
    Resp := Factory.CreateClient.PutJson('/invoices/7/status', '{"status":"Paid"}');
    Should(Resp.StatusCode).Be(405);
    Should(Resp.GetHeader('Allow')).Contain('PATCH');
  finally
    Factory.Free;
  end;
end;

procedure TMapPatchTests.GetOnPatchRoute_Is405;
var
  Factory: TDextApplicationFactory<TObject>;
  Resp: IDextTestHttpResponse;
begin
  Factory := CreateFactory;
  try
    Resp := Factory.CreateClient.Get('/invoices/7/status');
    Should(Resp.StatusCode).Be(405);
  finally
    Factory.Free;
  end;
end;

procedure TMapPatchTests.RouteMetadata_ShowsPatch;
var
  Factory: TDextApplicationFactory<TObject>;
  Route: TEndpointMetadata;
begin
  Factory := CreateFactory;
  try
    Factory.CreateClient;
    Should(FindRoute(StatusPath, Route)).BeTrue;
    Should(Route.Method).Be('PATCH');
    Should(FindRoute(StaticPath, Route)).BeTrue;
    Should(Route.Method).Be('PATCH');
  finally
    Factory.Free;
  end;
end;

procedure TMapPatchTests.RouteMetadata_RecordsRequestType;
var
  Factory: TDextApplicationFactory<TObject>;
  Route: TEndpointMetadata;
begin
  Factory := CreateFactory;
  try
    Factory.CreateClient;
    Should(FindRoute(ProcPath, Route)).BeTrue;
    Should(Route.Method).Be('PATCH');
    Should(Route.RequestType = TypeInfo(TPatchStatusRequest)).BeTrue;
  finally
    Factory.Free;
  end;
end;

procedure TMapPatchTests.Factory_RouteParamsReachBinder;
var
  Factory: TDextApplicationFactory<TObject>;
  Resp: IDextTestHttpResponse;
begin
  Factory := CreateFactory;
  try
    Resp := Factory.CreateClient.PutJson('/put-baseline/31/status', '{"status":"Open"}');
    Should(Resp.StatusCode).Be(200);
    Should(Resp.Body).Contain('"id":31');
  finally
    Factory.Free;
  end;
end;

procedure TMapPatchTests.RouteMetadata_ResultVariantRecordsBody;
var
  Factory: TDextApplicationFactory<TObject>;
  Route: TEndpointMetadata;
begin
  Factory := CreateFactory;
  try
    Factory.CreateClient;
    Should(FindRoute(StatusPath, Route)).BeTrue;
    Should(Route.RequestType = TypeInfo(TPatchStatusRequest)).BeTrue;
    Should(Route.ResponseType = nil).BeTrue;
    Should(FindRoute(PutPath, Route)).BeTrue;
    Should(Route.RequestType = TypeInfo(TPatchStatusRequest)).BeTrue;
  finally
    Factory.Free;
  end;
end;

procedure TMapPatchTests.RouteMetadata_TwoArgsBodyIsTheRecord;
var
  Factory: TDextApplicationFactory<TObject>;
  Route: TEndpointMetadata;
begin
  Factory := CreateFactory;
  try
    Factory.CreateClient;
    Should(FindRoute(TwoArgsPatchPath, Route)).BeTrue;
    Should(Route.RequestType = TypeInfo(TPatchBody)).BeTrue;
    Should(FindRoute(TwoArgsPostPath, Route)).BeTrue;
    Should(Route.RequestType = TypeInfo(TPatchBody)).BeTrue;
  finally
    Factory.Free;
  end;
end;

procedure TMapPatchTests.Cors_DefaultAllowsPatch;
var
  Options: TCorsOptions;
  Method: string;
  Found: Boolean;
begin
  Options := TCorsOptions.Create;
  Found := False;
  for Method in Options.AllowedMethods do
    if Method = 'PATCH' then
      Found := True;
  Should(Found).BeTrue;
end;

end.
