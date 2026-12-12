unit Dext.Secrets.Tests;

interface

uses
  System.SysUtils,
  System.Generics.Collections,
  Dext.Testing.Attributes,
  Dext.Assertions,
  Dext.Secrets,
  Dext.Secrets.Windows.CredentialManager,
  Dext.Secrets.Windows.Dpapi,
  Dext.Configuration.Interfaces,
  Dext.Configuration.Core,
  Dext.Configuration.SecretStore;

type
  [TestFixture('Secrets.Memory')]
  TMemorySecretStoreTests = class
  public
    [Test('Memory store get/set/delete/list/exists round-trip')]
    procedure Should_RoundTrip_When_UsingMemoryStore;

    [Test('Memory store Get raises when missing')]
    procedure Should_Raise_When_GetMissingSecret;

    [Test('BuildDextSecretTargetName uses production and test prefixes')]
    procedure Should_BuildTargetNames_WithCorrectPrefixes;
  end;

  [TestFixture('Secrets.CredMan')]
  [Category('Windows')]
  TWindowsCredentialSecretStoreTests = class
  public
    [Test('CredMan write/read/delete under DextTestSecret prefix only')]
    procedure Should_RoundTrip_When_UsingTestPrefix;

    [Test('CredMan ListNames returns only keys in the test scope')]
    procedure Should_ListNames_When_SecretsExist;

    [Test('CredMan rejects empty scope')]
    procedure Should_Raise_When_ScopeEmpty;
  end;

  [TestFixture('Secrets.Config')]
  TSecretStoreConfigurationTests = class
  public
    [Test('Secret store configuration provider exposes keys')]
    procedure Should_LoadConfiguration_FromSecretStore;

    [Test('Secret store source overrides earlier memory values')]
    procedure Should_OverrideEarlierSource_When_SameKey;
  end;

  [TestFixture('Secrets.Dpapi')]
  [Category('Windows')]
  TDextDpapiTests = class
  public
    [Test('DPAPI protect/unprotect string round-trip')]
    procedure Should_RoundTrip_When_ProtectingString;
  end;

implementation

{ TMemorySecretStoreTests }

procedure TMemorySecretStoreTests.Should_RoundTrip_When_UsingMemoryStore;
var
  Store: IDextSecretStore;
  Value: string;
  Names: TArray<string>;
begin
  Store := TMemorySecretStore.Create('mem-scope');
  Store.SetValue('ApiKey', 'secret-1');
  Store.SetValue('Database:Password', 'pwd');

  Should(Store.Exists('ApiKey')).BeTrue;
  Should(Store.TryGet('ApiKey', Value)).BeTrue;
  Should(Value).Be('secret-1');
  Should(Store.Get('Database:Password')).Be('pwd');

  Names := Store.ListNames;
  Should(Length(Names)).Be(2);

  Should(Store.Delete('ApiKey')).BeTrue;
  Should(Store.Exists('ApiKey')).BeFalse;
  Should(Store.Delete('ApiKey')).BeFalse;
end;

procedure TMemorySecretStoreTests.Should_Raise_When_GetMissingSecret;
var
  Store: IDextSecretStore;
  Raised: Boolean;
begin
  Store := TMemorySecretStore.Create('mem-scope');
  Raised := False;
  try
    Store.Get('missing');
  except
    on E: EDextSecretStoreException do
      Raised := True;
  end;
  Should(Raised).BeTrue;
end;

procedure TMemorySecretStoreTests.Should_BuildTargetNames_WithCorrectPrefixes;
begin
  Should(BuildDextSecretTargetName('app', 'Database:Password', False))
    .Be(DEXT_SECRET_TARGET_PREFIX + 'app/Database:Password');
  Should(BuildDextSecretTargetName('app', 'Database:Password', True))
    .Be(DEXT_SECRET_TEST_TARGET_PREFIX + 'app/Database:Password');
  Should(IsDextSecretTestTarget(DEXT_SECRET_TEST_TARGET_PREFIX + 'x/y')).BeTrue;
  Should(IsDextSecretTestTarget(DEXT_SECRET_TARGET_PREFIX + 'x/y')).BeFalse;
end;

{ TWindowsCredentialSecretStoreTests }

procedure TWindowsCredentialSecretStoreTests.Should_RoundTrip_When_UsingTestPrefix;
var
  Scope: string;
  Store: IDextSecretStore;
  Value: string;
  Target: string;
begin
{$IFNDEF MSWINDOWS}
  Exit;
{$ENDIF}
  Scope := 'ut-' + StringReplace(TGUID.NewGuid.ToString, '-', '', [rfReplaceAll]);
  Store := TWindowsCredentialSecretStore.Create(Scope, True);
  Target := BuildDextSecretTargetName(Scope, 'ApiKey', True);
  Should(IsDextSecretTestTarget(Target)).BeTrue;
  try
    Store.SetValue('ApiKey', 'CredManSecret-42');
    Should(Store.Exists('ApiKey')).BeTrue;
    Should(Store.TryGet('ApiKey', Value)).BeTrue;
    Should(Value).Be('CredManSecret-42');
    Should(Store.Get('ApiKey')).Be('CredManSecret-42');
  finally
    Store.Delete('ApiKey');
  end;
  Should(Store.Exists('ApiKey')).BeFalse;
end;

procedure TWindowsCredentialSecretStoreTests.Should_ListNames_When_SecretsExist;
var
  Scope: string;
  Store: IDextSecretStore;
  Names: TArray<string>;
  FoundApi, FoundDb: Boolean;
  N: string;
begin
{$IFNDEF MSWINDOWS}
  Exit;
{$ENDIF}
  Scope := 'ut-' + StringReplace(TGUID.NewGuid.ToString, '-', '', [rfReplaceAll]);
  Store := TWindowsCredentialSecretStore.Create(Scope, True);
  try
    Store.SetValue('ApiKey', 'a');
    Store.SetValue('Database:Password', 'b');
    Names := Store.ListNames;
    FoundApi := False;
    FoundDb := False;
    for N in Names do
    begin
      if N = 'ApiKey' then FoundApi := True;
      if N = 'Database:Password' then FoundDb := True;
    end;
    Should(FoundApi).BeTrue;
    Should(FoundDb).BeTrue;
  finally
    Store.Delete('ApiKey');
    Store.Delete('Database:Password');
  end;
end;

procedure TWindowsCredentialSecretStoreTests.Should_Raise_When_ScopeEmpty;
var
  Raised: Boolean;
begin
  Raised := False;
  try
    TWindowsCredentialSecretStore.Create('', True);
  except
    on E: EDextSecretStoreException do
      Raised := True;
  end;
  Should(Raised).BeTrue;
end;

{ TSecretStoreConfigurationTests }

procedure TSecretStoreConfigurationTests.Should_LoadConfiguration_FromSecretStore;
var
  Store: IDextSecretStore;
  Provider: TSecretStoreConfigurationProvider;
  Value: string;
begin
  Store := TMemorySecretStore.Create('cfg-scope');
  Store.SetValue('ApiKey', 'from-store');
  Store.SetValue('Database:Password', 'store-pwd');

  Provider := TSecretStoreConfigurationProvider.Create(Store, False);
  try
    Provider.Load;
    Should(Provider.TryGet('ApiKey', Value)).BeTrue;
    Should(Value).Be('from-store');
    Should(Provider.TryGet('Database:Password', Value)).BeTrue;
    Should(Value).Be('store-pwd');
  finally
    Provider.Free;
  end;
end;

procedure TSecretStoreConfigurationTests.Should_OverrideEarlierSource_When_SameKey;
var
  Store: IDextSecretStore;
  Earlier: TSecretStoreConfigurationProvider;
  Later: TSecretStoreConfigurationProvider;
  Config: IConfigurationRoot;
  Builder: IConfigurationBuilder;
  BaseStore: IDextSecretStore;
  Value: string;
begin
  BaseStore := TMemorySecretStore.Create('base-scope');
  BaseStore.SetValue('Database:Password', 'FromMemory');
  BaseStore.SetValue('Database:Host', 'localhost');

  Store := TMemorySecretStore.Create('override-scope');
  Store.SetValue('Database:Password', 'FromSecretStore');

  Builder := TConfigurationBuilder.Create;
  Builder.Add(TSecretStoreConfigurationSource.Create(BaseStore, False));
  Builder.Add(TSecretStoreConfigurationSource.Create(Store, False));
  Config := Builder.Build;

  Should(Config['Database:Password']).Be('FromSecretStore');
  Should(Config['Database:Host']).Be('localhost');

  // Also verify provider Load directly for precedence clarity.
  Earlier := TSecretStoreConfigurationProvider.Create(BaseStore, False);
  Later := TSecretStoreConfigurationProvider.Create(Store, False);
  try
    Earlier.Load;
    Later.Load;
    Should(Later.TryGet('Database:Password', Value)).BeTrue;
    Should(Value).Be('FromSecretStore');
  finally
    Later.Free;
    Earlier.Free;
  end;
end;

{ TDextDpapiTests }

procedure TDextDpapiTests.Should_RoundTrip_When_ProtectingString;
var
  ProtectedBlob: TBytes;
  Plain: string;
begin
{$IFNDEF MSWINDOWS}
  Exit;
{$ENDIF}
  ProtectedBlob := TDextDpapi.ProtectString('hello-dext-dpapi');
  Should(Length(ProtectedBlob) > 0).BeTrue;
  Plain := TDextDpapi.UnprotectString(ProtectedBlob);
  Should(Plain).Be('hello-dext-dpapi');
end;

end.
