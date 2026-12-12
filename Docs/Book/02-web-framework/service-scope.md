# Request service scope

Create a DI scope per HTTP request and stash it on `IHttpContext.Items` so handlers and filters resolve scoped services safely.

```pascal
uses Dext.Web, Dext.DI.Middleware; // UseServiceScope

App.UseServiceScope; // call early in the pipeline

// later, in a handler or filter:
Scope := THttpContextServiceScope.Get(Ctx); // reads Items['dext.serviceScope']
Svc := TDextServices.GetRequiredService<IOrderService>(Scope.ServiceProvider);
```

Key constant: `dext.serviceScope` (`DextServiceScopeItemKey`). If you forget `UseServiceScope`, `THttpContextServiceScope.Get` raises explaining that the pipeline must create the scope first.
