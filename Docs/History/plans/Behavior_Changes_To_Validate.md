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
| (read-only hydration) | A property without a setter is loaded through its `F` + name backing field; before, loading the entity raised `Property is read-only`. | Only entities that failed to load before; a class that has a read-only property and a field `F<Name>` holding something else would now receive the column value in that field. |
| (Prop&lt;TGUID&gt; hydration) | `TPropConverter.FromDatabase` applies the inner type converter (`TGuidConverter` / `TUuidConverter`); brace-less GUID strings from SQLite load into `Prop<TGUID>` / `Prop<TUUID>`. Before, load raised `Invalid class typecast`. | Code that depended on `Prop<TGUID>` failing to load (unlikely). String→GUID conversion via `TValueConverter` also accepts brace-less forms. |
| `50110287` | DI never falls back to the inherited `TObject.Create`; an unsatisfiable class raises `No satisfiable constructor found`. | Applications that resolved a class with missing registrations and received an instance with `nil` dependencies (also cached for later containers). |

Rule for future changes of this kind: a fix that changes observable behavior of
the container, the runner, the assertions or the CLI is listed here, and the
release is blocked until the full battery has been run against it.
