# Multi-Renderer UI DSL (S86)

Declarative widget trees with pluggable backends. Product slice: **memory** (tests/headless) + **VCL**.

## Hello + list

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
    Renderer := TMemoryUiRenderer.Create; // or TVclUiRenderer
    Renderer.Mount(HostPanel, Root);      // HostPanel: TWinControl for VCL
    // Root is still owned by you — Free it when done
  finally
    Root.Free;
  end;
end;
```

## DI registration

```pascal
TDextUiServiceExtensions.AddDextUI(Services, TDextUiOptions.Default.UseVcl);
// or .UseMemory for headless / tests
```

`Dext.UI.Core` defines `DEXT_UI_VCL` and ships the VCL adapter. FMX/Skia/Web are **not** linked by this package — they need their own defines/packages later.

## Backends

| Backend | Class | Status |
|---------|-------|--------|
| Memory | `TMemoryUiRenderer` | Product (tests / headless) |
| VCL | `TVclUiRenderer` | Product (`DEXT_UI_VCL`) |
| FMX / Skia / Web | — | Deferred |

Tree helpers: `Root.FindByClickId('save')`, `Root.FindByKey('email')`.

See [S86](../../Specs/S86-Dext-UI-DSL.md).
