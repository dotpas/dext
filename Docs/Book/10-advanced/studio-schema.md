# Studio schema (`dext-schema.yaml`)

GitOps-shaped schema model for Dext Studio. Round-trip YAML without the IDE Expert.

```pascal
uses Dext.Studio.Schema;

Schema := TDextStudioSchema.Create;
Table := Schema.AddTable('customers', 'TCustomer');
Table.AddColumn('id', 'Id', 'Integer', True);
Table.AddColumn('name', 'Name', 'string');

Yaml := Schema.ToYaml;
Schema.SaveToFile('dext-schema.yaml');

Loaded := TDextStudioSchema.LoadFromFile('dext-schema.yaml');
// or TDextStudioSchema.ParseYaml(YamlText)
```

## Visual mapper (OTA Expert)

```pascal
uses Dext.Studio.Mapper;

Session := TStudioMapperSession.Create(Schema);
Session.SelectTable('customers', True);
Session.SelectColumn('customers', 'CLI_NOME', 'CustomerName', 'string');
Session.SetTableLayout('customers', 80, 40);
Session.SuggestGlossary('CLI_NOME', 'CustomerName');
Session.ApplyColumnsToSchema;
Preview := Session.PreviewEntities; // side-panel entity stub text
```

`TStudioMapperSession` drives table/column inclusion, canvas layout coords, glossary hints, and a Pascal preview for the OTA Expert surface.
