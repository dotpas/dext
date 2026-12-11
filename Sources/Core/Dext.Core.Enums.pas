unit Dext.Core.Enums;

interface

{$I Dext.inc}

uses
  System.SysUtils,
  System.TypInfo,
  System.Rtti,
  System.Types;

type
  /// <summary>
  ///   Utility for manipulating enumerated types in Dext style.
  /// </summary>
  /// <remarks>
  ///   Works only with enumerations that have type info. Enumerations with
  ///   explicit values (discontiguous, or not starting at zero) have no type
  ///   info and are not supported.
  /// </remarks>
  EnumValue = class
  private
    class function TypeName<T>: string; static;
  public
    class function AsInteger<T>(const AValue: T): Integer; static; inline;
    class function AsString<T>(const AValue: T): string; static;
    /// <summary>Name of the enum value with the given ordinal. Raises EConvertError when the ordinal is out of range.</summary>
    class function GetName<T>(const AValue: Integer): string; static;
    /// <summary>Ordinal of the enum value with the given name (case-insensitive), or -1 when there is none.</summary>
    class function GetValue<T>(const AName: string): Integer; static;
    class function IsValid<T>(const AValue: Integer): Boolean; overload; static;
    class function IsValid<T>(const AValue: T): Boolean; overload; static;
    /// <summary>True when T is an enumeration with type info.</summary>
    class function IsEnum<T>: Boolean; static;
    class function TryParse<T>(const AValue: string; out AEnum: T): Boolean; overload; static;
    class function TryParse<T>(const AValue: Integer; out AEnum: T): Boolean; overload; static;
    /// <summary>Converts a name (case-insensitive) to the enum value. Raises EConvertError when the name is not a value of T.</summary>
    class function Parse<T>(const AValue: string): T; overload; static;
    /// <summary>Converts an ordinal to the enum value. Raises EConvertError when the ordinal is out of range.</summary>
    class function Parse<T>(const AValue: Integer): T; overload; static;
    class function GetNames<T>: TArray<string>; static;
    class function GetValues<T>: TArray<T>; static;
  end;

implementation

{ TEnum }

class function EnumValue.AsInteger<T>(const AValue: T): Integer;
begin
  Result := TValue.From<T>(AValue).AsOrdinal;
end;

class function EnumValue.AsString<T>(const AValue: T): string;
begin
  Result := GetEnumName(TypeInfo(T), AsInteger<T>(AValue));
end;

class function EnumValue.TypeName<T>: string;
begin
  Result := string(PTypeInfo(TypeInfo(T))^.Name);
end;

class function EnumValue.IsEnum<T>: Boolean;
var
  Info: PTypeInfo;
begin
  Info := TypeInfo(T);
  Result := (Info <> nil) and (Info^.Kind = tkEnumeration);
end;

class function EnumValue.GetName<T>(const AValue: Integer): string;
begin
  if not IsValid<T>(AValue) then
    raise EConvertError.CreateFmt('%d is not a valid ordinal of %s', [AValue, TypeName<T>]);
  Result := GetEnumName(TypeInfo(T), AValue);
end;

class function EnumValue.GetValue<T>(const AName: string): Integer;
begin
  Result := GetEnumValue(TypeInfo(T), AName);
  if not IsValid<T>(Result) then
    Result := -1;
end;

class function EnumValue.IsValid<T>(const AValue: T): Boolean;
begin
  Result := IsValid<T>(AsInteger<T>(AValue));
end;

class function EnumValue.Parse<T>(const AValue: string): T;
begin
  if not TryParse<T>(AValue, Result) then
    raise EConvertError.CreateFmt('''%s'' is not a valid value of %s', [AValue, TypeName<T>]);
end;

class function EnumValue.Parse<T>(const AValue: Integer): T;
begin
  if not TryParse<T>(AValue, Result) then
    raise EConvertError.CreateFmt('%d is not a valid ordinal of %s', [AValue, TypeName<T>]);
end;

class function EnumValue.GetNames<T>: TArray<string>;
var
  Data: PTypeData;
  I: Integer;
begin
  Data := GetTypeData(TypeInfo(T));
  SetLength(Result, Data.MaxValue - Data.MinValue + 1);
  for I := Data.MinValue to Data.MaxValue do
    Result[I - Data.MinValue] := GetEnumName(TypeInfo(T), I);
end;

class function EnumValue.GetValues<T>: TArray<T>;
var
  Data: PTypeData;
  I: Integer;
begin
  Data := GetTypeData(TypeInfo(T));
  SetLength(Result, Data.MaxValue - Data.MinValue + 1);
  for I := Data.MinValue to Data.MaxValue do
  begin
    if not TryParse<T>(I, Result[I - Data.MinValue]) then
       FillChar(Result[I - Data.MinValue], SizeOf(T), 0);
  end;
end;

class function EnumValue.IsValid<T>(const AValue: Integer): Boolean;
var
  Data: PTypeData;
begin
  Data := GetTypeData(TypeInfo(T));
  Result := (AValue >= Data.MinValue) and (AValue <= Data.MaxValue);
end;

class function EnumValue.TryParse<T>(const AValue: string; out AEnum: T): Boolean;
var
  IntValue: Integer;
begin
  IntValue := GetEnumValue(TypeInfo(T), AValue);
  Result := TryParse<T>(IntValue, AEnum);
end;

class function EnumValue.TryParse<T>(const AValue: Integer; out AEnum: T): Boolean;
begin
  Result := IsValid<T>(AValue);
  if Result then
  begin
    // Enums can be 1, 2 or 4 bytes. Integer is always 4.
    // Move is the most reliable way to perform this ordinal conversion without EInvalidCast.
    FillChar(AEnum, SizeOf(T), 0);
    Move(AValue, AEnum, SizeOf(T));
  end;
end;

end.
