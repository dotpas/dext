# Spec 96: Dext Testing MCP Server

**Status:** Draft (idea, open for analysis)  
**Author:** Dext Team  
**Date:** 2026-12-12  
**Area:** `Dext.Testing` / `Dext.AI.MCP`  
**Depends on:** [Book 15 - MCP Server](../Book/15-mcp-server/README.md), [Book 08 - Testing](../Book/08-testing/README.md)  
**Related:** `Docs/skills/dext-testing.md`, *Dext Testing* book, chapter 25 (testing with AI agents)

---

## 1. Context

An AI agent that works on a Delphi project with Dext Testing already has
everything it needs from the test executable, through the command line:

| Need | Today |
|------|-------|
| What exists | `-list`, `-list:tests.json` |
| Run a part | `-test:Unit.Class.Test`, `-category:`, `-exclude-category:` |
| Result for a program | exit codes 0 / 1 / 2 / 3 |
| What failed and where | `-events:run.ndjson` (message, `expected` / `actual`, stack, `smallest_case`) |
| Run only the failures | `-rerun-failed` |
| Leaks, flaky tests | `-leaks`, `-repeat:N` |

That works with any agent that can run a shell. It still leaves each agent to
discover the flags, build the command line, find the executable, wait for the
process, parse NDJSON and keep track of the last run. An MCP server can offer
the same capabilities as typed tools, with a schema the client already
understands, and with limits a shell does not have: which executables may run,
how long, how much output comes back.

Dext already ships an MCP server framework (`Dext.AI.MCP`: tools, resources and
prompts by RTTI attributes; stdio, HTTP streamable and SSE transports). This
spec is the idea of a Dext Testing server built on it. It is a draft: the goal
of this document is to fix the first scope and to keep a list of the cases we
still want to analyze before building it.

---

## 2. Goals

1. Expose the test executable of a project to MCP clients (Claude Code, Claude
   Desktop, Gemini, Cursor, any MCP client) as typed tools: list, run, read the
   result, rerun the failures.
2. Reuse what the runner already produces (`-list:`, `-events:`, exit codes,
   `.failed.txt`). The server is a thin layer: no second test protocol, no
   test logic inside the server.
3. Return structured results small enough for a model context: a summary
   first, the failures with evidence (message, `expected` / `actual`, first
   project frame of the stack, `smallest_case`), and the full detail only on
   request.
4. Be safe by default: only configured test executables run, with a timeout,
   and the server never edits source or test files.
5. Ship the prompts the book uses (questions before generating, invariants in
   two steps, suite review, failure triage) as MCP prompts.

---

## 3. Non-goals (for the first version)

- Writing, generating or changing tests or production code. The agent does
  that with its own file tools, and the person reviews it (book, chapter 25).
  The server only observes and executes.
- Approving anything (pull requests, quarantines, baselines).
- Replacing the Test Explorer in the IDE.
- Running arbitrary commands. Building a project is an open question (§8).

---

## 4. Shape

### 4.1 Process and transport

- A console application, `dext-test-mcp`, on `Dext.AI.MCP`.
- Default transport: **stdio**, started by the MCP client. HTTP streamable as
  an option for a shared or remote setup.
- Configuration file next to the project (`.dext/test-mcp.json`, name open):

```json
{
  "projects": [
    {
      "name": "core",
      "executable": "Tests/Core/UnitTests/Win32/Debug/Dext.Core.UnitTests.exe",
      "workingDirectory": ".",
      "defaultArguments": ["-no-wait"],
      "timeoutSeconds": 600
    }
  ],
  "maxOutputKb": 64
}
```

Only the executables listed here can run. Paths are resolved against the
configuration folder; a path outside it is refused.

### 4.2 Tools (first scope)

| Tool | Parameters | Returns |
|------|------------|---------|
| `list_projects` | - | The configured projects and whether each executable exists, with its date |
| `list_tests` | `project`, `filter?`, `category?` | Full names, categories, explicit / ignored, from `-list:` |
| `run_tests` | `project`, `tests?[]`, `categories?[]`, `excludeCategories?[]`, `leaks?`, `repeat?`, `includeExplicit?` | `runId`, exit code and its meaning, summary, failures (compact) |
| `get_failures` | `runId`, `detail?` (`compact` / `full`) | Each failure: full name, result, message, `expected` / `actual`, `smallest_case`, stack (first project frame or all) |
| `rerun_failed` | `project` | Same as `run_tests`, for the failures of the last run |
| `get_run` | `runId` | Summary, duration, `unstable` tests, path of the events file |

Results are built from the `-events:` file the server passes to each run.
The exit code is always returned with its meaning (0 passed, 1 a test failed,
2 nothing ran, 3 the runner did not finish), so the client never reads
"no failures" when nothing ran.

### 4.3 Resources

| URI | Content |
|-----|---------|
| `dext-test://skill` | `Docs/skills/dext-testing.md`: the API an agent should use (and what does not exist, such as a classic `Assert.AreEqual`) |
| `dext-test://runs/last` | Summary of the last run of each project |
| `dext-test://runs/{runId}/events` | The NDJSON of a run (size limited) |

### 4.4 Prompts

The four prompts of the book's chapter 25 (`examples/chapter-25-agentes/Prompts`):
questions before generating, invariants (analysis, then generation), suite
review, failure triage from the events. Each one with the restrictions it has
in the book: no invented answers, no change to an expected value, no approval.

---

## 5. Safety

- Only executables from the configuration; no shell, no arguments outside the
  documented runner flags (the server builds the command line).
- Timeout per run; a run that exceeds it is stopped and reported with exit
  code 3 semantics.
- One run at a time per project (a second call waits or is refused, to be
  decided).
- Output limits: compact results by default; stacks and events are cut at
  `maxOutputKb` and say so.
- Messages and stacks can carry customer data or internal paths. The server
  returns what the runner wrote; projects should use fictitious data in
  fixtures. A redaction hook is an open question (§8).

---

## 6. Plan (when we pick it up)

1. Analysis: go through §8 and decide what enters the first version.
2. Server skeleton on `Dext.AI.MCP` with stdio, configuration, `list_projects`
   and `list_tests`.
3. `run_tests`, `get_failures`, `get_run`, `rerun_failed` over `-events:`.
4. Resources and prompts.
5. Tests: the server against the runner regression executable (known
   failures, leaks, `-repeat`), plus a protocol test with a scripted client.
6. Docs: Book 08 (EN/PT), skill, features index; *Dext Testing* book,
   chapter 25 (the agent loop through MCP instead of the shell).

---

## 7. Acceptance criteria (first version)

- An MCP client lists the tests of a configured project and runs a single test
  by full name.
- A failing `Should(...).Be` comes back with `expected` and `actual` as fields.
- A run where the filter selects nothing comes back as exit code 2, not as a
  pass.
- `rerun_failed` runs only the failures of the previous run.
- An executable that is not configured cannot be run.
- A run that exceeds the timeout is stopped and reported.

---

## 8. Open questions and cases to analyze

This list is deliberately open. Add cases here before the work starts.

- **Build before run.** Should the server compile the test project (MSBuild or
  dcc, Win32 / Win64 / Linux64), or only run an executable that is already
  built? Building makes the loop complete for an agent; it also means running
  the compiler with project options, which widens what the server can do.
- **Stale executable.** Detect that sources are newer than the executable and
  say so, even without building.
- **Linux64 and remote runs.** Run a Linux build through WSL, Docker or SSH
  (the `Scripts/linux` path), and return the symbolized stack.
- **Test Explorer.** Share runs and history with the IDE expert: the agent sees
  the flaky history, the IDE sees the agent's runs. Or keep them separate.
- **Coverage.** Run with Delphi Code Coverage and return the uncovered lines of
  the changed units, as a map of what is missing, not a target.
- **History and flaky tests.** Keep the last N runs per project; answer "did
  this test fail before?" and "since when?".
- **Long runs.** Progress notifications while the suite runs (MCP
  notifications from the `-events:` stream), and cancellation.
- **Parallel runs.** `-parallel:N` and how leak detection (off in parallel) is
  reported.
- **Several projects in one call.** Unit and integration suites, CI-like.
- **Reports.** Produce JUnit / SonarQube / JSON (`-junit:`, `-json:`) through a
  tool, for an agent preparing a pull request.
- **Redaction.** A hook to mask values (connection strings, tokens, e-mails) in
  messages and stacks before they reach the client.
- **Read-only test files.** Should the server help enforce "the agent does not
  change existing tests", for example by reporting which test files changed
  since the last commit, next to the run result?
- **Mutation testing** (later): does the suite fail when the code is changed on
  purpose? Useful to judge an agent-written suite; large scope.
- **Other runners.** DUnitX / DUnit projects in the same repository: run them
  through their own executables and map the result, or leave them out.
- **Packaging.** Ship as part of Dext (`Apps/`), as a CLI command (`dext test
  mcp`), or both; registration snippets for Claude Code / Claude Desktop.
