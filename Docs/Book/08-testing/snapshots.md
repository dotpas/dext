# Snapshots

Compare a large result against an approved file instead of writing dozens of assertions.

## Basic example

```pascal
[Test]
procedure Report_Matches_The_Approved_Snapshot;
begin
  var Json := Service.GenerateReportJson(123);
  Should(Json).MatchSnapshot('report-123');
end;
```

`MatchSnapshot` works on strings, objects and interfaces; objects and interfaces are serialized to JSON first.

## Where snapshots live

Approved files live in a `Snapshots` folder next to the test executable: `{ExeDir}\Snapshots\report-123.json`. Commit them with the tests, and make sure the build copies the folder next to the `.exe` on CI.

## First run and mismatches

The behaviour follows Verify (.NET) and Jest on CI: nothing is approved silently.

| Situation | Result |
| --- | --- |
| The approved file does not exist | The test fails. The content is saved as `report-123.received.json` for review. |
| The content differs from the approved file | The test fails. The new content is saved as `report-123.received.json`. |
| The content matches | The test passes, and any old `.received.json` is removed. |

To approve, review the `.received.json` and rename it to `report-123.json`, or run the tests once with the environment variable `SNAPSHOT_UPDATE=1`, which writes every compared snapshot. Turn the variable off afterwards, so that the next run compares again.

## JSON comparison

When both sides are JSON, the comparison ignores formatting and the order of properties. Plain text must match exactly.

---

[← Assertions](assertions.md) | [Next: CLI →](../09-cli/README.md)
