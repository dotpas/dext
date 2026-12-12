# Service scope por requisição

Crie um scope DI por requisição HTTP e guarde em `IHttpContext.Items` para handlers e filters resolverem serviços scoped com segurança.

```pascal
uses Dext.Web, Dext.DI.Middleware; // UseServiceScope

App.UseServiceScope; // chame cedo no pipeline

// depois, em handler ou filter:
Scope := THttpContextServiceScope.Get(Ctx); // lê Items['dext.serviceScope']
Svc := TDextServices.GetRequiredService<IOrderService>(Scope.ServiceProvider);
```

Constante da chave: `dext.serviceScope` (`DextServiceScopeItemKey`). Se esquecer `UseServiceScope`, `THttpContextServiceScope.Get` lança explicando que o pipeline precisa criar o scope antes.
