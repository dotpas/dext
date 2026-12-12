# UI DSL multi-renderer (S86)

Árvores de widgets declarativas com backends plugáveis. Fatia de produto: **memory** (testes/headless), **VCL**, mais unidades **FMX / Skia / Web** selecionáveis por options.

## Hello + lista

```pascal
uses Dext.UI;

var
  Root: TUiWidget;
  Renderer: IDextUiRenderer;
begin
  Root := TUiWidget.Column([
    TUiWidget.Text('Hello Dext'),
    TUiWidget.List(['Alpha', 'Beta']),
    TUiWidget.Button('Save', 'save')
  ]);
  try
    Renderer := TMemoryUiRenderer.Create; // ou TVclUiRenderer / FMX / Skia / Web
    Renderer.Mount(HostPanel, Root);      // HostPanel: TWinControl no VCL
    // Root continua seu — Free quando terminar
  finally
    Root.Free;
  end;
end;
```

## Registro DI

```pascal
TDextUiServiceExtensions.AddDextUI(Services, TDextUiOptions.Default.UseVcl);
// ou .UseMemory / .UseFmx / .UseSkia / .UseWeb
```

`UseVcl` exige `DEXT_UI_VCL` (o pacote Dext.UI.Core define). FMX / Skia / Web definem `BackendName` nas próprias units sem linkar FireMonkey no Core.

## Backends

| Backend | Classe / option | Status |
|---------|-----------------|--------|
| Memory | `TMemoryUiRenderer` / `UseMemory` | Produto (testes / headless) |
| VCL | `TVclUiRenderer` / `UseVcl` | Produto (`DEXT_UI_VCL`) |
| FMX | `UseFmx` → unit renderer FMX | Scaffold (sem link FireMonkey no Core) |
| Skia | `UseSkia` | Scaffold renderer |
| Web | `UseWeb` | Scaffold renderer |

Helpers da árvore: `Root.FindByClickId('save')`, `Root.FindByKey('email')`.

## Navigator DSL

Mapeie rotas para factories de widgets e monte pelo renderer ativo:

```pascal
uses Dext.UI; // TDextUiNavDsl

Nav := TDextUiNavDsl.Create(Renderer);
Nav.Map('/home',
  function: TUiWidget
  begin
    Result := TUiWidget.Text('Home');
  end);
Nav.Navigate('/home', HostPanel);
```

Complementa `TNavigator` para telas UI DSL (`Map` → factory → `Mount`).

## Service scope na requisição (hosts web)

Quando o mesmo processo hospeda HTTP, chame `UseServiceScope` cedo para handlers resolverem serviços scoped em `Items['dext.serviceScope']` via `THttpContextServiceScope` — ver [Service scope](../02-framework-web/service-scope.md).

Ver [S86](../../Specs/S86-Dext-UI-DSL.md).
