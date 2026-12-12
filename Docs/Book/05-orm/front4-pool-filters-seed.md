# DbContext pool, named filters, command interceptors & AutoSeed (Front 4)

Local ORM host wiring that closes the Front 4 gaps: reuse contexts on FastPath, selectively disable named query filters, observe SQL commands, and seed on startup.

## AddDbContextPool

Registers a singleton `IDextPool<TContext>` (S58). Prefer this for `MapFast` / high-RPS; keep `AddDbContext` for normal scoped requests.

```pascal
App.Services.AddDbContextPool<TAppDbContext>(
  procedure(O: TDbContextOptions)
  begin
    O.UseSQLite('app.db');
    O.WithPooling(True); // FireDAC connection pool (orthogonal)
  end, 50);

// Resolve and use:
Pool := Provider.GetService<IDextPool<TAppDbContext>>;
if Pool.Acquire(Ctx) then
try
  // ...
finally
  Pool.Release(Ctx); // calls ResetState
end;
```

Connection pooling (`WithPooling`) and **context** pooling (`AddDbContextPool`) are different layers.

## Named query filters

```pascal
Builder.Entity<TOrder>
  .HasQueryFilter('SoftTenant', Expr); // named
  .HasQueryFilter(OtherExpr);          // unnamed (ignore-all only)

// Skip only SoftTenant; unnamed filters stay on:
Db.Orders.IgnoreQueryFilters(['SoftTenant']).ToList;

// Skip every global filter (previous behaviour):
Db.Orders.IgnoreQueryFilters.ToList;
```

## IDbCommandInterceptor

```pascal
Db.AddCommandInterceptor(TMySqlSpy.Create);

type
  TMySqlSpy = class(TDbCommandInterceptor)
    procedure CommandExecuting(const Context: IDbContext; var CommandText: string); override;
  end;
```

The first `AddCommandInterceptor` wraps the context connection so all `CreateCommand` execute paths are observed.

## AutoSeed

1. Implement `IDbSeeder` and register it:

```pascal
App.Services.AddDbSeeder(TAppSeeder.Create);
```

2. In `appsettings.json`:

```json
{
  "Database": {
    "AutoMigrate": "true",
    "AutoSeed": "true"
  }
}
```

On `App.Run` / Setup, after migrate, the host resolves `IDbSeeder` and calls `Seed(Provider)`.
