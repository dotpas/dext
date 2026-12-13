---
name: dext-async
description: Compose Dext async work with TAsyncTask — WhenAll/WhenAny, Parallel For, progress, retry/timeout, and TTestScheduler. Use instead of raw TTask for framework-aligned concurrency.
---

# Async composition (`TAsyncTask`)

```pascal
uses Dext.Threading.Async;
```

## Run / Await

```pascal
TAsyncTask.Run(procedure begin DoWork; end).Await;

Profile := TAsyncTask.Run<TUserProfile>(
  function: TUserProfile
  begin
    Result := LoadProfile;
  end).Await;
```

Also: skill `dext-background` for hosted services + Options.

## WhenAll / WhenAny (S88)

```pascal
T1 := TAsyncTask.Run(procedure begin DoA; end).Start;
T2 := TAsyncTask.Run(procedure begin DoB; end).Start;

All := TAsyncTask.WhenAll([T1, T2]);
TAsyncTask.WaitPumping(All);

Any := TAsyncTask.WhenAny([T1, T2]);

Values := TAsyncTask.WhenAll<Integer>([
  function: Integer begin Result := 1; end,
  function: Integer begin Result := 2; end
]).Await; // TArray<Integer>
```

Empty `WhenAll([])` / `WhenAny([])` complete immediately.

## Parallel For (S94)

```pascal
TAsyncTask.&For(0, 1000)
  .Process(
    procedure(I: Integer)
    begin
      ProcessItem(I);
    end)
  .MaxDegreeOfParallelism(4)
  .Await;
```

`MaxDegreeOfParallelism(0)` = host-sensible default. Use `WithCancellation` for cooperative stop.

## Progress / retry / timeout

- Progress: Book `10-advanced/async-progress.md`
- Fluent Retry/Timeout stay simple; jitter / predicate / HardAbort / scheduler live on Resilience `TRetryOptions` / `TTimeoutOptions` — skill `dext-resilience`
- Deterministic tests: `TTestScheduler` from `Dext.Threading.Async.Scheduler` (`Post` / `PostDelayed` / `AdvanceBy` / `RunUntilIdle`)

## Rules

- Prefer `TAsyncTask` / `TAsyncBuilder<T>` over inventing raw `ITask` wrappers in app code.
- Cloud/Mongo queue APIs already return builders — call `.Await`, do not nest `TAsyncTask.Run` around them without reason.

## Refs

- Book `10-advanced/async-api.md`, `async-when-all.md`, `async-parallel-for.md`, `async-retry.md`, `async-timeout.md`, `async-progress.md`
- Skills `dext-background`, `dext-resilience`
