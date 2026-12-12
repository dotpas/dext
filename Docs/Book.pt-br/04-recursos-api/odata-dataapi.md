# OData no DataAPI

Endpoints de lista do DataAPI aceitam opções OData além do estilo legado `age_gt=` / `_limit`.

```http
GET /api/customers?$filter=Age gt 21 and City eq 'Lisbon'&$orderby=Name desc&$top=20&$skip=0
GET /api/customers?$select=Name,Age&$expand=Orders
GET /api/customers?$filter=contains(Name,'Ada')&$count=true
GET /api/customers?$filter=startswith(Name,'Ad') or endswith(City,'on')
```

| Opção | Mapeia para |
|--------|-------------|
| `$top` | `Take` (limitado por `MaxPageSize`) |
| `$skip` | `Skip` |
| `$filter` | `Where` via `TFilterParser` (`eq/…` e `contains`/`startswith`/`endswith` → `LIKE`) |
| `$orderby` | `OrderBy` |
| `$select` | projeção |
| `$expand` | `Include` |
| `$count=true` | `{"@odata.count":N,"value":[…]}` (count ignora paging) |

Filtros legados continuam válidos. CSDL / `$metadata` / batch ficam adiados — ver [S84](../../Specs/S84-OData-DataAPI.md).
