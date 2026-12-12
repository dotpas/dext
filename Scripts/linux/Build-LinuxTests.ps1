<#
.SYNOPSIS
  Builds a Dext test project for Linux64 without PAServer and, optionally,
  runs it in Docker or WSL.

.DESCRIPTION
  dcclinux64 needs a Linux sysroot to link. Instead of importing an SDK
  through PAServer, this script uses the sysroot that make-linux-sysroot.sh
  builds on any Linux (a VM, WSL, Docker). With Docker available, -Sysroot
  docker builds it from a container.

  The test project is compiled from the Dext sources, with debug information
  and without optimization, so a failing test shows each frame with its file
  and line (llvm-symbolizer or addr2line must be on the Linux that runs it).

.EXAMPLE
  .\Build-LinuxTests.ps1 -Project ..\..\Tests\Testing\MyTests.dpr -Sysroot C:\tmp\linux-sysroot.tar.gz

.EXAMPLE
  .\Build-LinuxTests.ps1 -Project .\MyTests.dpr -Sysroot docker -Run docker -Arguments '-no-wait','-leaks'
#>
param(
  [Parameter(Mandatory)][string]$Project,
  # A folder, a .tar.gz from make-linux-sysroot.sh, or 'docker' to build one
  [string]$Sysroot = '',
  [string]$Root = (Resolve-Path "$PSScriptRoot\..\..").Path,
  [string]$Out = '',
  [string]$StudioVersion = '37.0',
  [string[]]$UnitPaths = @(),
  [string[]]$Defines = @('DEBUG'),
  [switch]$Optimize,
  [ValidateSet('none', 'docker', 'wsl')][string]$Run = 'none',
  [string[]]$Arguments = @('-no-wait'),
  [string]$DockerImage = 'ubuntu:24.04'
)

$ErrorActionPreference = 'Stop'
$Studio = "C:\Program Files (x86)\Embarcadero\Studio\$StudioVersion"
$Compiler = Join-Path $Studio 'bin\dcclinux64.exe'
if (-not (Test-Path $Compiler)) { throw "dcclinux64 not found: $Compiler (install the Linux platform in RAD Studio)" }
$Project = (Resolve-Path $Project).Path
if (-not $Out) { $Out = Join-Path $Root 'Temp\linux\out' }
$Out = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Out)
New-Item -ItemType Directory -Force $Out, (Join-Path $Out 'dcu') | Out-Null

# --- Sysroot ---------------------------------------------------------------
$SysrootDir = Join-Path $Root 'Temp\linux\sysroot'
if ($Sysroot -eq 'docker') {
  $Archive = Join-Path $Root 'Temp\linux\linux-sysroot.tar.gz'
  New-Item -ItemType Directory -Force (Split-Path $Archive) | Out-Null
  docker run --rm -v "${PSScriptRoot}:/scripts:ro" -v "$(Split-Path $Archive):/out" $DockerImage `
    bash /scripts/make-linux-sysroot.sh /out/linux-sysroot.tar.gz
  if ($LASTEXITCODE -ne 0) { throw 'make-linux-sysroot.sh failed in Docker' }
  $Sysroot = $Archive
}
if ($Sysroot -and (Test-Path $Sysroot -PathType Leaf)) {
  $Sysroot = (Resolve-Path $Sysroot).Path
  if (Test-Path $SysrootDir) { Remove-Item -Recurse -Force $SysrootDir }
  New-Item -ItemType Directory -Force $SysrootDir | Out-Null
  tar -xzf $Sysroot -C $SysrootDir
  if ($LASTEXITCODE -ne 0) { throw "Could not extract $Sysroot" }
} elseif ($Sysroot) {
  $SysrootDir = (Resolve-Path $Sysroot).Path
}
if (-not (Test-Path (Join-Path $SysrootDir 'usr\lib\x86_64-linux-gnu\crt1.o'))) {
  throw "No sysroot at $SysrootDir. Pass -Sysroot <folder|.tar.gz|docker> (see make-linux-sysroot.sh)."
}

# --- Compile ---------------------------------------------------------------
$Rtl = Join-Path $Studio 'lib\linux64\release'
$Sources = Join-Path $Root 'Sources'
$Units = @($Rtl, $Sources) + (Get-ChildItem $Sources -Directory -Recurse | ForEach-Object FullName) + $UnitPaths
$UnitList = $Units -join ';'
$LibPath = @($Rtl, "$SysrootDir\usr\lib\x86_64-linux-gnu", "$SysrootDir\lib\x86_64-linux-gnu") -join ';'
$Options = @('-Q', '-B', "-U$UnitList", "-I$UnitList", '-NSSystem;Posix;Data;Xml;Web;Net',
  "--syslibroot:$SysrootDir", "--libpath:$LibPath", "-E$Out", "-NU$(Join-Path $Out 'dcu')",
  '-V', '-VN')
if (-not $Optimize) { $Options += '-$O-' }
foreach ($D in $Defines) { $Options += "-D$D" }

& $Compiler @Options $Project 2>&1 | Where-Object { $_ -notmatch '^Linker command line' }
if ($LASTEXITCODE -ne 0) { throw "dcclinux64 failed ($LASTEXITCODE)" }
$Exe = Join-Path $Out ([IO.Path]::GetFileNameWithoutExtension($Project))
Write-Host "Linux executable: $Exe"

# --- Run -------------------------------------------------------------------
$Name = Split-Path $Exe -Leaf
$ArgLine = ($Arguments | ForEach-Object { "'$_'" }) -join ' '
switch ($Run) {
  'docker' {
    # binutils brings addr2line, which names the frames of a stack trace
    docker run --rm -v "${Out}:/w" -w /w $DockerImage bash -c `
      "(command -v addr2line >/dev/null || (apt-get update -qq && apt-get install -y -qq binutils >/dev/null)); chmod +x ./$Name; ./$Name $ArgLine"
    exit $LASTEXITCODE
  }
  'wsl' {
    $WslOut = (wsl wslpath -a ($Out -replace '\\', '/')).Trim()
    wsl --cd $WslOut bash -c "chmod +x ./$Name; ./$Name $ArgLine"
    exit $LASTEXITCODE
  }
  default { }
}
