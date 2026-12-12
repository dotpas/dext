# Keyed DI (S89)

Register multiple implementations of the same service under string keys.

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

Constructor injection can request a key with `[FromKeyedServices('memory')]` on the parameter. Unkeyed `GetService` never returns keyed registrations.

See [S89](../../Specs/S89-Keyed-DI.md).
