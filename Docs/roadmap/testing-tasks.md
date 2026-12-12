# Dext Testing: tasks to investigate

Findings from running the Core suite with the per-test memory leak check
(`Dext.Core.UnitTests.exe -no-wait -leaks`, December 2026). The first run failed
76 of 464 tests; after T1 to T6 none remain, with and without the check.
Each item says what was seen, the cause (or the likely cause), and what closes it.

Reproduce:

```powershell
. .\Scripts\set_env.ps1 -Platform Win32 -Config Debug
# build Tests\Core\UnitTests\Dext.Core.UnitTests.dproj, then:
Dext.Core.UnitTests.exe -no-wait -leaks -events:core-leaks.ndjson
```

The `test` events with `"message":"Memory leak: ..."` list the classes left
alive after `[TearDown]`.

## T1. Background jobs: every test left the storage and the client alive — done

- **Seen:** `TJobEngineTests`, 11 of 11 tests: `TInMemoryJobStorage`,
  `TJobClient`, `TThreadList<TJobInfo>`, `TList<TJobInfo>` and a lock.
- **Cause:** the test calls `TDextJobs.Initialize(FClient)`, and `TDextJobs`
  keeps the client in a class var; the client keeps the storage. `[TearDown]`
  cleared its own fields but not the facade, so each test's client lived until
  the next test replaced it. A test-side leak, not an engine bug.
- **Fix:** `[TearDown]` calls `TDextJobs.Initialize(nil)`. 10 of the 11 tests
  now pass `-leaks`; `Sqlite_Orphan_Is_Requeued` shows the FireDAC SQLite
  driver objects created on first use (see T5).

## T2. JSON: plan holders and instances leaked when a plan is refused — done

- **Seen:** `TSerializationPlanHolder`, `TRecordPlanHolder` and a
  `TJsonFormatTwoAttributes` in the FastMM report at the end of every Core run,
  with or without `-leaks`.
- **Cause:** two real leaks in `Dext.Json`, both on an exception.
  `GetOrBuildPlan` and `GetOrBuildRecordPlan` created the holder and then
  validated each member: a member with two format attributes raises, and the
  holder, not yet in the cache, was lost. And the class deserializer built the
  plan before its `try`, so the instance it had just created was lost too.
- **Fix:** both plan builders free the holder when building raises; the
  deserializer builds the plan inside the `try` whose `except` frees the
  instance. The shutdown report is gone. The plan holders and
  `TDextTypeCodecPlan` are caches filled on first use, now named in
  `KNOWN_CACHES`, so `-leaks` leaves them out.

## T3. JSON NextGen: one test left 248 JSON nodes — done

- **Cause:** not a leak. The NextGen parser returns released nodes to a
  per-thread pool (`TThreadNodePool`, up to 1024 objects and 1024 arrays) for
  reuse. The nodes a test parsed were in the pool when the check counted.
- **Fix:** `TMemoryLeakMonitor.AddPoolCleaner` (new) registers a routine that
  empties a pool before each count; the runner registers
  `TNextGenJsonPool.ClearPool`. The pool object itself and the default JSON
  provider are named in `KNOWN_CACHES`. This also closed the single-node
  reports of the JSON regression, bytes, record and user secrets tests.

## T4. Resilience and cancellation: timers still alive after the test — done

- **Cause, CancelAfter:** a source freed with a pending `CancelAfter` left its
  entry in the timer thread until it was due (100 s in the test), keeping the
  state, its lock and its event alive. A later `CancelAfter` also left the
  earlier entry behind. Fixed in `Dext.Threading.CancellationToken`: the
  destructor and `CancelAfter` drop the pending entries of the state
  (`TCancellationTimer.Unschedule`). The timer thread itself is created once
  per process and is named in `KNOWN_CACHES`.
- **Cause, timeout policy:** by design the action keeps running on its task
  after the timeout; the test ended while it still ran. The test now waits for
  the action. The RTL thread pool behind `TTask` is named in `KNOWN_CACHES`.

## T5. First use of the DI container and of FireDAC SQLite — done

- **Cause, DI:** `TDextServices.BuildServiceProvider` keeps the first provider
  of the process as `TDextServices.DefaultProvider`. Whichever test built a
  container first had it reported, with everything it owns. This also
  explains the "only the first container leaks" seen in the book's chapter 17
  example.
- **Fix:** `TMemoryLeakMonitor.AddCacheRoot` (new) names an object the process
  keeps on purpose; the runner registers `DefaultProvider`. The scan for what
  a cache reaches now also follows interface references deeper into an object
  (offsets up to 64), which a class with several interfaces needs.
- **Event bus:** `PublishBackground` cleared only its scope at the end of the
  dispatch; the provider and the event stayed in the closure, which the thread
  pool may keep until its next task. They are cleared now, and `TEventBus`
  has `PendingBackgroundCount` and `WaitForBackground(Timeout)`, which the
  tests use so they do not end while a dispatch still holds the container.
- **FireDAC:** the SQLite driver loads once per process. The two job fixtures
  that use it warm it up in `[BeforeAll]`. `TBackgroundJobsTests` also kept the
  client in `TDextJobs` between tests (as in T1); its `TearDown` clears it.

## T6. JSON: smaller first-use objects — done

- `TBase64StringEncoding`, `TURLEncoding`: `TNetEncoding` descendants are left
  out like `TEncoding`.
- The two enum name dictionaries the RTL builds on the first enum it
  converts are named in `KNOWN_CACHES`, as is the per-class tag map of the
  Protobuf cache.
- `Threads_DifferentStyles`: the node pools of the worker threads, closed by
  T3.

## Also found while closing T3 to T6

- **The check stopped after one test.** `Test_MemoryManager_IsRestoredAndReinstalled`
  removes the allocation tracker's memory manager and installs it again; the
  manager it restored was the one before the counting layer, so every later
  test ran without the check. `BeginTracking` now chains the counting layer
  again when it is no longer in place, and `[IgnoreMemoryLeaks]` takes the
  layer out of the chain for that test, so a test that swaps the memory
  manager sees the chain it expects. With the check working through the
  whole run, four more tests showed up and were closed above (prototypes,
  jobs, Protobuf).
- `Prototype.Entity<T>` keeps one prototype per class for the run: the two
  fixtures that use it create it in `[BeforeAll]`.
- `DEXT_LEAKS_DETAIL=1` lists every class in the message, not the first six.

## T7. Optimization hint on Linux

- **Done:** `Dext.Testing` emits a compile-time hint on Linux when a unit is
  compiled with optimization (`$O+`), because the stack trace then loses the
  frames of small routines.
