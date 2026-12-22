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

## `$ref` e `$value`

O DataAPI publica rotas de associação e de blob somente quando o mapeamento da entidade as descreve.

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

`/{id}/{navigation}/$ref` responde somente quando `navigation` é uma navegação mapeada com chave estrangeira. Um vínculo muitos-para-um ou um-para-um usa GET, PUT e DELETE. Um vínculo um-para-muitos usa GET, POST e DELETE. A linha relacionada é carregada antes de o vínculo ser devolvido ou alterado. Linha relacionada ausente devolve 404 e mantém o vínculo gravado. Um nome que o mapeamento não descreve devolve 404.

`/{id}/$value` responde somente quando o mapeamento tem exatamente uma propriedade `TBytes`. O GET devolve esses bytes. O PUT substitui. Entidade sem propriedade `TBytes`, ou com mais de uma, devolve 404.

As duas rotas usam a mesma autenticação do DataAPI da entidade. Quando a autenticação é exigida, um pedido anônimo devolve 401. O PATCH `/{id}` continua igual.
