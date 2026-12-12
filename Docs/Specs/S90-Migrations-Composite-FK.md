# S90: Migrations Composite Foreign Keys

**Status:** Implementing  
**Depends on:** `Dext.Entity.Migrations`  
**Wave:** D

## Goal

Close the Builder/Generator gap for multi-column foreign keys. Dialect SQL already joined column arrays; the fluent API and Pascal codegen only emitted the first column.

## Scope (done)

- `TTableBuilder.ForeignKey(..., array of string, ...)` — done
- `TSchemaBuilder.AddForeignKey(..., array of string, ...)` — done
- `TMigrationGenerator` emits array overload (no more “Unsupported composite FK”) — done
- Length mismatch rejected at build time — done

## Deferred

- Fluent `OnDelete` / `OnUpdate` on composite overload
- Auto-discovery of composite FKs from entity attributes in Differ

## Acceptance

- [x] Composite FK stored with all columns on the operation
- [x] Generated migration unit calls `AddForeignKey` with column arrays
- [x] SQLite dialect SQL lists every local and referenced column
