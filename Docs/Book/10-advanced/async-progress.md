# Async Progress (S93)

Report granular progress from async work without referencing VCL/FMX controls.

```pascal
uses
  Dext.Threading.Async,
  Dext.Threading.Progress;

Progress := TDextProgress.Create<Integer>(
  procedure(Percent: Integer)
  begin
    // update UI or log
  end);

Value := TAsyncTask.RunWithProgress<Integer, Integer>(
  function(P: IDextProgress<Integer>): Integer
  begin
    P.Report(50);
    Result := DoWork;
    P.Report(100);
  end,
  Progress).Await;
```

Pass `ASyncToMainThread := False` to `TDextProgress.Create` when the handler already runs off the UI thread.

See [S93](../../Specs/S93-Async-Progress.md).
