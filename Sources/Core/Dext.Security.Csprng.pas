{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2025 Cesar Romero & Dext Contributors             }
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
{  Created: 2026-12-22                                                      }
{                                                                           }
{  OS CSPRNG for framework secrets: tokens, codes, UUID random bits.        }
{                                                                           }
{***************************************************************************}
unit Dext.Security.Csprng;

interface

uses
  System.SysUtils;

/// <summary>Fills ABuffer with cryptographically secure random bytes.</summary>
procedure FillRandomBytes(var ABuffer: TBytes);

/// <summary>Returns ACount cryptographically secure random bytes.</summary>
function RandomBytes(ACount: Integer): TBytes;

/// <summary>
///   Returns a hex string of AByteCount random bytes (2 * AByteCount chars).
/// </summary>
function RandomString(AByteCount: Integer): string;

implementation

{$IFDEF MSWINDOWS}
uses
  Winapi.Windows;

const
  BCRYPT_USE_SYSTEM_PREFERRED_RNG = $00000002;

function BCryptGenRandom(hAlgorithm: Pointer; pbBuffer: PByte;
  cbBuffer: Cardinal; dwFlags: Cardinal): Integer; stdcall;
  external 'bcrypt.dll';
{$ENDIF}

{$IFDEF POSIX}
uses
  System.Classes;
{$ENDIF}

procedure FillRandomBytes(var ABuffer: TBytes);
{$IFDEF POSIX}
var
  Stream: TFileStream;
{$ENDIF}
begin
  if Length(ABuffer) = 0 then
    Exit;
{$IFDEF MSWINDOWS}
  if BCryptGenRandom(nil, @ABuffer[0], Length(ABuffer),
    BCRYPT_USE_SYSTEM_PREFERRED_RNG) <> 0 then
    raise Exception.Create('CSPRNG: BCryptGenRandom failed');
{$ELSE}
  {$IFDEF POSIX}
  Stream := TFileStream.Create('/dev/urandom', fmOpenRead or fmShareDenyNone);
  try
    Stream.ReadBuffer(ABuffer[0], Length(ABuffer));
  finally
    Stream.Free;
  end;
  {$ELSE}
  raise Exception.Create('CSPRNG: no secure random source on this platform');
  {$ENDIF}
{$ENDIF}
end;

function RandomBytes(ACount: Integer): TBytes;
begin
  if ACount < 0 then
    raise EArgumentOutOfRangeException.Create('RandomBytes count');
  SetLength(Result, ACount);
  FillRandomBytes(Result);
end;

function RandomString(AByteCount: Integer): string;
const
  Digits: array[0..15] of Char = ('0', '1', '2', '3', '4', '5', '6', '7',
    '8', '9', 'a', 'b', 'c', 'd', 'e', 'f');
var
  Bytes: TBytes;
  i: Integer;
begin
  Bytes := RandomBytes(AByteCount);
  SetLength(Result, AByteCount * 2);
  for i := 0 to AByteCount - 1 do
  begin
    Result[2 * i + 1] := Digits[Bytes[i] shr 4];
    Result[2 * i + 2] := Digits[Bytes[i] and $0F];
  end;
end;

end.
