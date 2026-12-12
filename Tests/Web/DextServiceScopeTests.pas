{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
unit DextServiceScopeTests;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  Dext.Assertions,
  Dext.Testing,
  Dext.Testing.Attributes,
  Dext.DI.Interfaces,
  Dext.DI.Core,
  Dext.Web.Interfaces,
  Dext.Web.ServiceScope,
  Dext.DI.Middleware,
  Dext.Web.Mocks;

type
  [TestFixture('Web Service Scope')]
  TDextServiceScopeTests = class
  public
    [Test]
    procedure Middleware_StashesScopeInItems;
  end;

implementation

{ TDextServiceScopeTests }

procedure TDextServiceScopeTests.Middleware_StashesScopeInItems;
var
  Root: IServiceCollection;
  Provider: IServiceProvider;
  Ctx: IHttpContext;
  Mw: TServiceScopeMiddleware;
  Seen: Boolean;
  Scope: IServiceScope;
begin
  Root := TDextServiceCollection.Create;
  Provider := Root.BuildServiceProvider;
  Ctx := TMockFactory.CreateHttpContextWithServices('/', Provider);
  Mw := TServiceScopeMiddleware.Create;
  Seen := False;
  try
    Mw.Invoke(Ctx,
      procedure(AContext: IHttpContext)
      begin
        Seen := THttpContextServiceScope.TryGet(AContext, Scope);
        Dext.Assertions.Should(Seen).BeTrue;
        Dext.Assertions.Should(Scope <> nil).BeTrue;
        Dext.Assertions.Should(AContext.Services <> nil).BeTrue;
      end);
  finally
    Mw.Free;
  end;
  Dext.Assertions.Should(Seen).BeTrue;
  Dext.Assertions.Should(THttpContextServiceScope.TryGet(Ctx, Scope)).BeFalse;
end;

end.
