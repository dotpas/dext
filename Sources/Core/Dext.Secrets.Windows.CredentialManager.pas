{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{           Licensed under the Apache License, Version 2.0 (the "License"); }
{           you may not use this file except in compliance with the License.}
{           You may obtain a copy of the License at                         }
{                                                                           }
{               http://www.apache.org/licenses/LICENSE-2.0                  }
{                                                                           }
{           Unless required by applicable law or agreed to in writing,      }
{           software distributed under the License is distributed on an     }
{           "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND,    }
{           either express or implied. See the License for the specific     }
{           language governing permissions and limitations under the        }
{           License.                                                        }
{                                                                           }
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-12-12                                                      }
{                                                                           }
{  S95 — Windows Credential Manager IDextSecretStore provider.              }
{                                                                           }
{***************************************************************************}
unit Dext.Secrets.Windows.CredentialManager;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  Dext.Secrets;

type
  /// <summary>
  ///   Stores secrets as CRED_TYPE_GENERIC entries in Windows Credential Manager.
  ///   Target names: DextSecret/&lt;Scope&gt;/&lt;Key&gt; (or DextTestSecret/… for tests).
  /// </summary>
  TWindowsCredentialSecretStore = class(TInterfacedObject, IDextSecretStore)
  private
    FScopeId: string;
    FUseTestPrefix: Boolean;
    function TargetNameFor(const Name: string): string;
    function ScopePrefix: string;
    function ExtractNameFromTarget(const TargetName: string): string;
  public
    /// <param name="ScopeId">Project / UserSecrets id (no path separators).</param>
    /// <param name="UseTestPrefix">
    ///   When True, all targets use <c>DextTestSecret/</c>. Unit tests must pass True.
    /// </param>
    constructor Create(const ScopeId: string; UseTestPrefix: Boolean = False);

    function TryGet(const Name: string; out Value: string): Boolean;
    function Get(const Name: string): string;
    procedure SetValue(const Name, Value: string);
    function Delete(const Name: string): Boolean;
    function Exists(const Name: string): Boolean;
    function ListNames: TArray<string>;
    function GetScopeId: string;

    /// <summary>True when this instance writes under the test-only target prefix.</summary>
    property UseTestPrefix: Boolean read FUseTestPrefix;
  end;

implementation

{$IFDEF MSWINDOWS}
uses
  Winapi.Windows,
  Winapi.WinCred,
  System.StrUtils;

const
  // winerror.h — CredRead/CredDelete/CredEnumerate when target is missing
  ERROR_NOT_FOUND = 1168;
{$ELSE}
uses
  System.StrUtils;
{$ENDIF}

{ TWindowsCredentialSecretStore }

constructor TWindowsCredentialSecretStore.Create(const ScopeId: string;
  UseTestPrefix: Boolean);
begin
  inherited Create;
{$IFNDEF MSWINDOWS}
  raise EDextSecretStoreException.Create(
    'TWindowsCredentialSecretStore is only available on Windows.');
{$ENDIF}
  if Trim(ScopeId) = '' then
    raise EDextSecretStoreException.Create('Secret store ScopeId cannot be empty.');
  if (Pos('/', ScopeId) > 0) or (Pos('\', ScopeId) > 0) then
    raise EDextSecretStoreException.Create('Secret store ScopeId cannot contain path separators.');
  FScopeId := Trim(ScopeId);
  FUseTestPrefix := UseTestPrefix;
end;

function TWindowsCredentialSecretStore.TargetNameFor(const Name: string): string;
begin
  Result := BuildDextSecretTargetName(FScopeId, Name, FUseTestPrefix);
end;

function TWindowsCredentialSecretStore.ScopePrefix: string;
begin
  if FUseTestPrefix then
    Result := DEXT_SECRET_TEST_TARGET_PREFIX + FScopeId + '/'
  else
    Result := DEXT_SECRET_TARGET_PREFIX + FScopeId + '/';
end;

function TWindowsCredentialSecretStore.ExtractNameFromTarget(const TargetName: string): string;
var
  Prefix: string;
begin
  Prefix := ScopePrefix;
  if StartsText(Prefix, TargetName) then
    Result := Copy(TargetName, Length(Prefix) + 1, MaxInt)
  else
    Result := '';
end;

function TWindowsCredentialSecretStore.TryGet(const Name: string; out Value: string): Boolean;
{$IFDEF MSWINDOWS}
var
  Cred: PCREDENTIAL;
  Target: string;
  Blob: TBytes;
{$ENDIF}
begin
  Value := '';
{$IFDEF MSWINDOWS}
  Target := TargetNameFor(Name);
  Cred := nil;
  if not CredRead(PChar(Target), CRED_TYPE_GENERIC, 0, Cred) then
  begin
    if GetLastError = ERROR_NOT_FOUND then
      Exit(False);
    raise EDextSecretStoreException.CreateFmt(
      'CredRead failed for "%s" (Win32=%d).', [Target, GetLastError]);
  end;
  try
    if (Cred = nil) or (Cred.CredentialBlob = nil) or (Cred.CredentialBlobSize = 0) then
      Value := ''
    else
    begin
      SetLength(Blob, Cred.CredentialBlobSize);
      Move(Cred.CredentialBlob^, Blob[0], Cred.CredentialBlobSize);
      Value := TEncoding.UTF8.GetString(Blob);
    end;
    Result := True;
  finally
    if Cred <> nil then
      CredFree(Cred);
  end;
{$ELSE}
  Result := False;
  raise EDextSecretStoreException.Create(
    'TWindowsCredentialSecretStore is only available on Windows.');
{$ENDIF}
end;

function TWindowsCredentialSecretStore.Get(const Name: string): string;
begin
  if not TryGet(Name, Result) then
    raise EDextSecretStoreException.CreateFmt('Secret "%s" was not found in scope "%s".',
      [Name, FScopeId]);
end;

procedure TWindowsCredentialSecretStore.SetValue(const Name, Value: string);
{$IFDEF MSWINDOWS}
var
  Cred: CREDENTIAL;
  Target: string;
  Blob: TBytes;
  UserName: string;
{$ENDIF}
begin
{$IFDEF MSWINDOWS}
  Target := TargetNameFor(Name);
  Blob := TEncoding.UTF8.GetBytes(Value);
  if Length(Blob) > CRED_MAX_CREDENTIAL_BLOB_SIZE then
    raise EDextSecretStoreException.CreateFmt(
      'Secret "%s" exceeds Credential Manager blob size limit (%d bytes).',
      [Name, CRED_MAX_CREDENTIAL_BLOB_SIZE]);

  UserName := 'Dext';
  FillChar(Cred, SizeOf(Cred), 0);
  Cred.Flags := 0;
  Cred.&Type := CRED_TYPE_GENERIC;
  Cred.TargetName := PChar(Target);
  Cred.Comment := nil;
  Cred.CredentialBlobSize := Length(Blob);
  if Length(Blob) > 0 then
    Cred.CredentialBlob := @Blob[0]
  else
    Cred.CredentialBlob := nil;
  Cred.Persist := CRED_PERSIST_LOCAL_MACHINE;
  Cred.AttributeCount := 0;
  Cred.Attributes := nil;
  Cred.TargetAlias := nil;
  Cred.UserName := PChar(UserName);

  if not CredWrite(@Cred, 0) then
    raise EDextSecretStoreException.CreateFmt(
      'CredWrite failed for "%s" (Win32=%d).', [Target, GetLastError]);
{$ELSE}
  raise EDextSecretStoreException.Create(
    'TWindowsCredentialSecretStore is only available on Windows.');
{$ENDIF}
end;

function TWindowsCredentialSecretStore.Delete(const Name: string): Boolean;
{$IFDEF MSWINDOWS}
var
  Target: string;
{$ENDIF}
begin
{$IFDEF MSWINDOWS}
  Target := TargetNameFor(Name);
  if CredDelete(PChar(Target), CRED_TYPE_GENERIC, 0) then
    Exit(True);
  if GetLastError = ERROR_NOT_FOUND then
    Exit(False);
  raise EDextSecretStoreException.CreateFmt(
    'CredDelete failed for "%s" (Win32=%d).', [Target, GetLastError]);
{$ELSE}
  Result := False;
  raise EDextSecretStoreException.Create(
    'TWindowsCredentialSecretStore is only available on Windows.');
{$ENDIF}
end;

function TWindowsCredentialSecretStore.Exists(const Name: string): Boolean;
var
  Dummy: string;
begin
  Result := TryGet(Name, Dummy);
end;

function TWindowsCredentialSecretStore.ListNames: TArray<string>;
{$IFDEF MSWINDOWS}
type
  TCredPtrArray = array[0..0] of PCREDENTIAL;
  PCredPtrArray = ^TCredPtrArray;
var
  Filter: string;
  Count: DWORD;
  Creds: PPCREDENTIAL;
  I: Integer;
  Names: TArray<string>;
  Extracted: string;
  N: Integer;
  Entry: PCREDENTIAL;
{$ENDIF}
begin
  SetLength(Result, 0);
{$IFDEF MSWINDOWS}
  // Trailing * matches keys under this scope only.
  Filter := ScopePrefix + '*';
  Count := 0;
  Creds := nil;
  if not CredEnumerate(PChar(Filter), 0, Count, Creds) then
  begin
    if GetLastError = ERROR_NOT_FOUND then
      Exit;
    raise EDextSecretStoreException.CreateFmt(
      'CredEnumerate failed for filter "%s" (Win32=%d).', [Filter, GetLastError]);
  end;
  try
    SetLength(Names, Count);
    N := 0;
    for I := 0 to Integer(Count) - 1 do
    begin
      Entry := PCredPtrArray(Creds)^[I];
      if (Entry = nil) or (Entry.TargetName = nil) then
        Continue;
      if Entry.&Type <> CRED_TYPE_GENERIC then
        Continue;
      Extracted := ExtractNameFromTarget(string(Entry.TargetName));
      if Extracted <> '' then
      begin
        Names[N] := Extracted;
        Inc(N);
      end;
    end;
    SetLength(Names, N);
    Result := Names;
  finally
    if Creds <> nil then
      CredFree(Creds);
  end;
{$ELSE}
  raise EDextSecretStoreException.Create(
    'TWindowsCredentialSecretStore is only available on Windows.');
{$ENDIF}
end;

function TWindowsCredentialSecretStore.GetScopeId: string;
begin
  Result := FScopeId;
end;

end.
