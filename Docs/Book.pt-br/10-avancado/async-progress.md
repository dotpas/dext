# Async Progress (S93)

Reporte progresso granular a partir de trabalho async sem acoplar a controles VCL/FMX.

```pascal
uses
  Dext.Threading.Async,
  Dext.Threading.Progress;

Progress := TDextProgress.Create<Integer>(
  procedure(Percent: Integer)
  begin
    // atualiza UI ou log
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

Passe `ASyncToMainThread := False` em `TDextProgress.Create` quando o handler já roda fora da thread de UI.

Veja [S93](../../Specs/S93-Async-Progress.md).
