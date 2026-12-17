# Behavior changes to validate before the release

These fixes change what existing code observes at run time. Each one has a
regression test, and the suites run on 2026-12-16 passed (book examples, mocks,
DI, Web, Core, Hubs; `Dext.Entity.UnitTests` keeps its two known failures).
That is not enough for a change of behavior: before the release, run the full
battery (every project under `Tests`, the samples, the book examples and the
benchmarks) and review the applications that use these features.

| Commit | Change | What can break |
| --- | --- | --- |
| `3df40f49` | `Arg` matchers are kept per thread. | Code that registered matchers on one thread and consumed them on another (not a supported pattern). |
| `e033bffb` | A missing snapshot fails and saves `.received.json`; only `SNAPSHOT_UPDATE=1` or a rename approves. | Suites whose snapshots were never committed, or CI jobs that relied on the first run writing them. |
| `ea892a43` | With a coverage threshold, a missing report or an empty measurement fails, shown as `n/a`. | Pipelines with a threshold whose coverage step produced no data and passed anyway. |
| (backing fields) | `[Field]` without a name and `UseField` use `F` + property name, as documented (before, they used the property name itself, which never matches a field). The fluent `TEntityBuilder` gains `UseField` and `HasFieldName`. Loading a read-only property without the opt-in still fails, now with a hint. | Mappings that used `[Field]`/`UseField` without a name: hydration now writes the field instead of calling the setter, so setter logic no longer runs on load. |
| (Prop&lt;TGUID&gt; hydration) | `TPropConverter.FromDatabase` applies the inner type converter (`TGuidConverter` / `TUuidConverter`); brace-less GUID strings from SQLite load into `Prop<TGUID>` / `Prop<TUUID>`. Before, load raised `Invalid class typecast`. | Code that depended on `Prop<TGUID>` failing to load (unlikely). String→GUID conversion via `TValueConverter` also accepts brace-less forms. |
| (Prop&lt;TGUID&gt; key) | The identity map builds the key of a tracked entity with the same function that reads it from a row (`TValueToKeyString`), and GUID text is normalized to `{lowercase}`. A `Prop<TGUID>` key used to become the text `(record)` for every entity. `TPropConverter.ToDatabase` converts an already unwrapped value with the converter of its type (batch inserts of `Prop<TGUID>` raised `Invalid class typecast`). | String keys that look like a GUID are compared without case. Batch inserts of other `Prop<T>` values now go through the converter of `T`, as single-row inserts already did. |
| (Prop&lt;Nullable&lt;T&gt;&gt; update) | `IsNullable` looks only at the outer generic type. It used to match any type name containing `Nullable<`, so `Prop<Nullable<T>>` was read as a `Nullable` at the wrong offset and the UPDATE wrote `NULL` for a value that went from null to set. | Code that passed a `Prop<Nullable<T>>` to `IsNullable`/`TNullableHelper` and expected `True` (it never read the right value). Other record types whose generic name ends in `Nullable` still count as nullable. |
| (lost mock setup) | A `Setup...When` or `Received` whose call never reached the interceptor (class method without RTTI, non-virtual method, interface without `{$M+}`) raises `EMockException` at the next `Setup`, `Received`, `Verify`, `VerifyNoOtherCalls` or `Instance` of that mock (`Setup`/`Received`/`Verify` also see a lost setup of another live mock on the thread). The Dext runner checks after each test method (`TTestRunnerRegistry.RegisterTestEndCheck`) and fails the test with `ETestEndCheckFailed`, putting that message before the error the test raised. Before, the mock stayed waiting and took the next intercepted call as the setup. | Tests that passed while one of their setups was silently ignored now fail. Code that called `Setup...When` on a method it knew was not intercepted. |
| `50110287` | DI never falls back to the inherited `TObject.Create`; an unsatisfiable class raises `No satisfiable constructor found`. | Applications that resolved a class with missing registrations and received an instance with `nil` dependencies (also cached for later containers). |

Rule for future changes of this kind: a fix that changes observable behavior of
the container, the runner, the assertions or the CLI is listed here, and the
release is blocked until the full battery has been run against it.
