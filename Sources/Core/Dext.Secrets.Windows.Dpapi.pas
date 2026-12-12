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
{  S95 — Optional DPAPI helper alongside Credential Manager.                }
{                                                                           }
{***************************************************************************}
unit Dext.Secrets.Windows.Dpapi;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  Dext.Secrets;

type
  /// <summary>
  ///   Thin CryptProtectData / CryptUnprotectData wrapper for encrypting blobs
  ///   under the current Windows user. Prefer Credential Manager for named
  ///   app secrets on the S67 pipeline; use DPAPI when you need a protected blob.
  /// </summary>
  TDextDpapi = class
  public
    class function Protect(const Data: TBytes;
      const OptionalEntropy: TBytes = nil): TBytes; static;
    class function Unprotect(const ProtectedData: TBytes;
      const OptionalEntropy: TBytes = nil): TBytes; static;
    class function ProtectString(const Value: string;
      const OptionalEntropy: TBytes = nil): TBytes; static;
    class function UnprotectString(const ProtectedData: TBytes;
      const OptionalEntropy: TBytes = nil): string; static;
  end;

implementation

{$IFDEF MSWINDOWS}
uses
  Winapi.Windows;

type
  TCryptProtectData = function(
    pDataIn: PDATA_BLOB;
    szDataDescr: LPCWSTR;
    pOptionalEntropy: PDATA_BLOB;
    pvReserved: Pointer;
    pPromptStruct: Pointer;
    dwFlags: DWORD;
    pDataOut: PDATA_BLOB
  ): BOOL; stdcall;

  TCryptUnprotectData = function(
    pDataIn: PDATA_BLOB;
    ppszDataDescr: Pointer;
    pOptionalEntropy: PDATA_BLOB;
    pvReserved: Pointer;
    pPromptStruct: Pointer;
    dwFlags: DWORD;
    pDataOut: PDATA_BLOB
  ): BOOL; stdcall;

var
  GCrypt32: HMODULE = 0;
  GCryptProtectData: TCryptProtectData = nil;
  GCryptUnprotectData: TCryptUnprotectData = nil;

procedure EnsureCrypt32;
begin
  if Assigned(GCryptProtectData) and Assigned(GCryptUnprotectData) then
    Exit;
  GCrypt32 := LoadLibrary('crypt32.dll');
  if GCrypt32 = 0 then
    raise EDextSecretStoreException.Create('Failed to load crypt32.dll for DPAPI.');
  GCryptProtectData := GetProcAddress(GCrypt32, 'CryptProtectData');
  GCryptUnprotectData := GetProcAddress(GCrypt32, 'CryptUnprotectData');
  if not Assigned(GCryptProtectData) or not Assigned(GCryptUnprotectData) then
    raise EDextSecretStoreException.Create('DPAPI entry points missing from crypt32.dll.');
end;

function BlobFromBytes(const Data: TBytes; out Blob: DATA_BLOB): Boolean;
begin
  FillChar(Blob, SizeOf(Blob), 0);
  if Length(Data) = 0 then
  begin
    Blob.cbData := 0;
    Blob.pbData := nil;
    Exit(True);
  end;
  Blob.cbData := Length(Data);
  Blob.pbData := @Data[0];
  Result := True;
end;

function BytesFromBlob(const Blob: DATA_BLOB): TBytes;
begin
  if (Blob.pbData = nil) or (Blob.cbData = 0) then
  begin
    SetLength(Result, 0);
    Exit;
  end;
  SetLength(Result, Blob.cbData);
  Move(Blob.pbData^, Result[0], Blob.cbData);
end;
{$ENDIF}

class function TDextDpapi.Protect(const Data: TBytes;
  const OptionalEntropy: TBytes): TBytes;
{$IFDEF MSWINDOWS}
var
  DataIn, Entropy, DataOut: DATA_BLOB;
  EntropyPtr: PDATA_BLOB;
{$ENDIF}
begin
{$IFDEF MSWINDOWS}
  EnsureCrypt32;
  BlobFromBytes(Data, DataIn);
  EntropyPtr := nil;
  if Length(OptionalEntropy) > 0 then
  begin
    BlobFromBytes(OptionalEntropy, Entropy);
    EntropyPtr := @Entropy;
  end;
  FillChar(DataOut, SizeOf(DataOut), 0);
  if not GCryptProtectData(@DataIn, nil, EntropyPtr, nil, nil, 0, @DataOut) then
    raise EDextSecretStoreException.CreateFmt(
      'CryptProtectData failed (Win32=%d).', [GetLastError]);
  try
    Result := BytesFromBlob(DataOut);
  finally
    if DataOut.pbData <> nil then
      LocalFree(DataOut.pbData);
  end;
{$ELSE}
  Result := nil;
  raise EDextSecretStoreException.Create('TDextDpapi is only available on Windows.');
{$ENDIF}
end;

class function TDextDpapi.Unprotect(const ProtectedData: TBytes;
  const OptionalEntropy: TBytes): TBytes;
{$IFDEF MSWINDOWS}
var
  DataIn, Entropy, DataOut: DATA_BLOB;
  EntropyPtr: PDATA_BLOB;
{$ENDIF}
begin
{$IFDEF MSWINDOWS}
  EnsureCrypt32;
  if Length(ProtectedData) = 0 then
    raise EDextSecretStoreException.Create('Protected DPAPI blob is empty.');
  BlobFromBytes(ProtectedData, DataIn);
  EntropyPtr := nil;
  if Length(OptionalEntropy) > 0 then
  begin
    BlobFromBytes(OptionalEntropy, Entropy);
    EntropyPtr := @Entropy;
  end;
  FillChar(DataOut, SizeOf(DataOut), 0);
  if not GCryptUnprotectData(@DataIn, nil, EntropyPtr, nil, nil, 0, @DataOut) then
    raise EDextSecretStoreException.CreateFmt(
      'CryptUnprotectData failed (Win32=%d).', [GetLastError]);
  try
    Result := BytesFromBlob(DataOut);
  finally
    if DataOut.pbData <> nil then
      LocalFree(DataOut.pbData);
  end;
{$ELSE}
  Result := nil;
  raise EDextSecretStoreException.Create('TDextDpapi is only available on Windows.');
{$ENDIF}
end;

class function TDextDpapi.ProtectString(const Value: string;
  const OptionalEntropy: TBytes): TBytes;
begin
  Result := Protect(TEncoding.UTF8.GetBytes(Value), OptionalEntropy);
end;

class function TDextDpapi.UnprotectString(const ProtectedData: TBytes;
  const OptionalEntropy: TBytes): string;
begin
  Result := TEncoding.UTF8.GetString(Unprotect(ProtectedData, OptionalEntropy));
end;

end.
