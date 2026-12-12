# Dext Testing: tasks to investigate

Findings from running the Core suite with the per-test memory leak check
(`Dext.Core.UnitTests.exe -no-wait -leaks`, December 2026). 76 of 464 tests
fail the check; the suite passes without it. Each item says what was seen, the
likely cause, and what closes it. None of these is confirmed as a bug yet.

Reproduce:

```powershell
. .\Scripts\set_env.ps1 -Platform Win32 -Config Debug
# build Tests\Core\UnitTests\Dext.Core.UnitTests.dproj, then:
Dext.Core.UnitTests.exe -no-wait -leaks -events:core-leaks.ndjson
```

The `test` events with `"message":"Memory leak: ..."` list the classes left
alive after `[TearDown]`.

## T1. Background jobs: every test leaves the storage and the client alive

- **Seen:** `TJobEngineTests`, 11 of 11 tests. Each leaves `TInMemoryJobStorage`,
  `TJobClient`, `TThreadList<TJobInfo>`, `TList<TJobInfo>` and a `TObject`
  (a lock). The SQLite tests also leave the FireDAC SQLite driver objects.
- **Likely:** the test (or the engine) keeps the storage and the client after
  the engine stops: a field the fixture does not clear, or a reference cycle
  between the client, the storage and the server. Every test, not only the
  first, so it is not a cache.
- **Close:** find who holds them after the test; fix the cycle or the teardown.
  Then the fixture should pass `-leaks`.

## T2. JSON plan caches are never freed

- **Seen:** most failures are `Dext.Json.*` fixtures, usually the first tests of
  each one: `TSerializationPlanHolder`, `TRecordPlanHolder`,
  `TDextTypeCodecPlan`, `TJsonFormatTwoAttributes`. The same classes appear in
  the FastMM report when the process ends, with or without `-leaks`.
- **Likely:** a per-type serialization plan cache filled on first use and not
  released at finalization. Being a cache explains the per-test report; the
  shutdown report says it is also never freed.
- **Close:** free the cache at finalization (or register the entries with
  `RegisterExpectedMemoryLeak` if they must outlive it). Then add the cache
  class to `KNOWN_CACHES` in `Dext.Testing.Memory`, so `-leaks` leaves it out.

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

## T5. Background events: DI container on first use

- **Seen:** `TEventsBackgroundTests`, first test only: DI internals
  (`TRawDictionary`, `TServiceDescriptor`, `TServiceTypeComparer`).
- **Likely:** the same first-use cache seen in the book's chapter 17 example,
  confirmed there with an isolated repro: only the first container leaks.
- **Close:** warm the container up in `[BeforeAll]`, or name the cache class so
  `-leaks` can leave it out.

## T6. Optimization hint on Linux

- **Done:** `Dext.Testing` emits a compile-time hint on Linux when a unit is
  compiled with optimization (`$O+`), because the stack trace then loses the
  frames of small routines.
