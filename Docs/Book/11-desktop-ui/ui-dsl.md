# Multi-Renderer UI DSL (S86)

Declarative widget trees with pluggable backends. Product slice: **memory** (tests/headless), **VCL**, plus **FMX / Skia / Web** renderer units selectable via options.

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
    Renderer := TMemoryUiRenderer.Create; // or TVclUiRenderer / FMX / Skia / Web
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
// or .UseMemory / .UseFmx / .UseSkia / .UseWeb
```

`UseVcl` requires `DEXT_UI_VCL` (the Dext.UI.Core package defines it). FMX / Skia / Web set `BackendName` through their renderer units without linking FireMonkey into Core.

## Backends

| Backend | Class / option | Status |
|---------|----------------|--------|
| Memory | `TMemoryUiRenderer` / `UseMemory` | Product (tests / headless) |
| VCL | `TVclUiRenderer` / `UseVcl` | Product (`DEXT_UI_VCL`) |
| FMX | `UseFmx` → FMX renderer unit | Scaffold (no FireMonkey link in Core) |
| Skia | `UseSkia` | Scaffold renderer |
| Web | `UseWeb` | Scaffold renderer |

Tree helpers: `Root.FindByClickId('save')`, `Root.FindByKey('email')`.

## Navigator DSL

Map routes to widget factories and mount through the active renderer:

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

Complements `TNavigator` for UI DSL screens (`Map` → factory → `Mount`).

## Request service scope (web hosts)

When the same process hosts HTTP, call `UseServiceScope` early so handlers resolve scoped services from `Items['dext.serviceScope']` via `THttpContextServiceScope` — see [Service scope](../02-web-framework/service-scope.md).

See [S86](../../Specs/S86-Dext-UI-DSL.md).
