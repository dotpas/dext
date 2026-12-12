# UI DSL multi-renderer (S86)

Árvores de widgets declarativas com backends plugáveis. Fatia de produto: **memory** (testes/headless) + **VCL**.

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
    Renderer := TMemoryUiRenderer.Create; // ou TVclUiRenderer
    Renderer.Mount(HostPanel, Root);      // HostPanel: TWinControl no VCL
  finally
    Root.Free;
  end;
end;
```

## Registro DI

```pascal
TDextUiServiceExtensions.AddDextUI(Services, TDextUiOptions.Default.UseVcl);
// ou .UseMemory para headless / testes
```

`Dext.UI.Core` define `DEXT_UI_VCL` e inclui o adapter VCL. FMX/Skia/Web **não** entram neste pacote.

## Backends

| Backend | Classe | Status |
|---------|--------|--------|
| Memory | `TMemoryUiRenderer` | Produto (testes / headless) |
| VCL | `TVclUiRenderer` | Produto (`DEXT_UI_VCL`) |
| FMX / Skia / Web | — | Adiado |

Helpers: `Root.FindByClickId('save')`, `Root.FindByKey('email')`.

Ver [S86](../../Specs/S86-Dext-UI-DSL.md).
