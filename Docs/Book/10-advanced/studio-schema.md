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

## Visual mapper MVP

```pascal
uses Dext.Studio.Mapper;

Session := TStudioMapperSession.Create(Schema);
Session.SelectTable('customers', True);
Session.ApplySelectionsToSchema;
Count := Session.SelectedCount;
```

`TStudioMapperSession` toggles which DB tables are included in the schema — the OTA Expert visual surface builds on this MVP.
