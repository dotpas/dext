# OData on DataAPI

DataAPI list endpoints accept OData query options in addition to the legacy `age_gt=` / `_limit` style.

```http
GET /api/customers?$filter=Age gt 21 and City eq 'Lisbon'&$orderby=Name desc&$top=20&$skip=0
GET /api/customers?$select=Name,Age&$expand=Orders
GET /api/customers?$filter=contains(Name,'Ada')&$count=true
GET /api/customers?$filter=startswith(Name,'Ad') or endswith(City,'on')
```

| Option | Maps to |
|--------|---------|
| `$top` | `Take` (capped by `MaxPageSize`) |
| `$skip` | `Skip` |
| `$filter` | `Where` via `TFilterParser` after translating operators and `contains` / `startswith` / `endswith` → `LIKE` |
| `$orderby` | `OrderBy` (`Name desc, Age`) |
| `$select` | column projection |
| `$expand` | `Include` navigation path |
| `$count=true` | wraps the page as `{"@odata.count":N,"value":[…]}` (count ignores paging) |

Legacy filters remain valid:

```http
GET /api/customers?age_gt=21&_limit=20&_offset=0
```

CSDL / `$metadata`, batch, and OpenAPI OData annotations remain deferred — see [S84](../../Specs/S84-OData-DataAPI.md).
