unit Dext.Web.MapControllersExplicit.Tests;

interface

uses
  System.SysUtils,
  Dext.Testing.Attributes,
  Dext.Web.Interfaces,
  Dext.Web.Routing.Attributes;

type
  [ApiController, Route('/explicit-listed')]
  TExplicitListedController = class
  public
    [HttpGet, Route('/ping')]
    procedure Ping(const Ctx: IHttpContext);
  end;

  [ApiController, Route('/explicit-unlisted')]
  TExplicitUnlistedController = class
  public
    [HttpGet, Route('/ping')]
    procedure Ping(const Ctx: IHttpContext);
  end;

  /// A plain class: listed by mistake, it is not a controller and has no
  /// route.
  TExplicitNoRoutes = class
  end;

  /// <summary>
  ///   MapControllers with a list publishes only the listed controllers: a
  ///   controller linked into the program but not listed gets no route, so
  ///   its paths answer 404. MapControllers without arguments keeps
  ///   publishing every controller found, as before.
  /// </summary>
  [TestFixture('MapControllers with an explicit list of controllers')]
  TMapControllersExplicitTests = class
  public
    [Test('Scanner with a list finds only the listed controllers')]
    procedure Scanner_WithList_FindsOnlyListed;
    [Test('Scanner without a list still finds every controller')]
    procedure Scanner_WithoutList_FindsAll;
    [Test('MapControllers([...]): a listed controller answers')]
    procedure MapList_Listed_Answers;
    [Test('MapControllers([...]): a controller not listed answers 404')]
    procedure MapList_Unlisted_Is404;
    [Test('MapControllers([]): an empty list publishes no controller')]
    procedure MapEmptyList_PublishesNone;
    [Test('MapControllers: without a list both controllers answer (unchanged)')]
    procedure MapAll_BothAnswer;
    [Test('MapControllers([A]) then MapControllers([B]): both answer')]
    procedure MapTwoLists_BothAnswer;
    [Test('Scanner reports a listed class that got no route')]
    procedure Scanner_ListedWithoutRoutes_IsReported;
  end;

implementation

uses
  Dext.Assertions,
  Dext.DI.Interfaces,
  Dext.Web,
  Dext.Web.Builder,
  Dext.Web.ControllerScanner,
  Dext.Web.WebApplication,
  Dext.Testing.WebApplicationFactory;

{ TExplicitListedController }

procedure TExplicitListedController.Ping(const Ctx: IHttpContext);
begin
  Ctx.Response.Write('listed');
end;

{ TExplicitUnlistedController }

procedure TExplicitUnlistedController.Ping(const Ctx: IHttpContext);
begin
  Ctx.Response.Write('unlisted');
end;

function ContainsController(const AControllers: TArray<TControllerInfo>;
  AClass: TClass): Boolean;
var
  Info: TControllerInfo;
begin
  Result := False;
  for Info in AControllers do
    if Info.RttiType.IsInstance and (Info.RttiType.AsInstance.MetaclassType = AClass) then
      Exit(True);
end;

type
  TMapMode = (mmAll, mmListed, mmEmpty, mmTwoLists);

function CreateFactory(AMode: TMapMode): TDextApplicationFactory<TObject>;
begin
  // DI knows every controller; only the routes depend on the list.
  Result := TDextApplicationFactory<TObject>.Create
    .WithTestServices(
      procedure(Services: TDextServices)
      begin
        Services.AddControllers;
      end)
    .WithConfigure(
      procedure(App: TWebApplication)
      begin
        case AMode of
          mmAll:
            App.MapControllers;
          mmListed:
            App.MapControllers([TExplicitListedController]);
          mmEmpty:
            App.MapControllers([]);
          mmTwoLists:
            begin
              // The routes of the first list must keep working after the
              // second call.
              App.MapControllers([TExplicitListedController]);
              App.MapControllers([TExplicitUnlistedController]);
            end;
        end;
      end);
end;

{ TMapControllersExplicitTests }

procedure TMapControllersExplicitTests.Scanner_WithList_FindsOnlyListed;
var
  Scanner: IControllerScanner;
  Found: TArray<TControllerInfo>;
begin
  Scanner := TControllerScanner.Create([TExplicitListedController]);
  Found := Scanner.FindControllers;
  Should(Length(Found)).Be(1);
  Should(ContainsController(Found, TExplicitListedController)).BeTrue;
  Should(ContainsController(Found, TExplicitUnlistedController)).BeFalse;
end;

procedure TMapControllersExplicitTests.Scanner_WithoutList_FindsAll;
var
  Scanner: IControllerScanner;
  Found: TArray<TControllerInfo>;
begin
  Scanner := TControllerScanner.Create;
  Found := Scanner.FindControllers;
  Should(ContainsController(Found, TExplicitListedController)).BeTrue;
  Should(ContainsController(Found, TExplicitUnlistedController)).BeTrue;
end;

procedure TMapControllersExplicitTests.MapList_Listed_Answers;
var
  Factory: TDextApplicationFactory<TObject>;
  Resp: IDextTestHttpResponse;
begin
  Factory := CreateFactory(mmListed);
  try
    Resp := Factory.CreateClient.Get('/explicit-listed/ping');
    Should(Resp.StatusCode).Be(200);
    Should(Resp.Body).Be('listed');
  finally
    Factory.Free;
  end;
end;

procedure TMapControllersExplicitTests.MapList_Unlisted_Is404;
var
  Factory: TDextApplicationFactory<TObject>;
begin
  Factory := CreateFactory(mmListed);
  try
    Should(Factory.CreateClient.Get('/explicit-unlisted/ping').StatusCode).Be(404);
  finally
    Factory.Free;
  end;
end;

procedure TMapControllersExplicitTests.MapEmptyList_PublishesNone;
var
  Factory: TDextApplicationFactory<TObject>;
  Client: IDextTestHttpClient;
begin
  Factory := CreateFactory(mmEmpty);
  try
    Client := Factory.CreateClient;
    Should(Client.Get('/explicit-listed/ping').StatusCode).Be(404);
    Should(Client.Get('/explicit-unlisted/ping').StatusCode).Be(404);
  finally
    Factory.Free;
  end;
end;

procedure TMapControllersExplicitTests.MapAll_BothAnswer;
var
  Factory: TDextApplicationFactory<TObject>;
  Client: IDextTestHttpClient;
begin
  Factory := CreateFactory(mmAll);
  try
    Client := Factory.CreateClient;
    Should(Client.Get('/explicit-listed/ping').StatusCode).Be(200);
    Should(Client.Get('/explicit-unlisted/ping').StatusCode).Be(200);
  finally
    Factory.Free;
  end;
end;

procedure TMapControllersExplicitTests.MapTwoLists_BothAnswer;
var
  Factory: TDextApplicationFactory<TObject>;
  Client: IDextTestHttpClient;
  Resp: IDextTestHttpResponse;
begin
  Factory := CreateFactory(mmTwoLists);
  try
    Client := Factory.CreateClient;
    Resp := Client.Get('/explicit-listed/ping');
    Should(Resp.StatusCode).Be(200);
    Should(Resp.Body).Be('listed');
    Resp := Client.Get('/explicit-unlisted/ping');
    Should(Resp.StatusCode).Be(200);
    Should(Resp.Body).Be('unlisted');
  finally
    Factory.Free;
  end;
end;

procedure TMapControllersExplicitTests.Scanner_ListedWithoutRoutes_IsReported;
var
  Scanner: TControllerScanner;
  ScannerRef: IControllerScanner;
  Unrouted: TArray<TClass>;
begin
  Scanner := TControllerScanner.Create([TExplicitListedController, TExplicitNoRoutes]);
  ScannerRef := Scanner;
  Should(ScannerRef.RegisterRoutes(TApplicationBuilder.Create(nil))).Be(1);
  Unrouted := Scanner.UnroutedControllers;
  Should(Length(Unrouted)).Be(1);
  Should(Unrouted[0] = TExplicitNoRoutes).BeTrue;
end;

end.
