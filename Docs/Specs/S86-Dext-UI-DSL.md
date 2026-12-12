# S86: Dext.UI Multi-Renderer DSL

**Status:** Implementing (product slice: contract + memory + VCL)  
**Depends on:** Existing `Dext.UI` (Navigator, Binding, MVVM); optional Skia  
**Wave:** E  
**See also:** [desktop-ui-roadmap.md](../roadmap/desktop-ui-roadmap.md), [EVOLUTION_2026.md](../roadmap/EVOLUTION_2026.md)

## Goal

Declarative UI tree (Flutter-inspired) with pluggable renderers: VCL, FMX, Skia, Web — evolving **inside** `Dext.UI`, coexisting with RAD / EntityDataSet.

## Architecture

```
Widget tree / DSL
       │
 IDextUiRenderer
   ├── Memory  (tests / headless — always available)
   ├── VCL     (DEXT_UI_VCL — Dext.UI.Core)
   ├── FMX     (deferred — separate package/define)
   ├── Skia    (deferred)
   └── Web     (deferred)
```

## Setup decision

- Project selects backend via `{$DEFINE DEXT_UI_VCL}` (set by `Dext.UI.Core`) / package reference
- Plus `TDextUiServiceExtensions.AddDextUI(Services, Options.UseVcl)` (etc.) for DI registration
- **Not a goal:** runtime swap VCL↔FMX in one EXE
- Skia is the long-term single-engine path; VCL/FMX are native control adapters
- Unused FMX/Skia/Web backends are **not** linked by `Dext.UI.Core`

## Product slice (this pass)

| Piece | Location |
| :--- | :--- |
| Primitives | `Dext.UI.Widgets` — Column, Row, Text, Button, TextField, List + FindByClickId/Key |
| Contract + memory | `Dext.UI.Renderer` — `IDextUiRenderer`, `TMemoryUiRenderer` |
| VCL adapter | `Dext.UI.Renderer.Vcl` — requires `DEXT_UI_VCL` |
| DI | `Dext.UI.Extensions` — `AddDextUI` / `UseMemory` / `UseVcl` |
| Package | `Dext.UI.Core` defines `DEXT_UI_VCL` and contains the units above |
| Tests | `Tests/UI/Dext.UI.Dsl.Tests` |
| Book | `Docs/Book/11-desktop-ui/ui-dsl.md` |

## Phases

1. ~~Contract + primitives + memory renderer~~  
2. ~~VCL renderer (ERP majority)~~  
3. FMX  
4. Skia  
5. Web (templates/HTMX/canvas — humble)  
6. Deeper Navigator integration for DSL screens  

## Non-goals

- Overnight replacement of the VCL designer
- Flutter-Web parity in v1
- FMX/Skia in this package

## Acceptance

- [x] Same widget tree renders on memory + VCL for a hello + list screen
- [x] Unused FMX/Skia/Web not required to link (`DEXT_UI_VCL` package boundary documented)
- [x] Book + skill cover the product slice
- [ ] FMX / Skia / Web renderers
- [ ] Full Navigator route ↔ widget tree binding
