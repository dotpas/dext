program Dext.Core.FastItoa.Bench;

{$APPTYPE CONSOLE}

{***************************************************************************}
{  S29 micro-benchmark (Win64 Release).                                     }
{  Primary gate: emit N Int64 decimals into a UTF-8 byte buffer.            }
{    RTL  = IntToStr + TEncoding.UTF8.GetBytes + append (allocating)        }
{    Fast = TFastItoa.TryWriteInt64 into pre-sized TBytes (zero-alloc)      }
{  Require >= 3x wall time. Also reports micro ns/op and SIMD batch path.   }
{***************************************************************************}

uses
  System.SysUtils,
  System.Diagnostics,
  System.Classes,
  Dext.Utils,
  Dext.Core.FastItoa,
  Dext.Collections.Simd;

const
  BulkCount = 200000;
  GateMinSpeedup = 3.0;
  MicroIters = 1000000;

var
  OldMemMgr, NewMemMgr: TMemoryManagerEx;
  AllocCount: Int64;

function HookGetMem(Size: NativeInt): Pointer;
begin
  Inc(AllocCount);
  Result := OldMemMgr.GetMem(Size);
end;

function HookAllocMem(Size: NativeInt): Pointer;
begin
  Inc(AllocCount);
  Result := OldMemMgr.AllocMem(Size);
end;

function HookReallocMem(P: Pointer; Size: NativeInt): Pointer;
begin
  Inc(AllocCount);
  Result := OldMemMgr.ReallocMem(P, Size);
end;

procedure StartAllocCount;
begin
  AllocCount := 0;
  GetMemoryManager(OldMemMgr);
  NewMemMgr := OldMemMgr;
  NewMemMgr.GetMem := HookGetMem;
  NewMemMgr.AllocMem := HookAllocMem;
  NewMemMgr.ReallocMem := HookReallocMem;
  SetMemoryManager(NewMemMgr);
end;

function StopAllocCount: Int64;
begin
  SetMemoryManager(OldMemMgr);
  Result := AllocCount;
end;

function NsPerOp(ElapsedTicks: Int64; Iterations: Integer): Double;
begin
  if (Iterations <= 0) or (TStopwatch.Frequency <= 0) then
    Exit(0);
  Result := (ElapsedTicks * 1.0e9) / (TStopwatch.Frequency * Iterations);
end;

function CapabilityName: string;
begin
  case TDextSimd.Capability of
    scAVX2: Result := 'AVX2';
    scNEON: Result := 'NEON';
    scSSE42: Result := 'SSE4.2';
    scSSE2: Result := 'SSE2';
  else
    Result := 'scalar';
  end;
end;

function BulkRtlUtf8(Count: Integer; out Allocs: Int64): Int64;
var
  Watch: TStopwatch;
  Stream: TBytesStream;
  Index: Integer;
  Value: Int64;
  Chunk: TBytes;
  S: string;
begin
  StartAllocCount;
  Watch := TStopwatch.StartNew;
  Stream := TBytesStream.Create;
  try
    Value := 1000000000000;
    for Index := 1 to Count do
    begin
      Inc(Value);
      if Index > 1 then
      begin
        Chunk := TEncoding.UTF8.GetBytes(',');
        Stream.WriteBuffer(Chunk, Length(Chunk));
      end;
      S := IntToStr(Value);
      Chunk := TEncoding.UTF8.GetBytes(S);
      Stream.WriteBuffer(Chunk, Length(Chunk));
    end;
    if Stream.Size = 0 then
      raise Exception.Create('sink');
  finally
    Stream.Free;
  end;
  Watch.Stop;
  Allocs := StopAllocCount;
  Result := Watch.ElapsedTicks;
end;

function BulkFastUtf8(Count: Integer; out Allocs: Int64): Int64;
var
  Watch: TStopwatch;
  Dest: TBytes;
  Pos, Written: Integer;
  Index: Integer;
  Value: Int64;
begin
  SetLength(Dest, Count * 24);
  StartAllocCount;
  Watch := TStopwatch.StartNew;
  Pos := 0;
  Value := 1000000000000;
  for Index := 1 to Count do
  begin
    Inc(Value);
    if Index > 1 then
    begin
      Dest[Pos] := Ord(',');
      Inc(Pos);
    end;
    if not TFastItoa.TryWriteInt64(Value, @Dest[Pos], Length(Dest) - Pos, Written) then
      raise Exception.Create('TryWriteInt64 failed');
    Inc(Pos, Written);
  end;
  Watch.Stop;
  Allocs := StopAllocCount;
  if Pos = 0 then
    raise Exception.Create('sink');
  Result := Watch.ElapsedTicks;
end;

function MicroRtl(Iterations: Integer): Int64;
var
  Watch: TStopwatch;
  Index: Integer;
  Value: Int64;
  Sink: string;
begin
  Watch := TStopwatch.StartNew;
  Value := 123456789012345;
  for Index := 1 to Iterations do
  begin
    Inc(Value);
    Sink := IntToStr(Value);
  end;
  Watch.Stop;
  if Sink = '' then
    raise Exception.Create('sink');
  Result := Watch.ElapsedTicks;
end;

function MicroFast(Iterations: Integer): Int64;
var
  Watch: TStopwatch;
  Index, Written, Sink: Integer;
  Value: Int64;
  Buffer: array[0..31] of Byte;
begin
  Watch := TStopwatch.StartNew;
  Value := 123456789012345;
  Sink := 0;
  for Index := 1 to Iterations do
  begin
    Inc(Value);
    if not TFastItoa.TryWriteInt64(Value, @Buffer[0], Length(Buffer), Written) then
      raise Exception.Create('fail');
    Inc(Sink, Written);
  end;
  Watch.Stop;
  if Sink = 0 then
    raise Exception.Create('sink');
  Result := Watch.ElapsedTicks;
end;

var
  RtlTicks, FastTicks: Int64;
  RtlAllocs, FastAllocs: Int64;
  BulkSpeedup: Double;
  GateOk: Boolean;
  BatchDest: array[0..2047] of Byte;
  BatchValues: array[0..63] of Int64;
  Written, I: Integer;
  BatchWatch: TStopwatch;
begin
  SetConsoleCharSet();
  try
    SafeWriteLn;
    SafeWriteLn('Dext FastItoa Micro-Benchmark (S29)');
    SafeWriteLn('===================================');
    SafeWriteLn(Format('SIMD capability: %s', [CapabilityName]));
    SafeWriteLn('Primary gate: UTF-8 buffer fill of N Int64 decimals.');
    SafeWriteLn('  RTL  = IntToStr + TEncoding.UTF8.GetBytes + stream write');
    SafeWriteLn('  Fast = TryWriteInt64 into pre-sized TBytes (zero-alloc hot path)');
    SafeWriteLn(Format('N=%d  Gate=%.1fx wall-time', [BulkCount, GateMinSpeedup]));
    SafeWriteLn;

    BulkRtlUtf8(5000, RtlAllocs);
    BulkFastUtf8(5000, FastAllocs);
    MicroRtl(50000);
    MicroFast(50000);

    RtlTicks := BulkRtlUtf8(BulkCount, RtlAllocs);
    FastTicks := BulkFastUtf8(BulkCount, FastAllocs);
    BulkSpeedup := RtlTicks / FastTicks;
    GateOk := BulkSpeedup >= GateMinSpeedup;

    SafeWriteLn('--- Bulk UTF-8 CSV (primary gate) ---');
    SafeWriteLn(Format('IntToStr+UTF8.GetBytes  %8.2f ms   allocs=%d',
      [RtlTicks * 1000.0 / TStopwatch.Frequency, RtlAllocs]));
    SafeWriteLn(Format('FastItoa TBytes         %8.2f ms   allocs=%d   (%.2fx)',
      [FastTicks * 1000.0 / TStopwatch.Frequency, FastAllocs, BulkSpeedup]));
    SafeWriteLn;

    SafeWriteLn('--- Micro (informational; modern RTL IntToStr is very fast alone) ---');
    SafeWriteLn(Format('IntToStr alone          %8.2f ns/op',
      [NsPerOp(MicroRtl(MicroIters), MicroIters)]));
    SafeWriteLn(Format('TryWriteInt64 alone     %8.2f ns/op',
      [NsPerOp(MicroFast(MicroIters), MicroIters)]));

    for I := 0 to High(BatchValues) do
      BatchValues[I] := 1000000000 + I;
    BatchWatch := TStopwatch.StartNew;
    for I := 1 to 20000 do
      TDextSimd.FormatInt64Batch(@BatchValues[0], Length(BatchValues), @BatchDest[0],
        Length(BatchDest), Ord(','), Written);
    BatchWatch.Stop;
    SafeWriteLn(Format('FormatInt64Batch x64    %8.2f ns/batch (%s path)',
      [NsPerOp(BatchWatch.ElapsedTicks, 20000), CapabilityName]));
    SafeWriteLn;

    if GateOk then
    begin
      SafeWriteLn(Format('GATE PASS: FastItoa UTF-8 fill %.2fx >= %.1fx vs IntToStr+UTF8',
        [BulkSpeedup, GateMinSpeedup]));
      ExitCode := 0;
    end
    else
    begin
      SafeWriteLn(Format('GATE FAIL: FastItoa UTF-8 fill %.2fx < %.1fx vs IntToStr+UTF8',
        [BulkSpeedup, GateMinSpeedup]));
      ExitCode := 2;
    end;
  except
    on E: Exception do
    begin
      SafeWriteLn('FATAL: ' + E.ClassName + ': ' + E.Message);
      ExitCode := 1;
    end;
  end;
end.
