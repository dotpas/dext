# Dext Testing: tasks to investigate

Findings from running the Core suite with the per-test memory leak check
(`Dext.Core.UnitTests.exe -no-wait -leaks`, December 2026). The first run failed
76 of 464 tests; after T1 and T2, 15 remain. The suite passes without the check.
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

## T3. JSON NextGen: one test leaves 248 JSON nodes

- **Seen:** `TJsonNextGenTests`, one test (the 12th): `TJsonArray x 125`,
  `TJsonObject x 123`.
- **Likely:** a parsed document the test does not free, or a node pool kept by
  the parser (`TThreadNodePool` also shows up in `TUserSecretsConfigurationTests`).
- **Close:** read that test; if it is the pool, treat it as a cache (T2); if not,
  free the document.

## T4. Resilience and cancellation: timers still alive after the test

- **Seen:** `TResilienceTests` (2 tests), `TCancellationTokenTests` (1 test):
  `TCancellationState`, `TCancellationToken`, `TEvent`, `TCriticalSection`.
- **Likely:** a `CancelAfter` timer or a retry wait still pending when the test
  returns; the objects are freed later by the timer thread.
- **Close:** decide whether the test must wait for the timer (dispose the
  source) or whether the API should release the state on dispose.

## T5. First use of the DI container and of FireDAC SQLite

- **Seen:** `TEventsBackgroundTests`, first test only: DI internals
  (`TRawDictionary`, `TServiceDescriptor`, `TServiceTypeComparer`).
  `TJobEngineTests.Sqlite_Orphan_Is_Requeued`, the first SQLite test: FireDAC
  driver objects (`TSQLiteExpressionFunction`, `TFDPhysSQLitePostEventFunc`).
- **Likely:** the same first-use cache seen in the book's chapter 17 example,
  confirmed there with an isolated repro: only the first container leaks.
- **Close:** warm the container up in `[BeforeAll]`, or name the cache class so
  `-leaks` can leave it out.

## T6. JSON: smaller first-use objects

- **Seen (one test each):** `TJsonObject`/`TJsonArray` and `TThreadNodePool`
  (NextGen provider), `TBase64StringEncoding` and `TURLEncoding` (the RTL
  `TNetEncoding` singletons), `TDictionary<PTypeInfo,string>` pairs in the enum
  style test.
- **Likely:** caches: the per-thread node pool, `TNetEncoding.Base64` and
  `.URL` created on first use, an enum name map. `TJsonCaseStyleTests.Threads_DifferentStyles`
  (8 nodes, 4 pools) is worth a look: it runs threads.
- **Close:** confirm each one, then name the caches in `KNOWN_CACHES`
  (`TNetEncoding` descendants can be left out like `TEncoding`).

## T7. Optimization hint on Linux

- **Done:** `Dext.Testing` emits a compile-time hint on Linux when a unit is
  compiled with optimization (`$O+`), because the stack trace then loses the
  frames of small routines.
