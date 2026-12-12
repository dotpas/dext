# OData on DataAPI

DataAPI list endpoints accept OData query options in addition to the legacy `age_gt=` / `_limit` style.

```http
GET /api/customers?$filter=Age gt 21 and City eq 'Lisbon'&$orderby=Name desc&$top=20&$skip=0
GET /api/customers?$select=Name,Age&$expand=Orders
```

| Option | Maps to |
|--------|---------|
| `$top` | `Take` (capped by `MaxPageSize`) |
| `$skip` | `Skip` |
| `$filter` | `Where` via `TFilterParser` after translating `eq/ne/gt/ge/lt/le/and/or/not` |
| `$orderby` | `OrderBy` (`Name desc, Age`) |
| `$select` | column projection |
| `$expand` | `Include` navigation path |

Legacy filters remain valid:

```http
GET /api/customers?age_gt=21&_limit=20&_offset=0
```

`$count` and richer OData functions are deferred (see [S84](../../Specs/S84-OData-DataAPI.md)).
