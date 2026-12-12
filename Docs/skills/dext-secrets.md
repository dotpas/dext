---
name: dext-secrets
description: Store and read local development secrets with IDextSecretStore / Windows Credential Manager (CredWrite) and optional DPAPI — prefer over secrets.json for company projects.
---

# Dext Secrets — IDextSecretStore (S95)

## Prefer

Windows **Credential Manager** for company local/dev secrets. Avoid commit-prone `secrets.json` when CredMan is available.

## IDE (promote usage)

With `Dext.EF.Design` installed:

1. Project Manager → right-click project → **Dext Secrets (Credential Manager)...**
2. Or **Tools → Dext → Secrets (Credential Manager)...**

In the dialog: set **Scope Id** (saved as `user_secrets_id` in `{Project}.dext`), then Set/Get/Delete keys such as `Database:Password`. Values stay in CredMan (`DextSecret/<Scope>/…`), not in source.

Runtime still needs `DEXT_ENVIRONMENT=Development` and `DEXT_USERSECRETS_ID=<same scope>` (or rely on the `.dext` id when you export it to the env for the process).

## Import

```pascal
uses
  Dext.Secrets,
  Dext.Secrets.Windows.CredentialManager,
  Dext.Secrets.Windows.Dpapi,
  Dext.Secrets.Extensions,
  Dext.Configuration.SecretStore;
```

## Write / read

```pascal
Store := TWindowsCredentialSecretStore.Create('my-app-id'); // UseTestPrefix=False
Store.SetValue('Database:Password', 'local-only');
Pwd := Store.Get('Database:Password');
Store.Delete('Database:Password');
```

Targets: `DextSecret/<ScopeId>/<Key>`. **Tests must use** `TWindowsCredentialSecretStore.Create(Scope, True)` → `DextTestSecret/…` only.

## Configuration (S67)

```pascal
Config := TConfigurationBuilder.Create
  .AddWindowsCredentialSecrets('my-app-id')
  .Build;
// Config['Database:Password'] …
```

`TWebApplication` in **Development** with `DEXT_USERSECRETS_ID` set:

1. JSON User Secrets  
2. CredMan secret store (wins on collisions)  
3. Env → CLI  

## DI

```pascal
Services.AddWindowsCredentialSecretStore('my-app-id');
// later: Provider.GetRequiredService<IDextSecretStore>
```

## DPAPI (optional)

```pascal
Blob := TDextDpapi.ProtectString('value');
Plain := TDextDpapi.UnprotectString(Blob);
```

Use for protected blobs/files; CredMan remains the named-secret default on the pipeline.

## Rules

- Never write unit tests under `DextSecret/` — only `DextTestSecret/`.
- ScopeId = same role as UserSecretsId; no `/` or `\` in the scope.
- Linux/macOS CredMan N/A — use `TMemorySecretStore` or env; OS keyring is a future provider.
- Cloud secret managers are later providers on `IDextSecretStore` (out of S95 MVP).

## Refs

- Spec S95, Book `10-advanced/configuration.md` (EN/PT)
- S67 User Secrets JSON still supported for cross-platform file secrets
