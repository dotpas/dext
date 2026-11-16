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

Helpers fluentes: `AddKeyedSingleton<I,T>(Key)`, `GetRequiredKeyedService<I>(Provider, Key)`.

`GetService` sem chave nunca devolve registros keyed. Scoped keyed e atributos `[FromKeyedServices]` estão adiados.

Ver [S89](../../Specs/S89-Keyed-DI.md).
