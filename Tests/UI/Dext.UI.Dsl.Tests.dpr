program DextUIDSLTestsApp;

{$APPTYPE CONSOLE}

{$DEFINE DEXT_UI_VCL}

uses
  System.SysUtils,
  Vcl.Forms,
  Dext.Testing,
  Dext.Testing.Fluent,
  Dext.UI.Widgets in '..\..\Sources\UI\Dext.UI.Widgets.pas',
  Dext.UI.Renderer in '..\..\Sources\UI\Dext.UI.Renderer.pas',
  Dext.UI.Renderer.Vcl in '..\..\Sources\UI\Dext.UI.Renderer.Vcl.pas',
  Dext.UI.Renderer.Fmx in '..\..\Sources\UI\Dext.UI.Renderer.Fmx.pas',
  Dext.UI.Navigator.Dsl in '..\..\Sources\UI\Dext.UI.Navigator.Dsl.pas',
  Dext.UI.Extensions in '..\..\Sources\UI\Dext.UI.Extensions.pas',
  DextUiDslTests in 'DextUiDslTests.pas';

begin
  ReportMemoryLeaksOnShutdown := True;
  Application.Initialize;
  try
    RunTests(ConfigureTests
      .Verbose
      .RegisterFixtures([
        TDextUiDslTests
      ])
    );
  except
    on E: Exception do
      Writeln(E.ClassName, ': ', E.Message);
  end;
end.
