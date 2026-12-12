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

## Mapper visual (MVP)

```pascal
uses Dext.Studio.Mapper;

Session := TStudioMapperSession.Create(Schema);
Session.SelectTable('customers', True);
Session.ApplySelectionsToSchema;
Count := Session.SelectedCount;
```

`TStudioMapperSession` marca quais tabelas do banco entram no schema — a superfície visual do Expert OTA se apoia neste MVP.
