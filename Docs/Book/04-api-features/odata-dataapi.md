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

## `$ref` and `$value`

DataAPI publishes association and blob routes only when the entity mapping describes them.

```http
GET /api/invoices/1/Client/$ref
PUT /api/invoices/1/Client/$ref
{"@odata.id":"/api/refclient/2"}
DELETE /api/invoices/1/Client/$ref
GET /api/clients/1/Invoices/$ref
POST /api/clients/1/Invoices/$ref
{"@odata.id":"/api/refinvoice/2"}
DELETE /api/clients/1/Invoices/$ref?$id=/api/refinvoice/2
GET /api/invoices/1/$value
PUT /api/invoices/1/$value
```

`/{id}/{navigation}/$ref` is answered only when `navigation` is a mapped navigation with a foreign key. A many-to-one or one-to-one link uses GET, PUT, and DELETE. A one-to-many link uses GET, POST, and DELETE. The related row is loaded before the link is returned or changed. A missing related row returns 404 and leaves the stored link unchanged. A name the mapping does not describe returns 404.

`/{id}/$value` is answered only when the mapping has exactly one `TBytes` property. GET returns those bytes. PUT replaces them. An entity with no `TBytes` property, or with more than one, returns 404.

Both routes use the same DataAPI authentication as the entity. When authentication is required, an anonymous request returns 401. PATCH `/{id}` is unchanged.
