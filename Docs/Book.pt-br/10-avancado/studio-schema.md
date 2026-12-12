# Schema do Studio (`dext-schema.yaml`)

Modelo de schema no formato GitOps para o Dext Studio. Round-trip YAML sem o Expert da IDE.

```pascal
uses Dext.Studio.Schema;

Schema := TDextStudioSchema.Create;
Table := Schema.AddTable('customers', 'TCustomer');
Table.AddColumn('id', 'Id', 'Integer', True);
Table.AddColumn('name', 'Name', 'string');

Yaml := Schema.ToYaml;
Schema.SaveToFile('dext-schema.yaml');

Loaded := TDextStudioSchema.LoadFromFile('dext-schema.yaml');
// ou TDextStudioSchema.ParseYaml(YamlText)
```

## Mapper visual (OTA Expert)

```pascal
uses Dext.Studio.Mapper;

Session := TStudioMapperSession.Create(Schema);
Session.SelectTable('customers', True);
Session.SelectColumn('customers', 'CLI_NOME', 'CustomerName', 'string');
Session.SetTableLayout('customers', 80, 40);
Session.SuggestGlossary('CLI_NOME', 'CustomerName');
Session.ApplyColumnsToSchema;
Preview := Session.PreviewEntities; // texto stub no painel lateral
```

`TStudioMapperSession` controla inclusão de tabelas/colunas, layout no canvas, glossary e preview Pascal para o Expert OTA.
