# OData no DataAPI

Os endpoints de lista do DataAPI aceitam opções de consulta OData além do estilo legado `age_gt=` / `_limit`.

```http
GET /api/customers?$filter=Age gt 21 and City eq 'Lisbon'&$orderby=Name desc&$top=20&$skip=0
GET /api/customers?$select=Name,Age&$expand=Orders
```

| Opção | Mapeia para |
|-------|-------------|
| `$top` | `Take` (limitado por `MaxPageSize`) |
| `$skip` | `Skip` |
| `$filter` | `Where` via `TFilterParser` após traduzir `eq/ne/gt/ge/lt/le/and/or/not` |
| `$orderby` | `OrderBy` (`Name desc, Age`) |
| `$select` | projeção de colunas |
| `$expand` | `Include` do caminho de navegação |

Filtros legados continuam válidos:

```http
GET /api/customers?age_gt=21&_limit=20&_offset=0
```

`$count` e funções OData mais ricas ficam para depois (ver [S84](../../Specs/S84-OData-DataAPI.md)).
