{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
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
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-12-12                                                      }
{                                                                           }
{  S81 — Minimal BSON codec (JSON ↔ BSON) for Mongo wire OP_MSG bodies.     }
{                                                                           }
{***************************************************************************}
unit Dext.Mongo.Bson;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.Classes,
  System.JSON;

type
  /// <summary>Raised when BSON encode/decode fails.</summary>
  EDextBsonException = class(Exception);

  /// <summary>
  ///   Subset BSON codec used by the wire transport: string, int32/int64,
  ///   double, bool, null, object, array, and 24-hex ObjectId as binary subtype.
  /// </summary>
  TMongoBson = class
  public
    /// <summary>Encodes a JSON object/array/value string to BSON bytes.</summary>
    class function FromJson(const AJson: string): TBytes; static;
    /// <summary>Decodes a BSON document (or array wrapped as document) to JSON.</summary>
    class function ToJson(const ABson: TBytes; AOffset: Integer = 0): string; static;
    /// <summary>Reads little-endian Int32 at offset.</summary>
    class function ReadInt32(const AData: TBytes; AOffset: Integer): Integer; static;
    /// <summary>Writes little-endian Int32 into a stream.</summary>
    class procedure WriteInt32(AStream: TStream; AValue: Integer); static;
    /// <summary>Writes little-endian UInt32 into a stream.</summary>
    class procedure WriteUInt32(AStream: TStream; AValue: Cardinal); static;
    /// <summary>Writes a C-string (UTF-8 + NUL).</summary>
    class procedure WriteCString(AStream: TStream; const AValue: string); static;
    /// <summary>Reads a C-string starting at offset; advances offset past NUL.</summary>
    class function ReadCString(const AData: TBytes; var AOffset: Integer): string; static;
  end;

implementation

const
  BSON_DOUBLE   = $01;
  BSON_STRING   = $02;
  BSON_DOCUMENT = $03;
  BSON_ARRAY    = $04;
  BSON_OBJECTID = $07;
  BSON_BOOL     = $08;
  BSON_NULL     = $0A;
  BSON_INT32    = $10;
  BSON_INT64    = $12;

class function TMongoBson.ReadInt32(const AData: TBytes; AOffset: Integer): Integer;
begin
  if (AOffset < 0) or (AOffset + 4 > Length(AData)) then
    raise EDextBsonException.Create('BSON Int32 out of range');
  Result := Integer(AData[AOffset]) or
    (Integer(AData[AOffset + 1]) shl 8) or
    (Integer(AData[AOffset + 2]) shl 16) or
    (Integer(AData[AOffset + 3]) shl 24);
end;

class procedure TMongoBson.WriteInt32(AStream: TStream; AValue: Integer);
var
  Buf: array[0..3] of Byte;
begin
  Buf[0] := Byte(AValue and $FF);
  Buf[1] := Byte((AValue shr 8) and $FF);
  Buf[2] := Byte((AValue shr 16) and $FF);
  Buf[3] := Byte((AValue shr 24) and $FF);
  AStream.WriteBuffer(Buf[0], 4);
end;

class procedure TMongoBson.WriteUInt32(AStream: TStream; AValue: Cardinal);
begin
  WriteInt32(AStream, Integer(AValue));
end;

class procedure TMongoBson.WriteCString(AStream: TStream; const AValue: string);
var
  Utf8: TBytes;
  Zero: Byte;
begin
  Utf8 := TEncoding.UTF8.GetBytes(AValue);
  if Length(Utf8) > 0 then
    AStream.WriteBuffer(Utf8[0], Length(Utf8));
  Zero := 0;
  AStream.WriteBuffer(Zero, 1);
end;

class function TMongoBson.ReadCString(const AData: TBytes; var AOffset: Integer): string;
var
  Start: Integer;
begin
  Start := AOffset;
  while (AOffset < Length(AData)) and (AData[AOffset] <> 0) do
    Inc(AOffset);
  if AOffset >= Length(AData) then
    raise EDextBsonException.Create('BSON CString missing NUL');
  Result := TEncoding.UTF8.GetString(AData, Start, AOffset - Start);
  Inc(AOffset); // skip NUL
end;

procedure EncodeValue(AStream: TStream; const AName: string; AValue: TJSONValue); forward;

function IsObjectIdHex(const S: string): Boolean;
var
  i: Integer;
  C: Char;
begin
  Result := Length(S) = 24;
  if not Result then
    Exit;
  for i := 1 to Length(S) do
  begin
    C := S[i];
    if not (((C >= '0') and (C <= '9')) or
            ((C >= 'a') and (C <= 'f')) or
            ((C >= 'A') and (C <= 'F'))) then
      Exit(False);
  end;
end;

function HexToBytes(const AHex: string): TBytes;
var
  i: Integer;
begin
  SetLength(Result, Length(AHex) div 2);
  for i := 0 to High(Result) do
    Result[i] := StrToInt('$' + Copy(AHex, i * 2 + 1, 2));
end;

procedure EncodeDocumentBody(AStream: TStream; AObj: TJSONObject);
var
  Pair: TJSONPair;
begin
  for Pair in AObj do
    EncodeValue(AStream, Pair.JsonString.Value, Pair.JsonValue);
end;

procedure EncodeArrayBody(AStream: TStream; AArr: TJSONArray);
var
  i: Integer;
begin
  for i := 0 to AArr.Count - 1 do
    EncodeValue(AStream, IntToStr(i), AArr.Items[i]);
end;

procedure EncodeValue(AStream: TStream; const AName: string; AValue: TJSONValue);
var
  TypeByte: Byte;
  Utf8: TBytes;
  ObjId: TBytes;
  D: Double;
  N: Int64;
  DocStream: TMemoryStream;
  Len: Integer;
  B: Byte;
begin
  if AValue = nil then
  begin
    TypeByte := BSON_NULL;
    AStream.WriteBuffer(TypeByte, 1);
    TMongoBson.WriteCString(AStream, AName);
    Exit;
  end;

  if AValue is TJSONNull then
  begin
    TypeByte := BSON_NULL;
    AStream.WriteBuffer(TypeByte, 1);
    TMongoBson.WriteCString(AStream, AName);
  end
  else if AValue is TJSONBool then
  begin
    TypeByte := BSON_BOOL;
    AStream.WriteBuffer(TypeByte, 1);
    TMongoBson.WriteCString(AStream, AName);
    if TJSONBool(AValue).AsBoolean then
      B := 1
    else
      B := 0;
    AStream.WriteBuffer(B, 1);
  end
  else if AValue is TJSONNumber then
  begin
    if Pos('.', AValue.Value) > 0 then
    begin
      TypeByte := BSON_DOUBLE;
      AStream.WriteBuffer(TypeByte, 1);
      TMongoBson.WriteCString(AStream, AName);
      D := TJSONNumber(AValue).AsDouble;
      AStream.WriteBuffer(D, SizeOf(D));
    end
    else
    begin
      N := Trunc(TJSONNumber(AValue).AsDouble);
      if (N >= Low(Integer)) and (N <= High(Integer)) then
      begin
        TypeByte := BSON_INT32;
        AStream.WriteBuffer(TypeByte, 1);
        TMongoBson.WriteCString(AStream, AName);
        TMongoBson.WriteInt32(AStream, Integer(N));
      end
      else
      begin
        TypeByte := BSON_INT64;
        AStream.WriteBuffer(TypeByte, 1);
        TMongoBson.WriteCString(AStream, AName);
        AStream.WriteBuffer(N, SizeOf(N));
      end;
    end;
  end
  else if AValue is TJSONString then
  begin
    if (AName = '_id') and IsObjectIdHex(TJSONString(AValue).Value) then
    begin
      TypeByte := BSON_OBJECTID;
      AStream.WriteBuffer(TypeByte, 1);
      TMongoBson.WriteCString(AStream, AName);
      ObjId := HexToBytes(TJSONString(AValue).Value);
      AStream.WriteBuffer(ObjId[0], 12);
    end
    else
    begin
      TypeByte := BSON_STRING;
      AStream.WriteBuffer(TypeByte, 1);
      TMongoBson.WriteCString(AStream, AName);
      Utf8 := TEncoding.UTF8.GetBytes(TJSONString(AValue).Value);
      TMongoBson.WriteInt32(AStream, Length(Utf8) + 1);
      if Length(Utf8) > 0 then
        AStream.WriteBuffer(Utf8[0], Length(Utf8));
      B := 0;
      AStream.WriteBuffer(B, 1);
    end;
  end
  else if AValue is TJSONObject then
  begin
    TypeByte := BSON_DOCUMENT;
    AStream.WriteBuffer(TypeByte, 1);
    TMongoBson.WriteCString(AStream, AName);
    DocStream := TMemoryStream.Create;
    try
      EncodeDocumentBody(DocStream, TJSONObject(AValue));
      B := 0;
      DocStream.WriteBuffer(B, 1);
      Len := Integer(DocStream.Size) + 4;
      TMongoBson.WriteInt32(AStream, Len);
      AStream.CopyFrom(DocStream, 0);
    finally
      DocStream.Free;
    end;
  end
  else if AValue is TJSONArray then
  begin
    TypeByte := BSON_ARRAY;
    AStream.WriteBuffer(TypeByte, 1);
    TMongoBson.WriteCString(AStream, AName);
    DocStream := TMemoryStream.Create;
    try
      EncodeArrayBody(DocStream, TJSONArray(AValue));
      B := 0;
      DocStream.WriteBuffer(B, 1);
      Len := Integer(DocStream.Size) + 4;
      TMongoBson.WriteInt32(AStream, Len);
      AStream.CopyFrom(DocStream, 0);
    finally
      DocStream.Free;
    end;
  end
  else
    raise EDextBsonException.CreateFmt('Unsupported JSON type for BSON: %s', [AValue.ClassName]);
end;

class function TMongoBson.FromJson(const AJson: string): TBytes;
var
  Root: TJSONValue;
  Body: TMemoryStream;
  OutStream: TMemoryStream;
  Len: Integer;
  B: Byte;
begin
  Root := TJSONObject.ParseJSONValue(AJson);
  if Root = nil then
    raise EDextBsonException.Create('Invalid JSON for BSON encode');
  Body := TMemoryStream.Create;
  OutStream := TMemoryStream.Create;
  try
    if Root is TJSONObject then
      EncodeDocumentBody(Body, TJSONObject(Root))
    else if Root is TJSONArray then
      EncodeArrayBody(Body, TJSONArray(Root))
    else
      raise EDextBsonException.Create('BSON root must be object or array');
    B := 0;
    Body.WriteBuffer(B, 1);
    Len := Integer(Body.Size) + 4;
    WriteInt32(OutStream, Len);
    OutStream.CopyFrom(Body, 0);
    SetLength(Result, OutStream.Size);
    OutStream.Position := 0;
    OutStream.ReadBuffer(Result[0], Length(Result));
  finally
    Root.Free;
    Body.Free;
    OutStream.Free;
  end;
end;

function BytesToHex(const AData: TBytes; AOffset, ACount: Integer): string;
const
  HexChars: array[0..15] of Char = '0123456789abcdef';
var
  i: Integer;
  B: Byte;
begin
  SetLength(Result, ACount * 2);
  for i := 0 to ACount - 1 do
  begin
    B := AData[AOffset + i];
    Result[i * 2 + 1] := HexChars[B shr 4];
    Result[i * 2 + 2] := HexChars[B and $0F];
  end;
end;

function DecodeDocument(const AData: TBytes; var AOffset: Integer): TJSONObject; forward;

function DecodeValue(const AData: TBytes; AType: Byte; var AOffset: Integer): TJSONValue;
var
  StrLen: Integer;
  S: string;
  D: Double;
  N32: Integer;
  N64: Int64;
  B: Byte;
  NestedLen: Integer;
  NestedEnd: Integer;
begin
  case AType of
    BSON_DOUBLE:
      begin
        if AOffset + 8 > Length(AData) then
          raise EDextBsonException.Create('BSON double truncated');
        Move(AData[AOffset], D, 8);
        Inc(AOffset, 8);
        Result := TJSONNumber.Create(D);
      end;
    BSON_STRING:
      begin
        StrLen := TMongoBson.ReadInt32(AData, AOffset);
        Inc(AOffset, 4);
        if (StrLen < 1) or (AOffset + StrLen > Length(AData)) then
          raise EDextBsonException.Create('BSON string truncated');
        S := TEncoding.UTF8.GetString(AData, AOffset, StrLen - 1);
        Inc(AOffset, StrLen);
        Result := TJSONString.Create(S);
      end;
    BSON_DOCUMENT:
      Result := DecodeDocument(AData, AOffset);
    BSON_ARRAY:
      begin
        NestedLen := TMongoBson.ReadInt32(AData, AOffset);
        NestedEnd := AOffset + NestedLen;
        Inc(AOffset, 4);
        Result := TJSONArray.Create;
        while AOffset < NestedEnd - 1 do
        begin
          B := AData[AOffset];
          Inc(AOffset);
          TMongoBson.ReadCString(AData, AOffset); // index name
          TJSONArray(Result).AddElement(DecodeValue(AData, B, AOffset));
        end;
        if (AOffset < Length(AData)) and (AData[AOffset] = 0) then
          Inc(AOffset);
      end;
    BSON_OBJECTID:
      begin
        if AOffset + 12 > Length(AData) then
          raise EDextBsonException.Create('BSON ObjectId truncated');
        S := BytesToHex(AData, AOffset, 12);
        Inc(AOffset, 12);
        Result := TJSONString.Create(S);
      end;
    BSON_BOOL:
      begin
        B := AData[AOffset];
        Inc(AOffset);
        Result := TJSONBool.Create(B <> 0);
      end;
    BSON_NULL:
      Result := TJSONNull.Create;
    BSON_INT32:
      begin
        N32 := TMongoBson.ReadInt32(AData, AOffset);
        Inc(AOffset, 4);
        Result := TJSONNumber.Create(N32);
      end;
    BSON_INT64:
      begin
        if AOffset + 8 > Length(AData) then
          raise EDextBsonException.Create('BSON int64 truncated');
        Move(AData[AOffset], N64, 8);
        Inc(AOffset, 8);
        Result := TJSONNumber.Create(N64);
      end;
  else
    raise EDextBsonException.CreateFmt('Unsupported BSON type $%x', [AType]);
  end;
end;

function DecodeDocument(const AData: TBytes; var AOffset: Integer): TJSONObject;
var
  DocLen: Integer;
  DocEnd: Integer;
  TypeByte: Byte;
  Name: string;
begin
  DocLen := TMongoBson.ReadInt32(AData, AOffset);
  DocEnd := AOffset + DocLen;
  Inc(AOffset, 4);
  Result := TJSONObject.Create;
  try
    while AOffset < DocEnd - 1 do
    begin
      TypeByte := AData[AOffset];
      Inc(AOffset);
      Name := TMongoBson.ReadCString(AData, AOffset);
      Result.AddPair(Name, DecodeValue(AData, TypeByte, AOffset));
    end;
    if (AOffset < Length(AData)) and (AData[AOffset] = 0) then
      Inc(AOffset);
  except
    Result.Free;
    raise;
  end;
end;

class function TMongoBson.ToJson(const ABson: TBytes; AOffset: Integer): string;
var
  Offset: Integer;
  Doc: TJSONObject;
begin
  Offset := AOffset;
  Doc := DecodeDocument(ABson, Offset);
  try
    Result := Doc.ToJSON;
  finally
    Doc.Free;
  end;
end;

end.
