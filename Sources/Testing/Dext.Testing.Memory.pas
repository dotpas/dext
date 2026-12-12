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
{  Dext.Testing.Memory - memory leak detection per test                     }
{                                                                           }
{  A thin layer over the memory manager in use (the RTL one, FastMM5 or     }
{  mimalloc through Dext.MM): it counts the blocks allocated and freed,     }
{  and remembers the blocks allocated between [Setup] and [TearDown] that   }
{  are still alive. Blocks of a cache (the RTTI pool, default comparers,    }
{  classes the host names) and everything they point to are not counted.   }
{  No dependency and no stack of the allocation: it says how many blocks    }
{  a test leaked and of what class, not where.                              }
{                                                                           }
{***************************************************************************}

unit Dext.Testing.Memory;

interface

uses
  System.SysUtils;

type
  /// <summary>
  ///   Finds the memory blocks a test allocated and did not free, through a
  ///   counting layer chained over the memory manager in use. Install it
  ///   before the run and remove it after; while it is installed and not
  ///   tracking, an allocation costs one extra call.
  /// </summary>
  TMemoryLeakMonitor = record
  public
    class procedure Install; static;
    class procedure Uninstall; static;
    class function Installed: Boolean; static;

    /// <summary>
    ///   A class whose instances are a cache filled on first use, not a leak:
    ///   an instance allocated during a test, and every block it points to,
    ///   is left out of the count. RTTI objects (the RTTI pool) and the RTL
    ///   default comparers are left out already.
    /// </summary>
    class procedure IgnoreClass(AClass: TClass); static;

    /// <summary>
    ///   A routine that empties a pool of objects kept for reuse (such as the
    ///   JSON node pool). EndTracking calls every one before it counts, so
    ///   the objects a test returned to the pool are freed, not reported.
    /// </summary>
    class procedure AddPoolCleaner(const Cleaner: TProc); static;

    /// <summary>
    ///   An object the process keeps on purpose for the rest of the run (a
    ///   default container, say), read when the test ends. When the test
    ///   created it, it and every block it reaches are left out of the count.
    /// </summary>
    class procedure AddCacheRoot(const Root: TFunc<TObject>); static;

    /// <summary>Starts remembering every block allocated from now on.</summary>
    class procedure BeginTracking; static;

    /// <summary>
    ///   Stops tracking and returns how many objects allocated since
    ///   BeginTracking are still alive, leaving out caches and what they
    ///   point to. Description names their classes, most frequent first.
    ///   Strings and buffers alone are not counted (see DescribeLiveBlocks).
    /// </summary>
    class function EndTracking(out Description: string): Integer; static;

    /// <summary>Stops tracking without a report. Safe to call twice.</summary>
    class procedure StopTracking; static;
  end;

implementation

// The hash multiplies addresses and wraps on purpose
{$Q-}
{$R-}

uses
  System.Rtti,
  System.NetEncoding,
  System.Generics.Collections,
  System.Generics.Defaults;

const
  TABLE_BITS = 18;
  TABLE_SIZE = 1 shl TABLE_BITS;
  TABLE_MASK = TABLE_SIZE - 1;
  MAX_PROBES = 64;
  TOMBSTONE = Pointer(1);

type
  TBlockTable = array[0..TABLE_SIZE - 1] of Pointer;
  PBlockTable = ^TBlockTable;
  TSizeTable = array[0..TABLE_SIZE - 1] of NativeInt;
  PSizeTable = ^TSizeTable;

var
  GPrevious: TMemoryManagerEx;
  GInstalled: Boolean;
  GTable: PBlockTable;
  GSizes: PSizeTable;
  GTracking: Boolean;
  GLock: Integer;
  GLive: Integer;      // blocks in the table
  GOverflow: Integer;  // blocks that did not fit in the table
  GDirty: Boolean;
  GIgnoredClasses: TArray<TClass>;
  GPoolCleaners: TArray<TProc>;
  GCacheRoots: TArray<TFunc<TObject>>;

procedure Lock; inline;
begin
  while AtomicCmpExchange(GLock, 1, 0) <> 0 do
    ;
end;

procedure Unlock; inline;
begin
  AtomicExchange(GLock, 0);
end;

function Slot(P: Pointer): NativeUInt; inline;
begin
  Result := ((NativeUInt(P) shr 4) * NativeUInt($9E3779B1)) and TABLE_MASK;
end;

// Called with the lock held
procedure Track(P: Pointer; Size: NativeInt);
var
  S: NativeUInt;
  I: Integer;
begin
  S := Slot(P);
  for I := 0 to MAX_PROBES - 1 do
  begin
    if (GTable[S] = nil) or (GTable[S] = TOMBSTONE) then
    begin
      GTable[S] := P;
      GSizes[S] := Size;
      Inc(GLive);
      GDirty := True;
      Exit;
    end;
    S := (S + 1) and TABLE_MASK;
  end;
  Inc(GOverflow);
end;

/// <summary>The slot of a tracked block, or -1.</summary>
function Find(P: Pointer): Integer;
var
  S: NativeUInt;
  I: Integer;
begin
  if (P = nil) or (P = TOMBSTONE) then
    Exit(-1);
  S := Slot(P);
  for I := 0 to MAX_PROBES - 1 do
  begin
    if GTable[S] = nil then
      Exit(-1);
    if GTable[S] = P then
      Exit(Integer(S));
    S := (S + 1) and TABLE_MASK;
  end;
  Result := -1;
end;

// Called with the lock held; False when the block was not tracked
function Untrack(P: Pointer): Boolean;
var
  S: Integer;
begin
  S := Find(P);
  Result := S >= 0;
  if Result then
  begin
    GTable[S] := TOMBSTONE;
    Dec(GLive);
  end;
end;

function CountingGetMem(Size: NativeInt): Pointer;
begin
  Result := GPrevious.GetMem(Size);
  if GTracking and (Result <> nil) then
  begin
    Lock;
    try
      if GTracking then
        Track(Result, Size);
    finally
      Unlock;
    end;
  end;
end;

function CountingAllocMem(Size: NativeInt): Pointer;
begin
  Result := GPrevious.AllocMem(Size);
  if GTracking and (Result <> nil) then
  begin
    Lock;
    try
      if GTracking then
        Track(Result, Size);
    finally
      Unlock;
    end;
  end;
end;

function CountingFreeMem(P: Pointer): Integer;
begin
  if GTracking then
  begin
    Lock;
    try
      if GTracking then
        Untrack(P);
    finally
      Unlock;
    end;
  end;
  Result := GPrevious.FreeMem(P);
end;

function CountingReallocMem(P: Pointer; Size: NativeInt): Pointer;
var
  WasTracked: Boolean;
begin
  WasTracked := False;
  if GTracking then
  begin
    Lock;
    try
      if GTracking then
        WasTracked := Untrack(P);
    finally
      Unlock;
    end;
  end;
  Result := GPrevious.ReallocMem(P, Size);
  // A block from before the test that grows is still not the test's block
  if WasTracked and (Result <> nil) then
  begin
    Lock;
    try
      if GTracking then
        Track(Result, Size);
    finally
      Unlock;
    end;
  end;
end;

function CountingRegisterExpectedMemoryLeak(P: Pointer): Boolean;
begin
  // A block the code declares as an expected leak is not the test's leak
  if GTracking then
  begin
    Lock;
    try
      if GTracking then
        Untrack(P);
    finally
      Unlock;
    end;
  end;
  Result := GPrevious.RegisterExpectedMemoryLeak(P);
end;

function CountingUnregisterExpectedMemoryLeak(P: Pointer): Boolean;
begin
  Result := GPrevious.UnregisterExpectedMemoryLeak(P);
end;

/// <summary>The class of an object block, or nil.</summary>
function ClassOfBlock(P: Pointer; Size: NativeInt): TClass;
var
  VMT: Pointer;
begin
  Result := nil;
  if Size < SizeOf(Pointer) then
    Exit;
  try
    VMT := PPointer(P)^;
    if (VMT <> nil) and (NativeUInt(VMT) and (SizeOf(Pointer) - 1) = 0) and
       (PPointer(PByte(VMT) + vmtSelfPtr)^ = VMT) and
       (TClass(VMT).InstanceSize = Size) then
      // A block of the exact size of the instance: a buffer that reuses the
      // memory of a freed object still has the old class pointer at its start
      Result := TClass(VMT);
  except
    Result := nil;
  end;
end;

/// <summary>What a block holds, read the way a leak report does.</summary>
function DescribeBlock(P: Pointer; Size: NativeInt): string;
var
  Cls: TClass;
  CodePage, ElemSize: Word;
begin
  Cls := ClassOfBlock(P, Size);
  if Cls <> nil then
    Exit(Cls.ClassName);
  Result := 'Unknown';
  if Size < 4 then
    Exit;
  try
    // The header of a long string: code page and element size come first
    CodePage := PWord(P)^;
    ElemSize := PWord(PByte(P) + 2)^;
    if (ElemSize = 2) and (CodePage = 1200) then
      Result := 'UnicodeString'
    else if (ElemSize = 1) and (CodePage <> 0) then
      Result := 'AnsiString';
  except
    Result := 'Unknown';
  end;
end;

/// <summary>
///   A cache, not a leak: the RTTI pool fills on first use, and so do the
///   RTL default comparers and the classes the host named.
/// </summary>
function IsCacheClass(Cls: TClass): Boolean;
const
  // Caches filled on first use, by unit and class name: classes of the RTL
  // that are not public, and Dext's own metadata caches, whose units this
  // one does not use
  KNOWN_CACHES: array[0..18] of string = (
    'System.Rtti|TPrivateHeap',
    'System.Rtti|TFinalizer',
    'System.Rtti|TMethodImplementation.TInvokeInfo',
    'System.Classes|TExternalThread',
    'Dext.Core.Reflection|TTypeMetadata',
    'Dext.Core.Reflection|TPropertyHandler',
    'Dext.Core.SmartTypes|TPropInfo',
    'Dext.Entity.Mapping|TPropertyMap',
    'Dext.Entity.Mapping|TEntityMap',
    'Dext.Json|TSerializationPlanHolder',
    'Dext.Json|TRecordPlanHolder',
    'Dext.Core.TypeModel|TDextTypeCodecPlan',
    // The RTL thread pool behind TTask, created on the first task
    'System.Threading|TThreadPool',
    // The enum name maps the RTL builds on the first enum it converts
    'System.Generics.Collections|TDictionary<System.TypInfo.PTypeInfo,System.string>',
    'System.Generics.Collections|TDictionary<System.string,System.TypInfo.PTypeInfo>',
    // The per-thread JSON node pool and the default JSON provider
    'Dext.Core.Json.NextGen|TThreadNodePool',
    'Dext.Core.Json.NextGen|TNextGenJsonProvider',
    // The single thread that serves every CancelAfter of the process
    'Dext.Threading.CancellationToken|TCancellationTimer',
    // An entry of the Protobuf tag map cache, kept per class
    'Dext.Collections.Dict|TDictionary<System.Integer,Dext.Core.Reflection.IPropertyHandler>');
var
  Ignored: TClass;
  Name, Key: string;
begin
  if Cls = nil then
    Exit(False);
  // The RTTI pool, and the encodings TEncoding and TNetEncoding create on first use
  if Cls.InheritsFrom(TRttiObject) or Cls.InheritsFrom(TEncoding) or
     Cls.InheritsFrom(TNetEncoding) then
    Exit(True);
  for Ignored in GIgnoredClasses do
    if Cls.InheritsFrom(Ignored) then
      Exit(True);
  Name := Cls.ClassName;
  if Name.StartsWith('TDefaultComparer<') or Name.StartsWith('TDefaultEqualityComparer<') then
    Exit(True);
  Key := Cls.UnitName + '|' + Name;
  for Name in KNOWN_CACHES do
    if Key = Name then
      Exit(True);
  Result := False;
end;

/// <summary>
///   An object a leak report names: not the frame of an anonymous method,
///   which the compiler creates and which a leaked object would hold.
/// </summary>
function IsReportedObject(P: Pointer; Size: NativeInt): Boolean;
var
  Cls: TClass;
begin
  Cls := ClassOfBlock(P, Size);
  Result := (Cls <> nil) and not Cls.ClassName.Contains('$ActRec');
end;

/// <summary>
///   Marks the cache blocks and every tracked block they reach, by scanning
///   their memory for pointers to other tracked blocks. A string or a dynamic
///   array is pointed to past its header, so those offsets are tried too.
/// </summary>
procedure MarkCaches(var Ignored: TArray<Boolean>);
const
  // 0: an object or a block; 8, 12, 16: past the header of a string or a
  // dynamic array; the others: an interface reference, which points into
  // the object at the offset of that interface's table (a class with
  // several interfaces has them further in)
  HEADER_OFFSETS: array[0..16] of Integer = (0, 4, 8, 12, 16, 20, 24, 28, 32,
    36, 40, 44, 48, 52, 56, 60, 64);
var
  Queue: TArray<Integer>;
  Head, Tail, I, S, Found, K: Integer;
  P: PByte;
  Offset: NativeInt;
  Candidate: NativeUInt;
  Root: TFunc<TObject>;
begin
  SetLength(Ignored, TABLE_SIZE);
  SetLength(Queue, GLive + 1);
  Head := 0;
  Tail := 0;
  for I := 0 to TABLE_SIZE - 1 do
    if (GTable[I] <> nil) and (GTable[I] <> TOMBSTONE) and
       IsCacheClass(ClassOfBlock(GTable[I], GSizes[I])) then
    begin
      Ignored[I] := True;
      Queue[Tail] := I;
      Inc(Tail);
    end;
  for Root in GCacheRoots do
  begin
    try
      Found := Find(Root());
    except
      Found := -1;
    end;
    if (Found >= 0) and not Ignored[Found] and (Tail < Length(Queue)) then
    begin
      Ignored[Found] := True;
      Queue[Tail] := Found;
      Inc(Tail);
    end;
  end;

  while Head < Tail do
  begin
    S := Queue[Head];
    Inc(Head);
    P := GTable[S];
    Offset := 0;
    while Offset + SizeOf(Pointer) <= GSizes[S] do
    begin
      Candidate := PNativeUInt(P + Offset)^;
      if Candidate > NativeUInt(TOMBSTONE) then
        for K := Low(HEADER_OFFSETS) to High(HEADER_OFFSETS) do
        begin
          Found := Find(Pointer(Candidate - NativeUInt(HEADER_OFFSETS[K])));
          if (Found >= 0) and not Ignored[Found] then
          begin
            Ignored[Found] := True;
            if Tail < Length(Queue) then
            begin
              Queue[Tail] := Found;
              Inc(Tail);
            end;
          end;
        end;
      Inc(Offset, SizeOf(Pointer));
    end;
  end;
end;

/// <summary>
///   Counts and names the objects left in the table that are not caches. A
///   routine of its own: its locals (and the anonymous comparer's frame) are
///   allocated on entry, and EndTracking must stop tracking first.
///   Only objects are counted. A string or a buffer alone is most often an
///   entry a cache allocated before the test received (the cache itself is
///   not in the table, so nothing ties the entry to it); a string the test
///   really leaked hangs on a leaked object, and the object is reported.
/// </summary>
function DescribeLiveBlocks(out Description: string): Integer;
var
  Ignored: TArray<Boolean>;
  Kinds: TDictionary<string, Integer>;
  Pairs: TArray<TPair<string, Integer>>;
  Kind: string;
  I, N: Integer;
begin
  Description := '';
  Result := 0;
  MarkCaches(Ignored);
  Kinds := TDictionary<string, Integer>.Create;
  try
    for I := 0 to TABLE_SIZE - 1 do
      if (GTable[I] <> nil) and (GTable[I] <> TOMBSTONE) and not Ignored[I] and
         IsReportedObject(GTable[I], GSizes[I]) then
      begin
        Inc(Result);
        Kind := DescribeBlock(GTable[I], GSizes[I]);
        if Kinds.TryGetValue(Kind, N) then
          Kinds[Kind] := N + 1
        else
          Kinds.Add(Kind, 1);
      end;
    Pairs := Kinds.ToArray;
  finally
    Kinds.Free;
  end;
  TArray.Sort<TPair<string, Integer>>(Pairs, TComparer<TPair<string, Integer>>.Construct(
    function(const A, B: TPair<string, Integer>): Integer
    begin
      Result := B.Value - A.Value;
      if Result = 0 then
        Result := CompareStr(A.Key, B.Key);
    end));
  for I := 0 to High(Pairs) do
  begin
    // DEXT_LEAKS_DETAIL=1 names every kind, to find the root of a leak
    if (I = 6) and (GetEnvironmentVariable('DEXT_LEAKS_DETAIL') <> '1') then
    begin
      Description := Description + Format(', and %d more kind(s)', [Length(Pairs) - 6]);
      Break;
    end;
    if Description <> '' then
      Description := Description + ', ';
    Description := Description + Format('%s x %d', [Pairs[I].Key, Pairs[I].Value]);
  end;
end;

{ TMemoryLeakMonitor }

class procedure TMemoryLeakMonitor.Install;
var
  Counting: TMemoryManagerEx;
begin
  if GInstalled then
    Exit;
  GetMemoryManager(GPrevious);
  // The tables come from the previous manager, so they are never tracked
  GTable := GPrevious.AllocMem(SizeOf(TBlockTable));
  GSizes := GPrevious.AllocMem(SizeOf(TSizeTable));
  GLive := 0;
  GOverflow := 0;
  GDirty := False;
  GTracking := False;
  Counting := GPrevious;
  Counting.GetMem := CountingGetMem;
  Counting.FreeMem := CountingFreeMem;
  Counting.ReallocMem := CountingReallocMem;
  Counting.AllocMem := CountingAllocMem;
  Counting.RegisterExpectedMemoryLeak := CountingRegisterExpectedMemoryLeak;
  Counting.UnregisterExpectedMemoryLeak := CountingUnregisterExpectedMemoryLeak;
  SetMemoryManager(Counting);
  GInstalled := True;
end;

class procedure TMemoryLeakMonitor.Uninstall;
begin
  if not GInstalled then
    Exit;
  StopTracking;
  // Blocks allocated through the counting layer are blocks of the previous
  // manager, so they are freed normally after this
  SetMemoryManager(GPrevious);
  GInstalled := False;
  GPrevious.FreeMem(GTable);
  GPrevious.FreeMem(GSizes);
  GTable := nil;
  GSizes := nil;
end;

class function TMemoryLeakMonitor.Installed: Boolean;
begin
  Result := GInstalled;
end;

class procedure TMemoryLeakMonitor.IgnoreClass(AClass: TClass);
var
  Existing: TClass;
begin
  for Existing in GIgnoredClasses do
    if Existing = AClass then
      Exit;
  GIgnoredClasses := GIgnoredClasses + [AClass];
end;

class procedure TMemoryLeakMonitor.AddPoolCleaner(const Cleaner: TProc);
begin
  GPoolCleaners := GPoolCleaners + [Cleaner];
end;

class procedure TMemoryLeakMonitor.AddCacheRoot(const Root: TFunc<TObject>);
begin
  SetLength(GCacheRoots, Length(GCacheRoots) + 1);
  GCacheRoots[High(GCacheRoots)] := Root;
end;

class procedure TMemoryLeakMonitor.BeginTracking;
var
  Current: TMemoryManagerEx;
  Counting: TMemoryManagerEx;
begin
  if not GInstalled then
    Exit;
  // Code under test that replaced the memory manager and put back the one
  // it found before the counting layer (an allocation tracker, say) left
  // the counting layer out: chain it again over the manager now in use
  GetMemoryManager(Current);
  if @Current.GetMem <> @CountingGetMem then
  begin
    GPrevious := Current;
    Counting := Current;
    Counting.GetMem := CountingGetMem;
    Counting.FreeMem := CountingFreeMem;
    Counting.ReallocMem := CountingReallocMem;
    Counting.AllocMem := CountingAllocMem;
    Counting.RegisterExpectedMemoryLeak := CountingRegisterExpectedMemoryLeak;
    Counting.UnregisterExpectedMemoryLeak := CountingUnregisterExpectedMemoryLeak;
    SetMemoryManager(Counting);
  end;
  Lock;
  try
    if GDirty then
      FillChar(GTable^, SizeOf(TBlockTable), 0);
    GDirty := False;
    GLive := 0;
    GOverflow := 0;
    GTracking := True;
  finally
    Unlock;
  end;
end;

class procedure TMemoryLeakMonitor.StopTracking;
begin
  Lock;
  try
    GTracking := False;
  finally
    Unlock;
  end;
end;

class function TMemoryLeakMonitor.EndTracking(out Description: string): Integer;
var
  Cleaner: TProc;
begin
  Description := '';
  if not GInstalled then
    Exit(0);
  // Pooled objects are freed while the blocks are still tracked
  for Cleaner in GPoolCleaners do
    try
      Cleaner();
    except
      // A failing cleaner must not hide the result of the test
    end;
  // Nothing allocated from here on is the test's
  Lock;
  try
    GTracking := False;
    Result := GLive + GOverflow;
  finally
    Unlock;
  end;
  if Result > 0 then
    Result := DescribeLiveBlocks(Description);
end;

initialization

finalization
  TMemoryLeakMonitor.Uninstall;
  GIgnoredClasses := nil;
  GPoolCleaners := nil;
  GCacheRoots := nil;

end.
