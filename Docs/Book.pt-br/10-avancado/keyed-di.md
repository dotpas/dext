# Keyed DI (S89)

Registre várias implementações do mesmo serviço sob chaves string.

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

Scoped keyed compartilha uma instância por `CreateScope` e isola entre escopos.

Injeção no construtor pode pedir a chave com `[FromKeyedServices('memory')]` no parâmetro. `GetService` sem chave nunca devolve registros keyed.

Ver [S89](../../Specs/S89-Keyed-DI.md).
