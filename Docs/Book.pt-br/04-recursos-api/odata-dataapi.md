# OData no DataAPI

Endpoints de lista do DataAPI aceitam opções OData além do estilo legado `age_gt=` / `_limit`.

```http
GET /api/customers?$filter=Age gt 21 and City eq 'Lisbon'&$orderby=Name desc&$top=20&$skip=0
GET /api/customers?$select=Name,Age&$expand=Orders
GET /api/customers?$expand=Orders($expand=Lines)
GET /api/customers?$filter=contains(Name,'Ada')&$count=true
GET /api/customers?$filter=startswith(Name,'Ad') or endswith(City,'on')
```

| Opção | Mapeia para |
|-------|-------------|
| `$top` | `Take` (limitado por `MaxPageSize`) |
| `$skip` | `Skip` |
| `$filter` | `Where` via `TFilterParser` após traduzir operadores e `contains` / `startswith` / `endswith` → `LIKE` |
| `$orderby` | `OrderBy` (`Name desc, Age`) |
| `$select` | projeção de colunas |
| `$expand` | `Include` no caminho de navegação; `$expand` aninhado via `TOdataQuery.ExpandPaths` |
| `$count=true` | envolve a página como `{"@odata.count":N,"value":[…]}` (count ignora paging) |

Filtros legados continuam válidos:

```http
GET /api/customers?age_gt=21&_limit=20&_offset=0
```

## Full-text via `?q=`

Com `IDextSearch` registrado, listas também honram `?q=` e devolvem hits ranqueados da coleção da entidade (ver [Dext.Search](../12-networking/search.md)).

```http
GET /api/customers?q=ada lisbon
```

## `$metadata` (CSDL MVP)

```pascal
uses Dext.Web.DataApi.OData;

Csdl := TOdataMetadata.BuildCsdl('Customers', 'Customer');
```

Documento CSDL mínimo para entity set / type — suficiente para smoke de tooling, não um export EDM completo.

## `$batch` (MVP)

```pascal
Parts := TOdataBatch.ParseSimple(RequestBody);
// cada TOdataBatchPart: Method, Url, Body
```

Parseia um body batch simples em partes para o handler espalhar. Framing completo de resposta batch e anotações OpenAPI OData ficam para depois — ver [S84](../../Specs/S84-OData-DataAPI.md).
