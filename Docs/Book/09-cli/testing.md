# CLI: Testing

The Dext CLI features a sophisticated integrated test runner.

## Running Tests

```bash
dext test
```
This will search for all `[TestFixture]` in your application and execute the test units.

## Code Coverage

Dext integrates with DelphiCodeCoverage to generate precise metrics:

```bash
dext test --coverage
```

### Report Options

- **HTML**: Visual report for humans.
- **XML**: For CI/CD integration (SonarQube, Azure DevOps).
- **JSON**: For custom processing.

```bash
# Generate HTML in a specific directory
dext test --coverage --html --output-dir .\reports
```

## Choosing the Delphi Version

`dext test` builds the test project with `msbuild`, after the `rsvars.bat` of one Delphi installation. `--delphi` (or `-d`) picks it:

```bash
dext test --coverage --delphi=37.0
```

The version comes from `~/.dext/config.yaml` (`dext env scan` fills it), then from the registry (`Software\Embarcadero\BDS\<version>`), then from the default `Studio\<version>` folder. A requested version is never replaced by another one: if it is not found, the command fails with code 1. Without `--delphi`, the `BDS` environment variable wins, then the newest installed version.

## Test Filtering

Run only the tests you are currently modifying:

```bash
# Filter by class or method name
dext test --filter TUserServiceTests
```

## Quality Gates (Thresholds)

You can fail the build if code coverage is lower than expected:

```bash
# Fails if coverage is below 80%
dext test --coverage --threshold 80
```

Below the threshold, and also when the suite fails, the process exits with code 1.

The threshold belongs to the project or the CI pipeline; without `--threshold` there is no gate. With a threshold, a missing coverage report or a measurement with no lines also fails: no data is reported as `n/a`, never as 100%.

---

[← Scaffolding](scaffolding.md) | [Next: Dashboard →](dashboard.md)
