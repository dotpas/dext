{***************************************************************************}
{                                                                           }
{           Dext Framework                                                  }
{                                                                           }
{           Copyright (C) 2026 Cesar Romero & Dext Contributors             }
{                                                                           }
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-12-12                                                      }
{                                                                           }
{  S89 — Non-string keyed DI helpers (encode Integer/Guid → string key).    }
{                                                                           }
{***************************************************************************}
unit Dext.DI.ServiceKeys;

{$I Dext.inc}

interface

uses
  System.SysUtils,
  System.Rtti;

type
  /// <summary>Encodes non-string service keys for the string-keyed DI surface.</summary>
  TServiceKey = record
    class function FromInteger(AValue: Integer): string; static;
    class function FromInt64(AValue: Int64): string; static;
    class function FromGuid(const AValue: TGUID): string; static;
    class function FromTValue(const AValue: TValue): string; static;
    class function TryParseInteger(const AKey: string; out AValue: Integer): Boolean; static;
  end;

implementation

class function TServiceKey.FromInteger(AValue: Integer): string;
begin
  Result := 'i:' + IntToStr(AValue);
end;

class function TServiceKey.FromInt64(AValue: Int64): string;
begin
  Result := 'l:' + IntToStr(AValue);
end;

class function TServiceKey.FromGuid(const AValue: TGUID): string;
begin
  Result := 'g:' + GUIDToString(AValue);
end;

class function TServiceKey.FromTValue(const AValue: TValue): string;
begin
  if AValue.IsEmpty then
    Exit('');
  case AValue.Kind of
    tkInteger:
      Result := FromInteger(AValue.AsInteger);
    tkInt64:
      Result := FromInt64(AValue.AsInt64);
  else
    if AValue.TypeInfo = TypeInfo(TGUID) then
      Result := FromGuid(AValue.AsType<TGUID>)
    else
      Result := AValue.ToString;
  end;
end;

class function TServiceKey.TryParseInteger(const AKey: string; out AValue: Integer): Boolean;
begin
  Result := False;
  AValue := 0;
  if AKey.StartsWith('i:') then
    Result := TryStrToInt(Copy(AKey, 3, MaxInt), AValue);
end;

end.
