# S89: Keyed Dependency Injection

**Status:** Implementing (MVP)  
**Depends on:** `Dext.DI`  
**Wave:** D

## Goal

Register and resolve multiple implementations of the same service type under distinct string keys (.NET 8 keyed services style).

## Scope (done)

- `TServiceDescriptor.ServiceKey` — done
- `AddKeyedSingleton` / `AddKeyedTransient` — done
- `GetKeyedService` / `GetKeyedServiceAsInterface` / `GetRequiredKeyedService` — done
- Fluent `TDextServices.AddKeyedSingleton` / `GetRequiredKeyedService` — done
- Unkeyed resolution ignores keyed registrations — done

## Deferred

- Keyed scoped lifetime
- Attribute `[FromKeyedServices]` constructor injection
- Non-string keys

## Acceptance

- [x] Two keyed singletons of the same interface resolve independently
- [x] Unkeyed `GetService` does not return keyed registrations
- [x] Empty key rejected at registration
