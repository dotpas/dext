{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
{  Builds an HTTP/1.1 response header block without a fixed stack buffer.   }
{***************************************************************************}
unit Dext.Server.ResponseHeaders;

interface

uses
  System.SysUtils;

const
  /// <summary>Largest response header block the native server will send.</summary>
  MaxResponseHeaderBytes = 64 * 1024;

/// <summary>
///   Appends AText to ABuffer. Returns False when the header block would
///   pass AMaxBytes. The buffer grows as needed and never writes past its length.
/// </summary>
function AppendResponseHeaderBytes(var ABuffer: TBytes; var ALength: Integer;
  const AText: string; AMaxBytes: Integer = MaxResponseHeaderBytes): Boolean;

implementation

function AppendResponseHeaderBytes(var ABuffer: TBytes; var ALength: Integer;
  const AText: string; AMaxBytes: Integer): Boolean;
var
  Need: Integer;
  I: Integer;
  NewLen: Integer;
begin
  Result := True;
  if AText = '' then
    Exit;
  if AMaxBytes <= 0 then
    AMaxBytes := MaxResponseHeaderBytes;
  Need := ALength + Length(AText);
  if Need > AMaxBytes then
    Exit(False);
  if Need > Length(ABuffer) then
  begin
    NewLen := Length(ABuffer);
    if NewLen < 256 then
      NewLen := 256;
    while NewLen < Need do
      NewLen := NewLen * 2;
    if NewLen > AMaxBytes then
      NewLen := AMaxBytes;
    SetLength(ABuffer, NewLen);
  end;
  for I := 1 to Length(AText) do
  begin
    ABuffer[ALength] := Byte(AText[I]);
    Inc(ALength);
  end;
end;

end.
