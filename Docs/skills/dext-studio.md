---
name: dext-studio
description: Round-trip dext-schema.yaml and drive the Studio visual mapper session (tables, columns, glossary, entity preview). Use for GitOps schema or OTA Expert scaffolding.
---

# Studio schema (`dext-schema.yaml`)

GitOps-shaped schema model for Dext Studio — round-trip YAML without the IDE Expert.

## Schema model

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
Preview := Session.PreviewEntities; // entity stub text
```

## Rules

- Prefer YAML round-trip over inventing a parallel schema JSON format.
- Mapper session owns selection/layout/glossary; apply back to schema before save.

## Refs

- Book `10-advanced/studio-schema.md`
