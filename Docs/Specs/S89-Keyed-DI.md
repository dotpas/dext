# S89: Keyed Dependency Injection

**Status:** Done (local wave #7)  
**Depends on:** `Dext.DI`  
**Wave:** D

## Goal

Register and resolve multiple implementations of the same service type under distinct string keys (.NET 8 keyed services style).

## Scope (done)

- `TServiceDescriptor.ServiceKey` — done
- `AddKeyedSingleton` / `AddKeyedTransient` / `AddKeyedScoped` — done
- `GetKeyedService` / `GetKeyedServiceAsInterface` / `GetRequiredKeyedService` — done
- Fluent `TDextServices.AddKeyedSingleton` / `AddKeyedScoped` / `GetRequiredKeyedService` — done
- Unkeyed resolution ignores keyed registrations — done
- Attribute `[FromKeyedServices('key')]` on constructor parameters — done

## Deferred

- Non-string keys

## Acceptance

- [x] Two keyed singletons of the same interface resolve independently
- [x] Unkeyed `GetService` does not return keyed registrations
- [x] Empty key rejected at registration
- [x] Keyed scoped shares within a scope and isolates across scopes
- [x] `[FromKeyedServices]` injects the keyed registration into a constructor parameter
