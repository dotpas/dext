{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
unit DextUiDslTests;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  Vcl.Forms,
  Dext.Assertions,
  Dext.Testing,
  Dext.Testing.Attributes,
  Dext.UI.Widgets,
  Dext.UI.Renderer,
  Dext.UI.Renderer.Vcl;

type
  [TestFixture('Dext UI DSL')]
  TDextUiDslTests = class
  public
    [Test]
    procedure Memory_RendersHelloAndListTree;
    [Test]
    procedure Vcl_MountsControlsIntoPanel;
  end;

implementation

function HelloListTree: TUiWidget;
begin
  Result := TUiWidget.Column([
    TUiWidget.Text('Hello Dext'),
    TUiWidget.List(['Alpha', 'Beta', 'Gamma']),
    TUiWidget.Button('Save', 'save')
  ]);
end;

{ TDextUiDslTests }

procedure TDextUiDslTests.Memory_RendersHelloAndListTree;
var
  Root: TUiWidget;
  Renderer: IDextUiRenderer;
  Desc: string;
begin
  Root := HelloListTree;
  try
    Renderer := TMemoryUiRenderer.Create;
    Renderer.Mount(nil, Root);
    Desc := Renderer.Describe;
    Dext.Assertions.Should(Renderer.BackendName).Be('memory');
    Dext.Assertions.Should(Desc.Contains('Column')).BeTrue;
    Dext.Assertions.Should(Desc.Contains('Hello Dext')).BeTrue;
    Dext.Assertions.Should(Desc.Contains('Alpha')).BeTrue;
    Dext.Assertions.Should(Desc.Contains('Button')).BeTrue;
  finally
    Root.Free;
  end;
end;

procedure TDextUiDslTests.Vcl_MountsControlsIntoPanel;
var
  Root: TUiWidget;
  Renderer: IDextUiRenderer;
  Host: TForm;
begin
  Root := HelloListTree;
  Host := TForm.CreateNew(nil);
  try
    Host.Width := 420;
    Host.Height := 320;
    Host.HandleNeeded;
    Renderer := TVclUiRenderer.Create;
    Renderer.Mount(Host, Root);
    Dext.Assertions.Should(Renderer.BackendName).Be('vcl');
    Dext.Assertions.Should(Host.ControlCount > 0).BeTrue;
  finally
    Host.Free;
    Root.Free;
  end;
end;

end.
