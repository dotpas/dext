{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{           Licensed under the Apache License, Version 2.0 (the "License"); }
{           you may not use this file except in compliance with the License.}
{           You may obtain a copy of the License at                         }
{                                                                           }
{               http://www.apache.org/licenses/LICENSE-2.0                  }
{                                                                           }
{           Unless required by applicable law or agreed to in writing,      }
{           software distributed under the License is distributed on an     }
{           "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND,    }
{           either express or implied. See the License for the specific     }
{           language governing permissions and limitations under the        }
{                                                                           }
{***************************************************************************}
unit DextUiDslTests;

{$I Dext.inc}
{$DEFINE DEXT_UI_VCL}

interface

uses
  System.SysUtils,
  System.TypInfo,
  Vcl.Forms,
  Vcl.Controls,
  Vcl.StdCtrls,
  Dext.Assertions,
  Dext.Testing,
  Dext.Testing.Attributes,
  Dext.DI.Interfaces,
  Dext.DI.Core,
  Dext.UI.Widgets,
  Dext.UI.Renderer,
  Dext.UI.Renderer.Vcl,
  Dext.UI.Renderer.Fmx,
  Dext.UI.Navigator.Dsl,
  Dext.UI.Extensions;

type
  [TestFixture('Dext UI DSL')]
  TDextUiDslTests = class
  public
    [Test]
    procedure Memory_RendersHelloAndListTree;
    [Test]
    procedure Memory_NestedRowColumn_DescribeStable;
    [Test]
    procedure Widget_FindByClickIdAndKey;
    [Test]
    procedure Widget_ParentOwnsChildren;
    [Test]
    procedure AddDextUI_Memory_ResolvesRenderer;
    [Test]
    procedure Vcl_MountsHelloListIntoForm;
    [Test]
    procedure Vcl_MountsRowAndNamedControls;
    [Test]
    procedure Fmx_BackendName_IsFmx;
    [Test]
    procedure NavDsl_Navigate_MountsMappedRoute;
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
    Dext.Assertions.Should(Desc.Contains('Text("Hello Dext")')).BeTrue;
    Dext.Assertions.Should(Desc.Contains('Alpha')).BeTrue;
    Dext.Assertions.Should(Desc.Contains('Button("Save"){save}')).BeTrue;
  finally
    Root.Free;
  end;
end;

procedure TDextUiDslTests.Memory_NestedRowColumn_DescribeStable;
var
  Root: TUiWidget;
  Renderer: IDextUiRenderer;
  Desc: string;
begin
  Root := TUiWidget.Column([
    TUiWidget.Row([
      TUiWidget.TextField('name', 'Ada'),
      TUiWidget.Button('OK', 'ok')
    ]),
    TUiWidget.Text('footer')
  ]);
  try
    Renderer := TMemoryUiRenderer.Create;
    Renderer.Mount(nil, Root);
    Desc := Renderer.Describe;
    Dext.Assertions.Should(Desc.Contains('Row')).BeTrue;
    Dext.Assertions.Should(Desc.Contains('TextField("Ada")[name]')).BeTrue;
    Dext.Assertions.Should(Desc.Contains('Button("OK"){ok}')).BeTrue;
    Dext.Assertions.Should(Desc.Contains('Text("footer")')).BeTrue;
  finally
    Root.Free;
  end;
end;

procedure TDextUiDslTests.Widget_FindByClickIdAndKey;
var
  Root: TUiWidget;
  Found: TUiWidget;
begin
  Root := TUiWidget.Column([
    TUiWidget.TextField('email', 'a@b.c'),
    TUiWidget.Row([
      TUiWidget.Button('Cancel', 'cancel'),
      TUiWidget.Button('Save', 'save')
    ])
  ]);
  try
    Found := Root.FindByClickId('save');
    Dext.Assertions.Should(Found <> nil).BeTrue;
    Dext.Assertions.Should(Found.Caption).Be('Save');
    Found := Root.FindByKey('email');
    Dext.Assertions.Should(Found <> nil).BeTrue;
    Dext.Assertions.Should(Found.Caption).Be('a@b.c');
    Dext.Assertions.Should(Root.FindByClickId('missing') = nil).BeTrue;
  finally
    Root.Free;
  end;
end;

procedure TDextUiDslTests.Widget_ParentOwnsChildren;
var
  Root: TUiWidget;
begin
  Root := TUiWidget.Column([
    TUiWidget.Text('one'),
    TUiWidget.Text('two')
  ]);
  Dext.Assertions.Should(Root.Children.Count).Be(2);
  Root.Free; // must free children without leak/AV
end;

procedure TDextUiDslTests.AddDextUI_Memory_ResolvesRenderer;
var
  Services: IServiceCollection;
  Provider: IServiceProvider;
  Renderer: IDextUiRenderer;
  Root: TUiWidget;
begin
  Services := TDextServiceCollection.Create;
  TDextUiServiceExtensions.AddDextUI(Services, TDextUiOptions.Default.UseMemory);
  Provider := Services.BuildServiceProvider;
  Renderer := Provider.GetServiceAsInterface(
    TServiceType.FromInterface(TypeInfo(IDextUiRenderer))) as IDextUiRenderer;
  Dext.Assertions.Should(Renderer <> nil).BeTrue;
  Dext.Assertions.Should(Renderer.BackendName).Be('memory');

  Root := HelloListTree;
  try
    Renderer.Mount(nil, Root);
    Dext.Assertions.Should(Renderer.Describe.Contains('Hello Dext')).BeTrue;
  finally
    Root.Free;
  end;
end;

procedure TDextUiDslTests.Vcl_MountsHelloListIntoForm;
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

function FindNamedControl(AParent: TWinControl; const AName: string): TControl;
var
  Index: Integer;
  Child: TControl;
begin
  Result := nil;
  if AParent = nil then
    Exit;
  for Index := 0 to AParent.ControlCount - 1 do
  begin
    Child := AParent.Controls[Index];
    if SameText(Child.Name, AName) then
      Exit(Child);
    if Child is TWinControl then
    begin
      Result := FindNamedControl(TWinControl(Child), AName);
      if Result <> nil then
        Exit;
    end;
  end;
end;

procedure TDextUiDslTests.Vcl_MountsRowAndNamedControls;
var
  Root: TUiWidget;
  Renderer: IDextUiRenderer;
  Host: TForm;
  EditCtrl: TControl;
  ButtonCtrl: TControl;
begin
  Root := TUiWidget.Column([
    TUiWidget.Row([
      TUiWidget.TextField('user', 'cesar'),
      TUiWidget.Button('Go', 'go')
    ])
  ]);
  Host := TForm.CreateNew(nil);
  try
    Host.Width := 480;
    Host.Height := 240;
    Host.HandleNeeded;
    Renderer := TVclUiRenderer.Create;
    Renderer.Mount(Host, Root);

    EditCtrl := FindNamedControl(Host, 'edt_user');
    ButtonCtrl := FindNamedControl(Host, 'btn_go');
    Dext.Assertions.Should(EditCtrl <> nil).BeTrue;
    Dext.Assertions.Should(EditCtrl is TEdit).BeTrue;
    Dext.Assertions.Should(TEdit(EditCtrl).Text).Be('cesar');
    Dext.Assertions.Should(ButtonCtrl <> nil).BeTrue;
    Dext.Assertions.Should(ButtonCtrl is TButton).BeTrue;
  finally
    Host.Free;
    Root.Free;
  end;
end;

procedure TDextUiDslTests.Fmx_BackendName_IsFmx;
var
  Renderer: IDextUiRenderer;
  Opts: TDextUiOptions;
  Services: IServiceCollection;
  Provider: IServiceProvider;
begin
  Renderer := TFmxUiRenderer.Create;
  Dext.Assertions.Should(Renderer.BackendName).Be('fmx');
  Services := TDextServiceCollection.Create;
  Opts := TDextUiOptions.Default.UseFmx;
  TDextUiServiceExtensions.AddDextUI(Services, Opts);
  Provider := Services.BuildServiceProvider;
  Renderer := Provider.GetServiceAsInterface(
    TServiceType.FromInterface(TypeInfo(IDextUiRenderer))) as IDextUiRenderer;
  Dext.Assertions.Should(Renderer <> nil).BeTrue;
  Dext.Assertions.Should(Renderer.BackendName).Be('fmx');
end;

procedure TDextUiDslTests.NavDsl_Navigate_MountsMappedRoute;
var
  Nav: TDextUiNavDsl;
  Renderer: IDextUiRenderer;
begin
  Renderer := TMemoryUiRenderer.Create;
  Nav := TDextUiNavDsl.Create(Renderer);
  try
    Nav.Map('/home',
      function: TUiWidget
      begin
        Result := TUiWidget.Text('HomeScreen');
      end);
    Dext.Assertions.Should(Nav.HasRoute('/home')).BeTrue;
    Dext.Assertions.Should(Nav.Navigate('/home')).BeTrue;
    Dext.Assertions.Should(Nav.LastRoute).Be('/home');
    Dext.Assertions.Should(Renderer.Describe.Contains('HomeScreen')).BeTrue;
    Dext.Assertions.Should(Nav.Navigate('/missing')).BeFalse;
  finally
    Nav.Free;
  end;
end;

end.
