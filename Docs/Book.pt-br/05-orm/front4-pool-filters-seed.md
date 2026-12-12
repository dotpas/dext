# Pool de DbContext, filtros nomeados, interceptors de comando e AutoSeed (Front 4)

Wiring local do ORM que fecha os gaps do Front 4: reutilizar contexts no FastPath, desligar filtros nomeados seletivamente, observar comandos SQL e semear no startup.

## AddDbContextPool

Registra um singleton `IDextPool<TContext>` (S58). Prefira para `MapFast` / alto RPS; mantenha `AddDbContext` para requests com escopo normal.

```pascal
App.Services.AddDbContextPool<TAppDbContext>(
  procedure(O: TDbContextOptions)
  begin
    O.UseSQLite('app.db');
    O.WithPooling(True); // pool de conexão FireDAC (outra camada)
  end, 50);
```

Pool de **conexão** (`WithPooling`) e pool de **context** (`AddDbContextPool`) são camadas diferentes.

## Filtros de query nomeados

```pascal
Builder.Entity<TOrder>
  .HasQueryFilter('SoftTenant', Expr); // nomeado
  .HasQueryFilter(OtherExpr);          // sem nome (só IgnoreQueryFilters total)

Db.Orders.IgnoreQueryFilters(['SoftTenant']).ToList;
Db.Orders.IgnoreQueryFilters.ToList; // todos
```

## IDbCommandInterceptor

```pascal
Db.AddCommandInterceptor(TMySqlSpy.Create);
```

O primeiro `AddCommandInterceptor` envolve a conexão do context; todos os `CreateCommand` passam pelo interceptor.

## AutoSeed

```pascal
App.Services.AddDbSeeder(TAppSeeder.Create);
```

```json
{ "Database": { "AutoMigrate": "true", "AutoSeed": "true" } }
```

No Setup, depois do migrate, o host resolve `IDbSeeder` e chama `Seed(Provider)`.
