# =============================================================================
# Test.RedirectedOutput.ps1
# Regression: with stdout redirected (CI logs), the DUnit C++ host must write
# the whole TextTestRunner report. The Delphi RTL buffers Output on a pipe or
# file, and the C++ host lost the tail ("OK: 5 t") until the adapter called
# FlushDelphiOutput. Builds this sample (Win32, Debug), runs it redirected and
# checks the last failure of the report and the exit code.
# =============================================================================
param(
    [string]$Studio = 'C:\Program Files (x86)\Embarcadero\Studio\37.0'
)
$ErrorActionPreference = 'Stop'
$Here = $PSScriptRoot
$Sources = [System.IO.Path]::GetFullPath((Join-Path $Here '..\..\..\Sources'))
$Project = Join-Path $Here 'DextDUnitSmokeTestsP.cbproj'
$Rsvars = Join-Path $Studio 'bin\rsvars.bat'
$Exe = Join-Path $Here 'Win32\Debug\DextDUnitSmokeTestsP.exe'
$Out = Join-Path $env:TEMP 'DextDUnitSmoke.redirected.txt'

cmd /c "call `"$Rsvars`" && set `"DEXT=$Sources`" && msbuild `"$Project`" /t:Build /p:Config=Debug /p:Platform=Win32 /nologo /v:minimal"
if ($LASTEXITCODE -ne 0) {
    Write-Host '[FAIL] build' -ForegroundColor Red
    exit 1
}

cmd /c "`"$Exe`" > `"$Out`" 2>&1"
$Code = $LASTEXITCODE
$Text = Get-Content $Out -Raw

# The sample fails two tests on purpose: exit code 1, and the report must end
# with the second failure and its message.
$Ok = ($Code -eq 1) -and
      $Text.Contains('2) [SmokeTestCase] TSmokeTestCase.TestDeepCallFail') -and
      $Text.Contains('deep chain fail for Explorer stack, expected: <2> but was: <3>')
if ($Ok) {
    Write-Host '[PASS] redirected report is complete (exit code 1, 2 failures)' -ForegroundColor Green
    exit 0
}
Write-Host "[FAIL] redirected report is cut or exit code is $Code" -ForegroundColor Red
Write-Host $Text
exit 1
