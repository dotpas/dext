# S86: Dext.UI Multi-Renderer DSL

**Status:** Implementing (spike)  
**Depends on:** Existing `Dext.UI` (Navigator, Binding, MVVM); optional Skia  
**Wave:** E (spike)  
**See also:** [desktop-ui-roadmap.md](../roadmap/desktop-ui-roadmap.md), [EVOLUTION_2026.md](../roadmap/EVOLUTION_2026.md)

## Goal

Declarative UI tree (Flutter-inspired) with pluggable renderers: VCL, FMX, Skia, Web — evolving **inside** `Dext.UI`.

## Scope (spike / done)

- Widget primitives: `Column`, `Row`, `Text`, `Button`, `TextField`, `List` — done
- `IDextUiRenderer` — done
- `TMemoryUiRenderer` (tests / no VCL host required for DSL asserts) — done
- `TVclUiRenderer` mounts into `TWinControl` — done
- `AddDextUI` / `UseVcl` / `UseMemory` — done

## Deferred

- FMX / Skia / Web renderers
- Navigator integration of widget trees
- Runtime theme / layout constraints
- Project `{$DEFINE DEXT_UI_*}` package splits (documented; VCL remains in `Dext.UI.Core` for now)

## Non-goals

- Overnight replacement of the VCL designer
- Flutter-Web parity in v1
- Runtime swap VCL↔FMX in one EXE

## Acceptance (spike)

- [x] Same widget tree renders via memory renderer (hello + list)
- [x] Same widget tree mounts on VCL adapter into a panel
- [x] Memory renderer usable without a form host (package boundary still VCL for Core today)
