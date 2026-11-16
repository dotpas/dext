# Multi-Renderer UI DSL (S86)

Declarative widget trees with pluggable backends. Spike: memory (tests) + VCL.

```pascal
uses Dext.UI;

Root := TUiWidget.Column([
  TUiWidget.Text('Hello Dext'),
  TUiWidget.List(['Alpha', 'Beta']),
  TUiWidget.Button('Save', 'save')
]);
try
  Renderer := TMemoryUiRenderer.Create; // or TVclUiRenderer
  Renderer.Mount(HostPanel, Root);      // HostPanel: TWinControl for VCL
finally
  Root.Free;
end;

TDextUiServiceExtensions.AddDextUI(Services, TDextUiOptions.Default.UseVcl);
```

| Backend | Class | Status |
|---------|-------|--------|
| Memory | `TMemoryUiRenderer` | Spike |
| VCL | `TVclUiRenderer` | Spike |
| FMX / Skia / Web | — | Deferred |

See [S86](../../Specs/S86-Dext-UI-DSL.md).
