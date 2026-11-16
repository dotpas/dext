# DSL multi-renderer de UI (S86)

Árvores de widgets declarativas com backends plugáveis. Spike: memória (testes) + VCL.

```pascal
uses Dext.UI;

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

TDextUiServiceExtensions.AddDextUI(Services, TDextUiOptions.Default.UseVcl);
```

| Backend | Classe | Status |
|---------|--------|--------|
| Memory | `TMemoryUiRenderer` | Spike |
| VCL | `TVclUiRenderer` | Spike |
| FMX / Skia / Web | — | Adiado |

Ver [S86](../../Specs/S86-Dext-UI-DSL.md).
