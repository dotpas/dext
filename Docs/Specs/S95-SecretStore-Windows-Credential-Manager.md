# Spec 95: IDextSecretStore + Windows Credential Manager (S67 integration)

**Status:** Finalized (MVP)  
**Author:** Dext Team  
**Date:** 2026-12-12  
**Area:** `Dext.Secrets` / `Dext.Configuration`  
**Depends on:** [S67](S67-CommandLine-UserSecrets-Configuration.md)  
**Evolution:** Front 2 §5 — Secrets on S67 pipeline  

---

## 1. Context

S67 User Secrets stores development secrets in `%APPDATA%\Dext\UserSecrets\<Id>\secrets.json`. That keeps secrets out of the repo tree, but the file can still be copied, synced, or committed by mistake.

Company local/dev preference: **Windows Credential Manager** (`CredWrite` / `CredRead` / `CredDelete`) as the primary store, with an optional **DPAPI** blob helper. Cloud secret managers (AWS/Azure) are later providers on the same interface — out of scope for this MVP.

---

## 2. Goals

1. Define `IDextSecretStore` (get / set / delete / list / exists by name under a scope).
2. Ship `TWindowsCredentialSecretStore` using Credential Manager generic credentials.
3. Optional `TDextDpapi` helper (`CryptProtectData` / `CryptUnprotectData`) for encrypting arbitrary blobs when CredMan is not the right shape.
4. Wire a configuration source into the S67 pipeline so secrets load as config keys (Development only).
5. Prefer CredMan over JSON User Secrets when both define the same key.
6. Unit tests use only the dedicated **`DextTestSecret/`** target prefix — never touch production `DextSecret/` entries.

---

## 3. Non-goals

- AWS Secrets Manager / Azure Key Vault providers
- Rewriting cloud samples
- Linux/macOS OS keyring (future provider on the same interface)
- Hub / UI / other local-wave items

---

## 4. Target naming (Credential Manager)

| Kind | TargetName pattern | Example |
|------|--------------------|---------|
| Production / app | `DextSecret/<ScopeId>/<Key>` | `DextSecret/my-app/Database:Password` |
| **Tests only** | `DextTestSecret/<ScopeId>/<Key>` | `DextTestSecret/ut-guid/ApiKey` |

- `ScopeId` = project id (same role as S67 `UserSecretsId` / `DEXT_USERSECRETS_ID`).
- Config keys keep the `:` hierarchy separator inside the target name.
- Credential type: `CRED_TYPE_GENERIC`.
- Persist: `CRED_PERSIST_LOCAL_MACHINE` (user store on this machine).
- Blob: UTF-8 secret value (max `CRED_MAX_CREDENTIAL_BLOB_SIZE`).

Constants:

```pascal
DEXT_SECRET_TARGET_PREFIX      = 'DextSecret/';
DEXT_SECRET_TEST_TARGET_PREFIX = 'DextTestSecret/';
```

---

## 5. API

### 5.1 `IDextSecretStore` — unit `Dext.Secrets`

```pascal
IDextSecretStore = interface
  ['{A7C3E91B-4D2F-4B8A-9E15-6F0D8C2A1B47}']
  function TryGet(const Name: string; out Value: string): Boolean;
  function Get(const Name: string): string;
  procedure SetValue(const Name, Value: string);
  function Delete(const Name: string): Boolean;
  function Exists(const Name: string): Boolean;
  function ListNames: TArray<string>;
  function GetScopeId: string;
end;
```

Also:

- `EDextSecretStoreException`
- `TMemorySecretStore` — in-memory provider for tests and non-Windows fallbacks
- `TWindowsCredentialSecretStore` — CredMan (Windows); constructor `(ScopeId; UseTestPrefix: Boolean = False)`

### 5.2 DPAPI helper — unit `Dext.Secrets.Windows.Dpapi`

```pascal
TDextDpapi = class
  class function Protect(const Data: TBytes; const OptionalEntropy: TBytes = nil): TBytes; static;
  class function Unprotect(const ProtectedData: TBytes; const OptionalEntropy: TBytes = nil): TBytes; static;
  class function ProtectString(const Value: string; const OptionalEntropy: TBytes = nil): TBytes; static;
  class function UnprotectString(const ProtectedData: TBytes; const OptionalEntropy: TBytes = nil): string; static;
end;
```

Windows-only. Used as a companion for file/blob scenarios; CredMan remains the S67 default.

### 5.3 Configuration source — unit `Dext.Configuration.SecretStore`

```pascal
TSecretStoreConfigurationProvider = class(TConfigurationProvider)
  constructor Create(const Store: IDextSecretStore; Optional: Boolean = True);
  procedure Load; override;
end;

TSecretStoreConfigurationSource = class(TInterfacedObject, IConfigurationSource)
  constructor Create(const Store: IDextSecretStore; Optional: Boolean = True); overload;
  constructor Create(const ScopeId: string; Optional: Boolean = True;
    UseTestPrefix: Boolean = False); overload; // builds CredMan store on Windows
end;

TDextConfigurationSecretStoreExtensions = record helper for TDextConfiguration
  function AddSecretStore(const Store: IDextSecretStore; Optional: Boolean = True): TDextConfiguration; overload;
  function AddWindowsCredentialSecrets(const ScopeId: string; Optional: Boolean = True): TDextConfiguration; overload;
end;
```

`Load` enumerates store names and copies each into `FData` as a flat configuration key.

### 5.4 DI helper — unit `Dext.Secrets.Extensions`

```pascal
TDextSecretStoreServicesHelper = record helper for TDextServices
  function AddSecretStore(const Store: IDextSecretStore): TDextServices;
  function AddWindowsCredentialSecretStore(const ScopeId: string;
    UseTestPrefix: Boolean = False): TDextServices;
end;
```

---

## 6. S67 pipeline integration

Updated Development-layer order in `TWebApplication`:

```
[1] Base appsettings
[2] appsettings.{Env}
[3a] User Secrets JSON          (Development + DEXT_USERSECRETS_ID)
[3b] Secret Store (CredMan)     (Development + DEXT_USERSECRETS_ID, Windows)
[4] Environment variables
[5] Command line
```

CredMan (3b) is registered **after** JSON User Secrets (3a), so Credential Manager wins on key collisions — aligning with the preference to avoid commit-prone secret files.

Env: reuse `DEXT_USERSECRETS_ID` as the CredMan `ScopeId` (no second env var required for MVP).

---

## 7. Units & packages

| Unit | Package |
|------|---------|
| `Dext.Secrets.pas` | `Dext.Core` |
| `Dext.Secrets.Windows.CredentialManager.pas` | `Dext.Core` |
| `Dext.Secrets.Windows.Dpapi.pas` | `Dext.Core` |
| `Dext.Secrets.Extensions.pas` | `Dext.Core` |
| `Dext.Configuration.SecretStore.pas` | `Dext.Core` |

Update `Packages/d13` then run `Scripts/sync-legacy-packages.ps1`.

---

## 8. Acceptance

- [x] AC-1: `TMemorySecretStore` get/set/delete/list/exists round-trip
- [x] AC-2: CredMan provider writes/reads/deletes only under `DextTestSecret/<scope>/…` in unit tests
- [x] AC-3: Config source exposes store entries as configuration keys
- [x] AC-4: In a builder, CredMan/secret-store source overrides earlier UserSecrets/memory for the same key
- [x] AC-5: `TWebApplication` Development path registers CredMan source when `DEXT_USERSECRETS_ID` is set (Windows)
- [x] AC-6: DPAPI protect/unprotect string round-trip (Windows)
- [x] AC-7: Book + skill document how to store/read secrets without JSON files
- [x] AC-8: IDE expert (Project Manager + Tools → Dext Secrets) set/get/delete under `DextSecret/`

---

## 9. IDE expert (DX)

Package: `Dext.EF.Design` (design-time BPL already used for Doc/Scaffold).

Unit: `Dext.Secrets.Design.Expert`

Surfaces:
1. **Project Manager** context menu → `Dext Secrets (Credential Manager)...`
2. **Tools → Dext → Secrets (Credential Manager)...**

Dialog:
- Scope Id (defaults: `{Project}.dext` → `user_secrets_id`, else `DEXT_USERSECRETS_ID`, else project name)
- Apply & Save Scope writes `user_secrets_id` into `{ProjectName}.dext` (commit-safe id only — never values)
- List / Set / Get / Delete named secrets under `DextSecret/<Scope>/…`
- Values masked by default; never listed in the grid

## 10. Docs

- Book EN/PT: Configuration + IDE usage
- Skill: `Docs/skills/dext-secrets.md`
- Index / Specs README / Features_Implemented_Index updates
