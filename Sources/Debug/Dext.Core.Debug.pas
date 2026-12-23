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
{***************************************************************************}
{                                                                           }
{  Author:  Cesar Romero                                                    }
{  Created: 2026-03-30                                                      }
{                                                                           }
{  Dext.Core.Debug - Stack Trace + MAP File Symbol Resolution               }
{                                                                           }
{  MAP file is loaded lazily on first exception (not at startup).           }
{  Uses pre-allocated ring buffer for zero-allocation exception handling.   }
{                                                                           }
{***************************************************************************}
unit Dext.Core.Debug;

interface

uses
{$IFDEF MSWINDOWS}
  Winapi.Windows,
  Winapi.Messages,
{$ENDIF}
  System.SysUtils;

const
  /// <summary>Hard cap for captured frames (buffer size). Use Options.MaxFrames to choose how many.</summary>
  DBG_STACK_LENGTH = 64;

type
  TDbgInfoStack = array[0..DBG_STACK_LENGTH - 1] of Pointer;
  PDbgInfoStack = ^TDbgInfoStack;
  PExceptionRecord = System.PExceptionRecord;

  /// <summary>
  ///   Configuration options for the symbol resolver and stack trace capture.
  /// </summary>
  TDbgOptions = record
    /// <summary>If True, waits for the .map file to be processed before returning the stack trace.</summary>
    WaitOnResolve: Boolean;
    /// <summary>If True, only attempts resolution if the .map file is already loaded (otherwise shows hex).</summary>
    ResolveOnlyIfLoaded: Boolean;
    /// <summary>If True, loads the .map file on a background thread.</summary>
    AsyncLoad: Boolean;
    /// <summary>
    ///   How many frames to capture (1..DBG_STACK_LENGTH). Analogous to FastMM5
    ///   StackDepth. Default 32.
    /// </summary>
    MaxFrames: Integer;
    procedure InitDefaults;
  end;

  /// <summary>
  ///   Provides tools for capturing stack traces and resolving memory addresses to symbols using MAP files.
  /// </summary>
  TStackTrace = record
  public
    class var Options: TDbgOptions;
    /// <summary>Ensures the background loader for the MAP file is started.</summary>
    class procedure EnsureInitialized; static;
    /// <summary>Captures the current call stack as a formatted string.</summary>
    class function Capture(FramesToSkip: Integer = 2): string; static;
    /// <summary>Resolves a memory address to a human-readable symbol (Unit.Procedure + Offset).</summary>
    class function ResolveAddress(Address: Pointer): string; static;
    /// <summary>
    ///   True when a MAP line of SourceFile can name the location of a frame
    ///   in SymbolName: the file's unit is the symbol's unit prefix
    ///   ("Unit.Type.Method"), the declaring unit in braces
    ///   ("Unit.{Declaring}Type&lt;T&gt;.Method"), or DeclaringUnit, the unit
    ///   that declares the symbol's type when the MAP knows it. A generic
    ///   instantiated in another unit also carries lines inlined from a third
    ///   unit; those do not belong to the frame.
    /// </summary>
    class function SourceBelongsToSymbol(const SourceFile,
      SymbolName: string; const DeclaringUnit: string = ''): Boolean; static;
  end;

{$IFDEF MSWINDOWS}
function RtlCaptureStackBackTrace(FramesToSkip: ULONG; FramesToCapture: ULONG;
  BackTrace: Pointer; BackTraceHash: PULONG): USHORT; stdcall; external 'kernel32.dll';
{$ENDIF}

implementation

uses
  System.Classes,
  System.IOUtils,
  System.Generics.Defaults,
  System.Generics.Collections,
  System.Threading,
  System.SyncObjs,
  Dext.Threading.Async,
  Dext.Threading.CancellationToken;

const
  STACK_POOL_SIZE = 8;

type
  TMapSymbol = record
    RVA: NativeUInt;
    Name: string;
  end;

  TMapLine = record
    RVA: NativeUInt;
    Line: Integer;
    SourceFile: string;
    // The unit compiled in this MAP section: "Line numbers for Unit(File)".
    SectionUnit: string;
  end;

var
  StackPool: array[0..STACK_POOL_SIZE - 1] of TDbgInfoStack;
  StackPoolIndex: Integer = 0;

  MapSymbols: TArray<TMapSymbol>;
  MapSymbolCount: Integer = 0;
  MapLines: TArray<TMapLine>;
  MapLineCount: Integer = 0;
  MapLoaded: Boolean = False;
  MapLoadAttempted: Boolean = False; // Lazy: only try once
  MapModuleBase: NativeUInt = 0;
  MapModuleSize: NativeUInt = 0;
  
  MapLoadTask: IAsyncTask = nil;
  MapLoadTokenSource: TCancellationTokenSource = nil;
  MapReadyEvent: TEvent = nil;
  // Set by finalization: a background load still parsing the .map must stop
  // before the unit releases its globals (otherwise: leak or hang at exit).
  MapLoadCancelled: Boolean = False;

{ PE Header Helpers }

{$IFDEF MSWINDOWS}
procedure ReadPEInfo(Module: HMODULE; out ImageBase, SizeOfImage: NativeUInt);
var
  P: PByte;
  PEOff: Integer;
  Magic: Word;
begin
  ImageBase := $400000;
  SizeOfImage := $1000000;
  try
    P := PByte(Module);
    if PWord(P)^ <> $5A4D then Exit;
    PEOff := PInteger(P + $3C)^;
    if PCardinal(P + PEOff)^ <> $4550 then Exit;
    
    Magic := PWord(P + PEOff + 24)^;
    if Magic = $010B then // PE32
    begin
      ImageBase := PCardinal(P + PEOff + 24 + 28)^;
      SizeOfImage := PCardinal(P + PEOff + 24 + 56)^;
    end
    else if Magic = $020B then // PE32+
    begin
      {$IFDEF WIN64}
      ImageBase := PUInt64(P + PEOff + 24 + 24)^;
      {$ELSE}
      ImageBase := PCardinal(P + PEOff + 24 + 24)^; // Just read low 32 bits if on 32-bit (rare for PE32+)
      {$ENDIF}
      SizeOfImage := PCardinal(P + PEOff + 24 + 56)^;
    end;
  except
  end;
end;
{$ENDIF}

{ MAP File Parser - Optimized bulk read }

procedure LoadMapFile;
var
  MapPath: string;
  Stream: TFileStream;
  Buf: TBytes;
  BufLen: Integer;
  Pos, LineStart, I: Integer;
  InPublics, InLines, InSegments: Boolean;
  CurrentSource, CurrentUnit: string;
  // Distance of each code segment from .text (0001), from the segment table
  // at the top of the map: .itext (0002) holds the program block and the
  // initialization sections. -1 means "not a code segment we know".
  SegVA: array[1..9] of Int64;
  SegDelta: array[1..9] of Int64;
  {$IFDEF MSWINDOWS}
  ImageBase: NativeUInt;
  {$ENDIF}

  function GetLine(out S: string): Boolean;
  begin
    if Pos > BufLen then Exit(False);
    LineStart := Pos;
    while (Pos <= BufLen) and (Buf[Pos - 1] <> 10) do Inc(Pos);
    // Remove CR+LF
    I := Pos - 1;
    if (I >= LineStart) and (Buf[I - 1] = 13) then Dec(I);
    
    if I >= LineStart then
      SetString(S, PAnsiChar(@Buf[LineStart - 1]), I - LineStart + 1)
    else
      S := '';
      
    Inc(Pos); // skip LF
    Result := True;
  end;

  function ParseHex8(Idx: Integer): Int64;
  var
    J: Integer;
    C: Byte;
    V: Int64;
  begin
    // Fast hex parse of 8 chars at position Idx (1-based in string)
    V := 0;
    for J := Idx to Idx + 7 do
    begin
      C := Byte(Buf[LineStart - 1 + J - 1]);
      if (C >= Byte('0')) and (C <= Byte('9')) then
        V := (V shl 4) or (C - Byte('0'))
      else if (C >= Byte('A')) and (C <= Byte('F')) then
        V := (V shl 4) or (C - Byte('A') + 10)
      else if (C >= Byte('a')) and (C <= Byte('f')) then
        V := (V shl 4) or (C - Byte('a') + 10)
      else
        Exit(-1);
    end;
    Result := V;
  end;

  procedure GrowSymbols; inline;
  begin
    if MapSymbolCount >= Length(MapSymbols) then
      SetLength(MapSymbols, Length(MapSymbols) * 2);
  end;

  procedure GrowLines; inline;
  begin
    if MapLineCount >= Length(MapLines) then
      SetLength(MapLines, Length(MapLines) * 2);
  end;

  function CodeSegmentDelta(const SegText: string): Int64;
  var
    Seg: Integer;
  begin
    // "0001" -> 0, "0002" -> distance of .itext from .text, else -1
    Seg := StrToIntDef(SegText, 0);
    if (Seg < Low(SegDelta)) or (Seg > High(SegDelta)) then
      Exit(-1);
    Result := SegDelta[Seg];
  end;

  procedure ParseSegmentLine(const S: string);
  var
    Seg, P: Integer;
    VA: Int64;
    Rest: string;
  begin
    // Format: " 0002:006A8000 00002920H .itext                  ICODE"
    Rest := TrimLeft(S);
    if (Length(Rest) < 14) or (Rest[5] <> ':') then Exit;
    Seg := StrToIntDef(Copy(Rest, 1, 4), 0);
    if (Seg < Low(SegVA)) or (Seg > High(SegVA)) then Exit;
    P := 6;
    while (P <= Length(Rest)) and (Rest[P] > ' ') do Inc(P);
    VA := StrToInt64Def('$' + Copy(Rest, 6, P - 6), -1);
    if VA < 0 then Exit;
    Rest := TrimRight(Rest);
    if Rest.EndsWith(' CODE') or Rest.EndsWith(' ICODE') then
      SegVA[Seg] := VA;
  end;

  procedure ResolveSegmentDeltas;
  var
    Seg: Integer;
  begin
    for Seg := Low(SegDelta) to High(SegDelta) do
      if (SegVA[1] >= 0) and (SegVA[Seg] >= 0) then
        SegDelta[Seg] := SegVA[Seg] - SegVA[1]
      else
        SegDelta[Seg] := -1;
    SegDelta[1] := 0;
  end;

  procedure ParsePublicLine(const S: string);
  var
    Off, Delta: Int64;
    SymName: string;
  begin
    // Format: " 0001:XXXXXXXX       SymbolName"
    if Length(S) < 14 then Exit;
    if S[5] <> ':' then Exit;
    Delta := CodeSegmentDelta(Copy(S, 1, 4)); // code segments only
    if Delta < 0 then Exit;

    Off := StrToInt64Def('$' + Copy(S, 6, 8), -1);
    if Off < 0 then Exit;
    Off := Off + Delta;

    SymName := TrimLeft(Copy(S, 14, Length(S)));
    if (SymName = '') or SymName.StartsWith('..') then Exit;

    GrowSymbols;
    // Map offsets for 0001: (CODE) are already RVAs (they match Address - MapModuleBase)
    MapSymbols[MapSymbolCount].RVA := NativeUInt(Off);
    MapSymbols[MapSymbolCount].Name := SymName;
    Inc(MapSymbolCount);
  end;

  procedure ParseLineNumbers(const S: string; const Source, SectionUnit: string);
  var
    P, PLen, NumStart, LN: Integer;
    Off, Delta: Int64;
  begin
    P := 1;
    PLen := Length(S);
    while P <= PLen do
    begin
      while (P <= PLen) and (S[P] <= ' ') do Inc(P);
      if P > PLen then Break;

      NumStart := P;
      while (P <= PLen) and (S[P] >= '0') and (S[P] <= '9') do Inc(P);
      if P = NumStart then Break;
      LN := StrToIntDef(Copy(S, NumStart, P - NumStart), 0);
      if LN = 0 then Break;

      while (P <= PLen) and (S[P] <= ' ') do Inc(P);
      if P + 12 > PLen + 1 then Break;
      Delta := CodeSegmentDelta(Copy(S, P, 4));
      if Delta < 0 then
      begin
        while (P <= PLen) and (S[P] > ' ') do Inc(P);
        Continue;
      end;
      if S[P + 4] <> ':' then Break;

      Off := StrToInt64Def('$' + Copy(S, P + 5, 8), -1);
      if Off >= 0 then
      begin
        Off := Off + Delta;
        GrowLines;
        // Map offsets for 0001: (CODE) are already RVAs
        MapLines[MapLineCount].RVA := NativeUInt(Off);
        MapLines[MapLineCount].Line := LN;
        MapLines[MapLineCount].SourceFile := Source;
        MapLines[MapLineCount].SectionUnit := SectionUnit;
        Inc(MapLineCount);
      end;
      P := P + 13;
    end;
  end;

var
  S: string;
begin
  try
    if MapLoadAttempted then Exit;
    MapLoadAttempted := True;
    if MapLoadCancelled then Exit;
    
    try
      MapPath := ChangeFileExt(ParamStr(0), '.map');
    if not FileExists(MapPath) then
    begin
      // Check Output directory (common in Dext build layout)
      MapPath := System.IOUtils.TPath.GetDirectoryName(ParamStr(0));
      MapPath := System.IOUtils.TPath.Combine(System.IOUtils.TPath.GetDirectoryName(MapPath), 'Output');
      MapPath := System.IOUtils.TPath.Combine(MapPath, ChangeFileExt(ExtractFileName(ParamStr(0)), '.map'));
      if not FileExists(MapPath) then Exit;
    end;

    {$IFDEF MSWINDOWS}
    MapModuleBase := NativeUInt(GetModuleHandle(nil));
    ReadPEInfo(HMODULE(MapModuleBase), ImageBase, MapModuleSize);
    {$ELSE}
    MapModuleBase := 0;
    MapModuleSize := 0;
    {$ENDIF}

  // Read entire file into memory for fast parsing
  Stream := TFileStream.Create(MapPath, fmOpenRead or fmShareDenyNone);
  try
    BufLen := Stream.Size;
    SetLength(Buf, BufLen);
    Stream.ReadBuffer(Buf[0], BufLen);
  finally
    Stream.Free;
  end;

  SetLength(MapSymbols, 8192);
  SetLength(MapLines, 32768);
  InPublics := False;
  InLines := False;
  InSegments := True;
  CurrentSource := '';
  for I := Low(SegVA) to High(SegVA) do
  begin
    SegVA[I] := -1;
    SegDelta[I] := -1;
  end;
  SegDelta[1] := 0;
  Pos := 1;

  while GetLine(S) do
  begin
    if MapLoadCancelled then
      Break;

    if InSegments then
    begin
      if System.Pos('Detailed map of segments', S) > 0 then
      begin
        InSegments := False;
        ResolveSegmentDeltas;
      end
      else
        ParseSegmentLine(S);
      Continue;
    end;

    if System.Pos('Publics by Value', S) > 0 then
    begin
      InPublics := True;
      InLines := False;
      Continue;
    end;

    if System.Pos('Line numbers for ', S) > 0 then
    begin
      InPublics := False;
      InLines := True;
      // Extract source filename from "Line numbers for Unit(File.pas) segment .text"
      I := System.Pos('(', S);
      CurrentUnit := '';
      if I > 0 then
      begin
        CurrentUnit := Trim(Copy(S, 18, I - 18));
        CurrentSource := Copy(S, I + 1, Length(S));
        I := System.Pos(')', CurrentSource);
        if I > 0 then CurrentSource := Copy(CurrentSource, 1, I - 1);
      end
      else
      begin
        CurrentSource := Copy(S, 18, Length(S));
        I := System.Pos(' segment', CurrentSource);
        if I > 0 then CurrentSource := Copy(CurrentSource, 1, I - 1);
      end;
      CurrentSource := Trim(CurrentSource);
      Continue;
    end;

    if System.Pos('Bound resource', S) > 0 then
    begin
      InPublics := False;
      InLines := False;
      Continue;
    end;

    if InPublics then
      ParsePublicLine(TrimLeft(S))
    else if InLines and (Length(S) > 5) and (S[1] <= ' ') then
      ParseLineNumbers(S, CurrentSource, CurrentUnit);
  end;

    // Free raw buffer
    SetLength(Buf, 0);

    if MapLoadCancelled then
    begin
      MapSymbols := nil;
      MapSymbolCount := 0;
      MapLines := nil;
      MapLineCount := 0;
      Exit;
    end;

    SetLength(MapSymbols, MapSymbolCount);
    SetLength(MapLines, MapLineCount);
    // The lookups are binary searches by RVA. The .itext sections come
    // interleaved with .text in the map, so the tables are sorted here.
    TArray.Sort<TMapSymbol>(MapSymbols, TComparer<TMapSymbol>.Construct(
      function(const A, B: TMapSymbol): Integer
      begin
        if A.RVA < B.RVA then Result := -1
        else if A.RVA > B.RVA then Result := 1
        else Result := 0;
      end));
    TArray.Sort<TMapLine>(MapLines, TComparer<TMapLine>.Construct(
      function(const A, B: TMapLine): Integer
      begin
        if A.RVA < B.RVA then Result := -1
        else if A.RVA > B.RVA then Result := 1
        else Result := 0;
      end));
    MapLoaded := (MapSymbolCount > 0);
    except
      on E: Exception do
      begin
        // A broken .map must not stop the process: the frames fall back to
        // module + offset. Tell an attached debugger; never write a file.
        {$IFDEF MSWINDOWS}
        OutputDebugString(PChar('Dext MAP error: ' + E.ClassName + ' - ' +
          E.Message));
        {$ENDIF}
      end;
    end;
  finally
    if Assigned(MapReadyEvent) then
      MapReadyEvent.SetEvent;
  end;
end;

procedure EnsureMapLoaded; inline;
begin
  if not MapLoadAttempted then
    LoadMapFile;
    
  if Assigned(MapReadyEvent) and TStackTrace.Options.WaitOnResolve then
    MapReadyEvent.WaitFor(60000); // Aguarda até 60s o processamento do .map para não mostrar hex "inútil"
end;

{ Binary Search }

function FindNearestSymbol(RVA: NativeUInt; out Name: string; out Delta, SymRVA, NextSymRVA: NativeUInt): Boolean;
var
  Lo, Hi, Mid: Integer;
begin
  Result := False;
  SymRVA := 0;
  NextSymRVA := High(NativeUInt);
  if MapSymbolCount = 0 then Exit;
  Lo := 0;
  Hi := MapSymbolCount - 1;
  while Lo <= Hi do
  begin
    Mid := (Lo + Hi) shr 1;
    if MapSymbols[Mid].RVA <= RVA then Lo := Mid + 1
    else Hi := Mid - 1;
  end;
  if Hi >= 0 then
  begin
    Name := MapSymbols[Hi].Name;
    SymRVA := MapSymbols[Hi].RVA;
    Delta := RVA - SymRVA;
    if Hi + 1 < MapSymbolCount then
      NextSymRVA := MapSymbols[Hi + 1].RVA
    else
      NextSymRVA := High(NativeUInt);
    Result := True;
  end;
end;

function TypeDeclaredInUnit(const UnitName, TypeName: string): Boolean;
var
  I: Integer;
  Prefix, Name: string;
begin
  // True when the MAP has a public symbol "UnitName.TypeName." or
  // "UnitName.TypeName<": that unit declares the type.
  Result := False;
  if (UnitName = '') or (TypeName = '') then Exit;
  Prefix := UnitName + '.' + TypeName;
  for I := 0 to MapSymbolCount - 1 do
  begin
    Name := MapSymbols[I].Name;
    if (Length(Name) > Length(Prefix)) and
       Name.StartsWith(Prefix, True) and
       CharInSet(Name[Length(Prefix) + 1], ['.', '<']) then
      Exit(True);
  end;
end;

function DeclaringUnitOf(const SymName, SectionUnit, SourceFile: string): string;
var
  Rest, TypeName, SourceUnit: string;
  I: Integer;
begin
  // "Testes.Fatura.ShouldAction.Throw<T>" compiled in Testes.Fatura: the
  // type is ShouldAction. The line's file names the candidate unit.
  Result := '';
  if (SectionUnit = '') or not SymName.StartsWith(SectionUnit + '.', True) then
    Exit;
  Rest := Copy(SymName, Length(SectionUnit) + 2, MaxInt);
  I := 1;
  while (I <= Length(Rest)) and not CharInSet(Rest[I], ['.', '<']) do
    Inc(I);
  TypeName := Copy(Rest, 1, I - 1);
  SourceUnit := ChangeFileExt(ExtractFileName(SourceFile), '');
  if TypeDeclaredInUnit(SourceUnit, TypeName) then
    Result := SourceUnit;
end;

function FindNearestLine(RVA, SymRVA, NextSymRVA: NativeUInt;
  const SymName: string; out SourceFile: string; out LineNum: Integer): Boolean;
var
  Lo, Hi, Mid: Integer;
begin
  // Nearest line with LineRVA <= address is NOT enough: units without line
  // numbers inherit the previous unit's last line (often System.Generics.*).
  // Only accept a line that falls inside the current public symbol's RVA span
  // and whose file belongs to the symbol: a generic instantiated in another
  // unit carries lines inlined from a third unit (Dext.Collections.Comparers
  // inside ShouldAction.Throw<T>), and those would name the wrong file.
  Result := False;
  if MapLineCount = 0 then Exit;
  Lo := 0;
  Hi := MapLineCount - 1;
  while Lo <= Hi do
  begin
    Mid := (Lo + Hi) shr 1;
    if MapLines[Mid].RVA <= RVA then Lo := Mid + 1
    else Hi := Mid - 1;
  end;
  while (Hi >= 0) and (MapLines[Hi].RVA >= SymRVA) do
  begin
    if (MapLines[Hi].RVA < NextSymRVA) and
       TStackTrace.SourceBelongsToSymbol(MapLines[Hi].SourceFile, SymName,
         DeclaringUnitOf(SymName, MapLines[Hi].SectionUnit,
           MapLines[Hi].SourceFile)) then
    begin
      SourceFile := MapLines[Hi].SourceFile;
      LineNum := MapLines[Hi].Line;
      Exit(True);
    end;
    Dec(Hi);
  end;
end;

{ Module Resolution }

{$IFDEF MSWINDOWS}
function GetModuleFromAddress(Address: Pointer): HMODULE;
var
  MemInfo: TMemoryBasicInformation;
begin
  Result := 0;
  try
    if VirtualQuery(Address, MemInfo, SizeOf(MemInfo)) = SizeOf(MemInfo) then
      Result := HMODULE(MemInfo.AllocationBase);
  except
    Result := 0;
  end;
end;

function GetModuleNameFromHandle(Module: HMODULE): string;
var
  Buf: array[0..MAX_PATH] of Char;
begin
  try
    if GetModuleFileName(Module, Buf, MAX_PATH) > 0 then
      Result := ExtractFileName(Buf)
    else
      Result := '???';
  except
    Result := '???';
  end;
end;
{$ENDIF}

{ Address Resolution }

function ResolveAddr(Address: Pointer): string;
label
  Fallback;
var
  Offset: NativeUInt;
  SymName, SourceFile: string;
  SymDelta, SymRVA, NextSymRVA: NativeUInt;
  LineNum: Integer;
  {$IFDEF MSWINDOWS}
  Module: HMODULE;
  {$ENDIF}
begin
  if TStackTrace.Options.ResolveOnlyIfLoaded and not MapLoaded then
    goto Fallback;

  if MapLoaded and (MapModuleBase <> 0) and
     (NativeUInt(Address) >= MapModuleBase) and
     (NativeUInt(Address) < MapModuleBase + MapModuleSize) then
  begin
    Offset := NativeUInt(Address) - MapModuleBase;
    
    // In PE32/PE64, Delphi's 0001: CODE segment maps to RVA $1000.
    // So the offsets in the .map file are $1000 less than the execution RVA.
    if Offset >= $1000 then
      Offset := Offset - $1000;

    if FindNearestSymbol(Offset, SymName, SymDelta, SymRVA, NextSymRVA) then
    begin
      if SymDelta = 0 then
        Result := SymName
      else
        Result := Format('%s + $%x', [SymName, SymDelta]);

      // Line lookup is clamped to [SymRVA, NextSymRVA) so we never attribute
      // this frame to a previous unit's last line (e.g. Generics.Defaults).
      if FindNearestLine(Offset, SymRVA, NextSymRVA, SymName, SourceFile, LineNum) then
        Result := Result + Format(' (%s:%d)', [SourceFile, LineNum]);
      Exit;
    end;
  end;

Fallback:
  // Fallback: module + offset
  {$IFDEF MSWINDOWS}
  Module := GetModuleFromAddress(Address);
  if Module <> 0 then
  begin
    Offset := NativeUInt(Address) - NativeUInt(Module);
    Result := Format('%s + $%x', [GetModuleNameFromHandle(Module), Offset]);
  end
  else
    Result := Format('$%p', [Address]);
  {$ELSE}
  Result := Format('$%p', [Address]);
  {$ENDIF}
end;

{ Stack Capture & Formatting }

function EffectiveMaxFrames: Integer; inline;
begin
  Result := TStackTrace.Options.MaxFrames;
  if Result < 1 then
    Result := 32;
  if Result > DBG_STACK_LENGTH then
    Result := DBG_STACK_LENGTH;
end;

{$IFDEF MSWINDOWS}
procedure GetCallStackOS(var Stack: TDbgInfoStack; FramesToSkip: Integer);
begin
  FillChar(Stack, SizeOf(Stack), 0);
  RtlCaptureStackBackTrace(FramesToSkip, ULONG(EffectiveMaxFrames), @Stack[0], nil);
end;
{$ENDIF}

{$IFDEF LINUX}
// Linux: backtrace() walks the stack through the unwind tables the compiler
// emits, and an external symbolizer (llvm-symbolizer or addr2line) reads the
// DWARF debug information of the executable to name each frame. Without a
// symbolizer, a frame is shown as module + offset, which the same tools
// resolve later. Build the tests with debug information (-V) and without
// optimization ($O-): an optimized build folds small routines into their
// callers, and their frames disappear.
const
  LibC = 'libc.so.6';

type
  TDlInfo = record
    dli_fname: PAnsiChar;
    dli_fbase: Pointer;
    dli_sname: PAnsiChar;
    dli_saddr: Pointer;
  end;

function backtrace(Buffer: PPointer; Size: Integer): Integer; cdecl; external LibC name 'backtrace';
function dladdr(Addr: Pointer; var Info: TDlInfo): Integer; cdecl; external LibC name 'dladdr';
function popen(Command, Mode: PAnsiChar): Pointer; cdecl; external LibC name 'popen';
function pclose(Stream: Pointer): Integer; cdecl; external LibC name 'pclose';
function fgets(S: PAnsiChar; Size: Integer; Stream: Pointer): PAnsiChar; cdecl; external LibC name 'fgets';

type
  TSymbolizerKind = (skUnknown, skNone, skLlvm, skAddr2Line);

var
  SymbolizerKind: TSymbolizerKind = skUnknown;
  SymbolizerPath: string;

procedure GetCallStackOS(var Stack: TDbgInfoStack; FramesToSkip: Integer);
var
  // On the stack, not the heap: the exception hook runs while an exception is
  // being raised, and the memory leak monitor may be counting blocks
  Raw: array[0..DBG_STACK_LENGTH + 15] of Pointer;
  Count, I: Integer;
begin
  FillChar(Stack, SizeOf(Stack), 0);
  Count := backtrace(@Raw[0], Length(Raw));
  for I := 0 to EffectiveMaxFrames - 1 do
    if I + FramesToSkip < Count then
      Stack[I] := Raw[I + FramesToSkip];
end;

function RunCommand(const Command: string): TArray<string>;
var
  Pipe: Pointer;
  Buffer: array[0..4095] of AnsiChar;
  Lines: TStringList;
begin
  Result := nil;
  Pipe := popen(PAnsiChar(UTF8String(Command)), 'r');
  if Pipe = nil then
    Exit;
  Lines := TStringList.Create;
  try
    while fgets(@Buffer[0], SizeOf(Buffer), Pipe) <> nil do
      Lines.Add(UTF8ToString(PAnsiChar(@Buffer[0])).TrimRight);
    Result := Lines.ToStringArray;
  finally
    Lines.Free;
    pclose(Pipe);
  end;
end;

function ShellQuote(const S: string): string;
begin
  Result := '''' + S.Replace('''', '''\''''') + '''';
end;

/// <summary>
///   DEXT_SYMBOLIZER names the tool (a path to llvm-symbolizer or addr2line),
///   or turns symbolization off with "off". Without it, the first of
///   llvm-symbolizer and addr2line found on the PATH is used.
/// </summary>
procedure FindSymbolizer;
const
  CANDIDATES: array[0..1] of string = ('llvm-symbolizer', 'addr2line');
var
  Env, Candidate: string;
  Found: TArray<string>;
begin
  if SymbolizerKind <> skUnknown then
    Exit;
  SymbolizerKind := skNone;
  Env := GetEnvironmentVariable('DEXT_SYMBOLIZER');
  if SameText(Env, 'off') then
    Exit;
  if Env <> '' then
  begin
    SymbolizerPath := Env;
    if ExtractFileName(Env).Contains('addr2line') then
      SymbolizerKind := skAddr2Line
    else
      SymbolizerKind := skLlvm;
    Exit;
  end;
  for Candidate in CANDIDATES do
  begin
    Found := RunCommand('command -v ' + Candidate + ' 2>/dev/null');
    if (Length(Found) > 0) and (Found[0].Trim <> '') then
    begin
      SymbolizerPath := Found[0].Trim;
      if Candidate = 'addr2line' then
        SymbolizerKind := skAddr2Line
      else
        SymbolizerKind := skLlvm;
      Exit;
    end;
  end;
end;

/// <summary>True when the ELF file is a position-independent object (a
/// shared library or a PIE): its addresses are offsets from the load base.</summary>
function IsRelocatableModule(const Path: string): Boolean;
var
  Stream: TFileStream;
  ElfType: Word;
begin
  Result := True;
  try
    Stream := TFileStream.Create(Path, fmOpenRead or fmShareDenyNone);
    try
      Stream.Position := 16;
      if Stream.Read(ElfType, SizeOf(ElfType)) = SizeOf(ElfType) then
        Result := ElfType <> 2; // ET_EXEC: absolute addresses
    finally
      Stream.Free;
    end;
  except
    Result := True;
  end;
end;

/// <summary>"Unit::TClass::Method(int)" becomes "Unit.TClass.Method".</summary>
function DelphiName(const Demangled: string): string;
var
  P: Integer;
begin
  Result := Demangled;
  P := Result.IndexOf('(');
  if P > 0 then
    Result := Result.Substring(0, P);
  Result := Result.Replace('::', '.').Trim;
end;

/// <summary>"C:\src/Unit.pas:41:1" or "/src/Unit.pas:41" becomes Unit.pas and 41.</summary>
function ParseLocation(const Location: string; out FileName: string; out Line: Integer): Boolean;
var
  Parts: TArray<string>;
  Path: string;
  P: Integer;
begin
  FileName := '';
  Line := 0;
  Parts := Location.Split([':']);
  // A trailing column (llvm-symbolizer) and a drive letter both add parts
  while (Length(Parts) > 2) and (StrToIntDef(Parts[High(Parts)], -1) >= 0) and
        (StrToIntDef(Parts[High(Parts) - 1], -1) >= 0) do
    SetLength(Parts, Length(Parts) - 1);
  if Length(Parts) < 2 then
    Exit(False);
  Line := StrToIntDef(Parts[High(Parts)], 0);
  Path := string.Join(':', Copy(Parts, 0, Length(Parts) - 1));
  P := Path.LastDelimiter('/\');
  FileName := Path.Substring(P + 1);
  Result := (Line > 0) and (FileName <> '') and (FileName <> '??');
end;

function CallStackToStrPosix(const Stack: TDbgInfoStack): string;
var
  Count, I, J, K: Integer;
  Info: TDlInfo;
  Modules, Names, Files: TArray<string>;
  Bases, Lookups: TArray<NativeUInt>;
  Lines: TArray<Integer>;
  Module, Command: string;
  Output, Kept: TArray<string>;
  Pending: TArray<Integer>;
  SB: TStringBuilder;
begin
  Count := 0;
  while (Count < EffectiveMaxFrames) and (Stack[Count] <> nil) do
    Inc(Count);
  SetLength(Modules, Count);
  SetLength(Bases, Count);
  SetLength(Lookups, Count);
  SetLength(Names, Count);
  SetLength(Files, Count);
  SetLength(Lines, Count);
  for I := 0 to Count - 1 do
  begin
    FillChar(Info, SizeOf(Info), 0);
    if (dladdr(Stack[I], Info) <> 0) and (Info.dli_fname <> nil) then
    begin
      Modules[I] := UTF8ToString(Info.dli_fname);
      Bases[I] := NativeUInt(Info.dli_fbase);
      if (Info.dli_sname <> nil) then
        Names[I] := UTF8ToString(Info.dli_sname);
    end;
  end;

  FindSymbolizer;
  if SymbolizerKind in [skLlvm, skAddr2Line] then
    for I := 0 to Count - 1 do
    begin
      Module := Modules[I];
      if (Module = '') or (Files[I] <> '') then
        Continue;
      // One call per module, with every frame that lives in it
      Pending := nil;
      Command := '';
      for J := I to Count - 1 do
        if Modules[J] = Module then
        begin
          // A return address points past the call: step back into it
          if IsRelocatableModule(Module) then
            Lookups[J] := NativeUInt(Stack[J]) - Bases[J] - 1
          else
            Lookups[J] := NativeUInt(Stack[J]) - 1;
          Pending := Pending + [J];
          Command := Command + Format(' 0x%x', [Lookups[J]]);
        end;
      if SymbolizerKind = skLlvm then
        Command := ShellQuote(SymbolizerPath) + ' --obj=' + ShellQuote(Module) +
          ' --functions=linkage --demangle --inlining=false' + Command
      else
        Command := ShellQuote(SymbolizerPath) + ' -f -C -e ' + ShellQuote(Module) + Command;
      Output := RunCommand(Command + ' 2>/dev/null');
      Kept := nil;
      for K := 0 to High(Output) do
        if Output[K] <> '' then
          Kept := Kept + [Output[K]];
      for K := 0 to High(Pending) do
      begin
        J := Pending[K];
        if 2 * K + 1 <= High(Kept) then
        begin
          if not Kept[2 * K].StartsWith('??') then
            Names[J] := DelphiName(Kept[2 * K]);
          if not ParseLocation(Kept[2 * K + 1], Files[J], Lines[J]) then
            Files[J] := '';
        end;
        // Marks the frame as done for the outer loop
        if Files[J] = '' then
          Files[J] := #0;
      end;
    end;

  SB := TStringBuilder.Create(Count * 80);
  try
    for I := 0 to Count - 1 do
    begin
      if I > 0 then
        SB.AppendLine;
      if (Files[I] <> '') and (Files[I] <> #0) and (Names[I] <> '') then
        SB.AppendFormat('  [%2d] %s (%s:%d)', [I, Names[I], Files[I], Lines[I]])
      else if Names[I] <> '' then
        SB.AppendFormat('  [%2d] %s', [I, DelphiName(Names[I])])
      else if Modules[I] <> '' then
        SB.AppendFormat('  [%2d] %s + $%x', [I, ExtractFileName(Modules[I]),
          NativeUInt(Stack[I]) - Bases[I]])
      else
        SB.AppendFormat('  [%2d] $%p', [I, Stack[I]]);
    end;
    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;
{$ENDIF}

function CallStackToStr(const Stack: TDbgInfoStack): string;
var
  SB: TStringBuilder;
  I, MaxFrames: Integer;
begin
  {$IFDEF LINUX}
  Exit(CallStackToStrPosix(Stack));
  {$ENDIF}
  EnsureMapLoaded;
  MaxFrames := EffectiveMaxFrames;
  SB := TStringBuilder.Create(MaxFrames * 80);
  try
    for I := 0 to MaxFrames - 1 do
    begin
      if Stack[I] = nil then Break;
      if I > 0 then SB.AppendLine;
      SB.AppendFormat('  [%2d] %s', [I, ResolveAddr(Stack[I])]);
    end;
    Result := SB.ToString;
  finally
    SB.Free;
  end;
end;

{ TDbgOptions }

procedure TDbgOptions.InitDefaults;
begin
  WaitOnResolve := True;        // Por padrão espera para garantir stacktrace útil
  ResolveOnlyIfLoaded := False;
  AsyncLoad := True;
  MaxFrames := 32;              // Like FastMM StackDepth; hard cap DBG_STACK_LENGTH
end;

{ TStackTrace }

class procedure TStackTrace.EnsureInitialized;
begin
  if MapLoaded or MapLoadAttempted then
    Exit;

  if Options.AsyncLoad then
  begin
    MapLoadTokenSource := TCancellationTokenSource.Create;
    MapLoadTask := TAsyncTask.Run(TProc(
      procedure
      begin
        // Let LoadMapFile handle the parsing.
        LoadMapFile;
      end)).Start;
  end
  else
    LoadMapFile;
end;

class function TStackTrace.ResolveAddress(Address: Pointer): string;
begin
  Result := ResolveAddr(Address);
end;

class function TStackTrace.SourceBelongsToSymbol(const SourceFile,
  SymbolName: string; const DeclaringUnit: string): Boolean;
var
  UnitName: string;
begin
  UnitName := ChangeFileExt(ExtractFileName(SourceFile), '');
  if UnitName = '' then
    Exit(False);
  Result := SymbolName.StartsWith(UnitName + '.', True) or
    (System.Pos('{' + LowerCase(UnitName) + '}', LowerCase(SymbolName)) > 0) or
    SameText(UnitName, DeclaringUnit);
end;

class function TStackTrace.Capture(FramesToSkip: Integer): string;
{$IF DEFINED(MSWINDOWS) or DEFINED(LINUX)}
var
  Stack: TDbgInfoStack;
{$ENDIF}
begin
  {$IF DEFINED(MSWINDOWS) or DEFINED(LINUX)}
  GetCallStackOS(Stack, FramesToSkip);
  Result := CallStackToStr(Stack);
  {$ELSE}
  Result := '(stack trace not available)';
  {$ENDIF}
end;

{ Exception Hook Callbacks }

function GetExceptionStackInfo(P: PExceptionRecord): Pointer;
var
  Slot: Integer;
begin
  Slot := StackPoolIndex;
  StackPoolIndex := (StackPoolIndex + 1) mod STACK_POOL_SIZE;
  FillChar(StackPool[Slot], SizeOf(TDbgInfoStack), 0);
  {$IFDEF MSWINDOWS}
  try
    RtlCaptureStackBackTrace(1, ULONG(EffectiveMaxFrames), @StackPool[Slot][0], nil);
  except
  end;
  {$ENDIF}
  {$IFDEF LINUX}
  try
    // Skips GetCallStackOS and this hook
    GetCallStackOS(StackPool[Slot], 2);
  except
  end;
  {$ENDIF}
  Result := @StackPool[Slot];
end;

function GetStackInfoStringProc(Info: Pointer): string;
{$IF DEFINED(MSWINDOWS) or DEFINED(LINUX)}
var
  Stack: TDbgInfoStack;
{$ENDIF}
begin
  if Info <> nil then
  begin
    try
      Result := CallStackToStr(PDbgInfoStack(Info)^);
    except
      Result := '(error formatting stack trace)';
    end;
    Exit;
  end;
  {$IF DEFINED(MSWINDOWS) or DEFINED(LINUX)}
  try
    GetCallStackOS(Stack, 3);
    Result := CallStackToStr(Stack);
  except
    Result := '(error capturing stack trace)';
  end;
  {$ELSE}
  Result := '';
  {$ENDIF}
end;

procedure CleanUpStackInfoProc(Info: Pointer);
begin
  // Pre-allocated ring buffer - nothing to free
end;

procedure InstallExceptionCallStack;
begin
  FillChar(StackPool, SizeOf(StackPool), 0);
  StackPoolIndex := 0;
  System.SysUtils.Exception.GetExceptionStackInfoProc := GetExceptionStackInfo;
  System.SysUtils.Exception.GetStackInfoStringProc := GetStackInfoStringProc;
  System.SysUtils.Exception.CleanUpStackInfoProc := CleanUpStackInfoProc;
end;

procedure UninstallExceptionCallStack;
begin
  System.SysUtils.Exception.GetExceptionStackInfoProc := nil;
  System.SysUtils.Exception.GetStackInfoStringProc := nil;
  System.SysUtils.Exception.CleanUpStackInfoProc := nil;
end;

initialization
  TStackTrace.Options.InitDefaults;
  MapReadyEvent := TEvent.Create(nil, True, False, '');
  InstallExceptionCallStack;
  {$IFDEF DEBUG}TStackTrace.EnsureInitialized;{$ENDIF}

finalization
  UninstallExceptionCallStack;
  // A short-lived process can end while the background task is still parsing
  // the .map: cancel it and wait, so the task never touches freed globals.
  // The pool can destroy the task object before this unit finalizes.
  // Release the interface when it is still valid. If that release fails,
  // clear the pointer so process exit does not stop on an invalid interface.
  MapLoadCancelled := True;
  if Assigned(MapLoadTokenSource) then
    MapLoadTokenSource.Cancel;
  // Release builds never start the map load, so MapReadyEvent stays unset.
  // Waiting here would add 10 seconds to every process exit.
  if (MapLoadAttempted or Assigned(MapLoadTask)) and Assigned(MapReadyEvent) then
    MapReadyEvent.WaitFor(10000);
  try
    MapLoadTask := nil;
  except
    PPointer(@MapLoadTask)^ := nil;
  end;
  MapLoadTokenSource.Free;
  MapReadyEvent.Free;

end.
