# Keyed DI (S89)

Registre várias implementações do mesmo serviço sob chaves (string ou inteiro).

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

Helpers fluentes: `AddKeyedSingleton<I,T>(Key)`, `AddKeyedScoped<I,T>(Key)`, `GetRequiredKeyedService<I>(Provider, Key)`.

Keyed scoped compartilha uma instância por `CreateScope` e isola entre scopes.

## Injeção no construtor

```pascal
constructor TOrderService.Create(
  [FromKeyedServices('memory')] const ACache: ICache);
```

Chaves inteiras usam o overload `[FromKeyedServices(42)]` (codificadas como `i:N` internamente). `GetService` sem chave nunca devolve registros keyed.

Ver [S89](../../Specs/S89-Keyed-DI.md).
