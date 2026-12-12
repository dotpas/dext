# S86: Dext.UI Multi-Renderer DSL

**Status:** Draft  
**Depends on:** Existing `Dext.UI` (Navigator, Binding, MVVM); optional Skia  
**Wave:** E (spike); may advance from parallel UI design chat  
**See also:** [desktop-ui-roadmap.md](../roadmap/desktop-ui-roadmap.md), [EVOLUTION_2026.md](../roadmap/EVOLUTION_2026.md)

## Goal

Declarative UI tree (Flutter-inspired) with pluggable renderers: VCL, FMX, Skia, Web — evolving **inside** `Dext.UI`, coexisting with RAD / EntityDataSet.

## Architecture

```
Widget tree / DSL
       │
 IDextUiRenderer
   ├── VCL
   ├── FMX
   ├── Skia
   └── Web
```

## Setup decision

- Project selects backend via `{$DEFINE DEXT_UI_VCL|FMX|SKIA|WEB}` / package reference
- Plus `services.AddDextUI.UseVcl` (etc.) for DI registration
- **Not a goal:** runtime swap VCL↔FMX in one EXE
- Skia is the long-term single-engine path; VCL/FMX are native control adapters

## Phases

1. Contract + primitives (Column, Row, Text, Button, TextField, List) + Navigator integration  
2. VCL renderer (ERP majority)  
3. FMX  
4. Skia  
5. Web (templates/HTMX/canvas — humble)  

## Non-goals

- Overnight replacement of the VCL designer
- Flutter-Web parity in v1

## Acceptance (spike)

- [ ] Same widget tree renders on VCL adapter for a hello + list screen
- [ ] Unused renderer not required to link (define/package boundary documented)
