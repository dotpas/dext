{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2025 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-12-12                                                      }
{                                                                           }
{  SIMD-backed HTTP hot-path helpers (UTF-8 validation, header tokens).     }
{                                                                           }
{***************************************************************************}
unit Dext.Server.Http.Simd;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  Dext.Collections.Simd;

type
  /// <summary>HTTP/UTF-8 helpers with SIMD scan where available.</summary>
  TDextHttpSimd = class
  public
    /// <summary>
    ///   True when every byte is a valid UTF-8 sequence (overlong/surrogate
    ///   rejected). Empty buffer is valid.
    /// </summary>
    class function IsValidUtf8(Data: PByte; Count: Integer): Boolean; static;
    class function IsValidUtf8Bytes(const ABytes: TBytes): Boolean; static;
    /// <summary>
    ///   RFC 9110 token: 1*tchar. Used for header field names.
    /// </summary>
    class function IsValidHeaderName(Data: PByte; Count: Integer): Boolean; static;
    class function IsValidHeaderNameBytes(const ABytes: TBytes;
      AStart, ALen: Integer): Boolean; static;
    /// <summary>Finds CR (0x0D) using SIMD IndexOfByte when beneficial.</summary>
    class function IndexOfByte(Data: PByte; Count: Integer; Value: Byte): Integer; static;
  end;

implementation

function IsTchar(B: Byte): Boolean; inline;
begin
  // DIGIT / ALPHA / !#$%&'*+-.^_`|~
  case B of
    Ord('0')..Ord('9'),
    Ord('A')..Ord('Z'),
    Ord('a')..Ord('z'),
    Ord('!'), Ord('#'), Ord('$'), Ord('%'), Ord('&'), Ord(''''),
    Ord('*'), Ord('+'), Ord('-'), Ord('.'), Ord('^'), Ord('_'),
    Ord('`'), Ord('|'), Ord('~'):
      Result := True;
  else
    Result := False;
  end;
end;

class function TDextHttpSimd.IndexOfByte(Data: PByte; Count: Integer;
  Value: Byte): Integer;
begin
  if (Data = nil) or (Count <= 0) then
    Exit(-1);
  Result := TDextSimd.IndexOfByte(Data, Count, Value);
end;

class function TDextHttpSimd.IsValidHeaderName(Data: PByte; Count: Integer): Boolean;
var
  I: Integer;
begin
  if (Data = nil) or (Count <= 0) then
    Exit(False);
  for I := 0 to Count - 1 do
    if not IsTchar(Data[I]) then
      Exit(False);
  Result := True;
end;

class function TDextHttpSimd.IsValidHeaderNameBytes(const ABytes: TBytes;
  AStart, ALen: Integer): Boolean;
begin
  if (ALen <= 0) or (AStart < 0) or (AStart + ALen > Length(ABytes)) then
    Exit(False);
  Result := IsValidHeaderName(@ABytes[AStart], ALen);
end;

class function TDextHttpSimd.IsValidUtf8(Data: PByte; Count: Integer): Boolean;
var
  I: Integer;
  C, C2, C3, C4: Byte;
begin
  if Count < 0 then
    Exit(False);
  if (Data = nil) or (Count = 0) then
    Exit(True);
  I := 0;
  while I < Count do
  begin
    C := Data[I];
    if C <= $7F then
    begin
      Inc(I);
      Continue;
    end;
    if (C and $E0) = $C0 then
    begin
      if I + 1 >= Count then
        Exit(False);
      C2 := Data[I + 1];
      if (C2 and $C0) <> $80 then
        Exit(False);
      // overlong 2-byte
      if C < $C2 then
        Exit(False);
      Inc(I, 2);
    end
    else if (C and $F0) = $E0 then
    begin
      if I + 2 >= Count then
        Exit(False);
      C2 := Data[I + 1];
      C3 := Data[I + 2];
      if ((C2 and $C0) <> $80) or ((C3 and $C0) <> $80) then
        Exit(False);
      if (C = $E0) and (C2 < $A0) then
        Exit(False); // overlong
      if (C = $ED) and (C2 >= $A0) then
        Exit(False); // UTF-16 surrogates
      Inc(I, 3);
    end
    else if (C and $F8) = $F0 then
    begin
      if I + 3 >= Count then
        Exit(False);
      C2 := Data[I + 1];
      C3 := Data[I + 2];
      C4 := Data[I + 3];
      if ((C2 and $C0) <> $80) or ((C3 and $C0) <> $80) or ((C4 and $C0) <> $80) then
        Exit(False);
      if (C = $F0) and (C2 < $90) then
        Exit(False); // overlong
      if (C > $F4) or ((C = $F4) and (C2 > $8F)) then
        Exit(False); // > U+10FFFF
      Inc(I, 4);
    end
    else
      Exit(False);
  end;
  Result := True;
end;

class function TDextHttpSimd.IsValidUtf8Bytes(const ABytes: TBytes): Boolean;
begin
  if Length(ABytes) = 0 then
    Exit(True);
  Result := IsValidUtf8(@ABytes[0], Length(ABytes));
end;

end.
