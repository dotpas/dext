# Keyed DI (S89)

Register multiple implementations of the same service under keys (string or integer).

```pascal
Services
  .Collection.AddKeyedSingleton(
    TServiceType.FromInterface(TypeInfo(ICache)), 'memory', nil,
    function(P: IServiceProvider): TObject
    begin
      Result := TMemoryCache.Create;
    end);

Cache := TDextServices.GetRequiredKeyedService<ICache>(Provider, 'memory');
```

Fluent helpers: `AddKeyedSingleton<I,T>(Key)`, `AddKeyedScoped<I,T>(Key)`, `GetRequiredKeyedService<I>(Provider, Key)`.

Keyed scoped shares one instance per `CreateScope` and isolates across scopes.

## Constructor injection

```pascal
constructor TOrderService.Create(
  [FromKeyedServices('memory')] const ACache: ICache);
```

Integer keys use the overload `[FromKeyedServices(42)]` (encoded as `i:N` internally). Unkeyed `GetService` never returns keyed registrations.

See [S89](../../Specs/S89-Keyed-DI.md).
