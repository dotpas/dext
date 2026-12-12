# OData on DataAPI

DataAPI list endpoints accept OData query options in addition to the legacy `age_gt=` / `_limit` style.

```http
GET /api/customers?$filter=Age gt 21 and City eq 'Lisbon'&$orderby=Name desc&$top=20&$skip=0
GET /api/customers?$select=Name,Age&$expand=Orders
GET /api/customers?$expand=Orders($expand=Lines)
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
| `$expand` | `Include` navigation path; nested `$expand=Orders($expand=Lines)` flattens via `TOdataQuery.ExpandPaths` |
| `$count=true` | wraps the page as `{"@odata.count":N,"value":[…]}` (count ignores paging) |

Legacy filters remain valid:

```http
GET /api/customers?age_gt=21&_limit=20&_offset=0
```

## Full-text via `?q=`

When `IDextSearch` is registered, list endpoints also honor `?q=` and return ranked hits for the entity collection (see [Dext.Search](../12-networking/search.md)).

```http
GET /api/customers?q=ada lisbon
```

## `$metadata` (CSDL MVP)

```pascal
uses Dext.Web.DataApi.OData;

Csdl := TOdataMetadata.BuildCsdl('Customers', 'Customer');
```

Minimal CSDL document for the entity set / type — enough for tooling smoke, not a full EDM model export.

## `$batch` (MVP)

```pascal
Parts := TOdataBatch.ParseSimple(RequestBody);
// each TOdataBatchPart: Method, Url, Body
```

Parses a simple multipart-style batch body into parts so handlers can fan out. Full OData batch response framing and OpenAPI OData annotations remain follow-ups — see [S84](../../Specs/S84-OData-DataAPI.md).
