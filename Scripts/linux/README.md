# Dext tests on Linux64 without PAServer

`Build-LinuxTests.ps1` compiles a Dext test project for Linux64 on the Windows
machine that has RAD Studio, without importing an SDK through PAServer, and can
run it in Docker or WSL.

dcclinux64 only needs a Linux *sysroot* to link: the C runtime objects, `libc`,
`libm`, `libgcc_s` and the dynamic loader. `make-linux-sysroot.sh` collects them
from the Linux it runs on.

## 1. Build the sysroot (once)

On any Linux (a VM, WSL, a container):

```bash
bash make-linux-sysroot.sh linux-sysroot.tar.gz
```

Or, with Docker on Windows, let the build script do it: `-Sysroot docker`.

Build the sysroot on the oldest distribution the tests must run on: an
executable linked against a newer glibc does not start on an older one.

## 2. Build, and run

```powershell
.\Build-LinuxTests.ps1 -Project ..\..\Tests\Testing\MyTests.dpr -Sysroot C:\tmp\linux-sysroot.tar.gz
.\Build-LinuxTests.ps1 -Project .\MyTests.dpr -Sysroot docker -Run docker -Arguments '-no-wait','-leaks'
.\Build-LinuxTests.ps1 -Project .\MyTests.dpr -Run wsl
```

The sysroot is kept in `Temp\linux\sysroot`, so later builds can omit `-Sysroot`.
The executable goes to `Temp\linux\out` (or `-Out`).

- Compiled from `Sources`, with debug information (`-V`), `DEBUG` defined and
  without optimization (`$O-`). Without `$O-`, small routines are folded into
  their callers and disappear from stack traces; `-Optimize` turns it back on,
  and `Dext.Testing` then emits a compile-time hint.
- A failing test shows each frame with file and line when `llvm-symbolizer` or
  `addr2line` (binutils) is installed where it runs. `-Run docker` installs
  binutils in the container when missing.
- The test executable accepts the same parameters as on Windows (`-no-wait`,
  `-list`, `-events:`, `-rerun-failed`, `-leaks`, ...) and returns the same exit
  codes.

## What was verified

Building with a sysroot from Ubuntu 24.04 (glibc 2.39) and running the result on
Ubuntu 24.04: the Dext.Testing runner, stack traces with file and line,
`-list`, `-events:`, `-rerun-failed` and `-leaks`. The `-Run docker`, `-Run wsl`
and `-Sysroot docker` paths were written for this script but not run yet: the
machine they were written on has neither Docker nor WSL.
