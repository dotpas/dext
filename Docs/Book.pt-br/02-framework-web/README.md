# 2. Framework Web

O Dext oferece dois estilos para construir APIs web: **Minimal APIs** e **Controllers**.

## Capítulos

1. [Minimal APIs](minimal-apis.md) - Handlers baseados em lambda
2. [Controllers](controllers.md) - Estilo MVC com classes
3. [Model Binding](model-binding.md) - Mapeamento de requisição para objeto
4. [Rotas](rotas.md) - Padrões de URL & parâmetros
5. [Middleware](middleware.md) - Pipeline de requisições
6. [View Engines & SSR](view-engines.md) - Renderização de HTML no Servidor
7. [Localização (i18n)](i18n.md) - Accept-Language, catálogos, gancho SSR
8. [Service scope por requisição](service-scope.md) - Scope DI por request (`dext.serviceScope`)
9. [Servidor Nativo](servidor-nativo.md) - Motores de alta performance http.sys & epoll

## Comparação Rápida

### Estilo Minimal API

```pascal
App.MapGet('/users/{id}', procedure(Ctx: IHttpContext)
  var
    Id: Integer;
  begin
    Id := StrToInt(Ctx.Request.RouteParams['id']);
    Ctx.Response.Json(UserService.GetById(Id));
  end);
```

### Estilo Controller

```pascal
type
  [ApiController]
  [Route('/users')]
  TUsersController = class
  public
    [HttpGet('{id}')]
    function GetById(Id: Integer): IActionResult;
  end;

function TUsersController.GetById(Id: Integer): IActionResult;
begin
  Result := Ok(UserService.GetById(Id));
end;
```

## Quando Usar Cada Um

| Minimal APIs | Controllers |
|-------------|-------------|
| Protótipos rápidos | Aplicações grandes |
| Microsserviços | Roteamento complexo |
| CRUD simples | Middleware compartilhado |
| Estilo lambda | Estilo OOP |

---

[← Primeiros Passos](../01-primeiros-passos/README.md) | [Próximo: Minimal APIs →](minimal-apis.md)
