<#
.SYNOPSIS
  Zips a Linux bootstrap binary for AWS Lambda provided.al2023.
#>
param(
  [Parameter(Mandatory = $true)]
  [string]$BootstrapPath,
  [string]$OutZip = '',
  [string]$RepoRoot = ''
)

$ErrorActionPreference = 'Stop'
if (-not $RepoRoot) {
  $RepoRoot = Resolve-Path (Join-Path $PSScriptRoot '..\..')
}
if (-not (Test-Path $BootstrapPath)) {
  throw "Bootstrap not found: $BootstrapPath"
}
if (-not $OutZip) {
  $OutZip = Join-Path $RepoRoot 'Output\lambda\hello-bootstrap.zip'
}
$OutDir = Split-Path $OutZip -Parent
New-Item -ItemType Directory -Path $OutDir -Force | Out-Null
$Stage = Join-Path $OutDir 'stage-bootstrap'
Remove-Item $Stage -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Path $Stage -Force | Out-Null
Copy-Item $BootstrapPath (Join-Path $Stage 'bootstrap') -Force
# Ensure Unix executable bit when packaging on Windows via WSL/zip notes in README.
if (Test-Path $OutZip) { Remove-Item $OutZip -Force }
Compress-Archive -Path (Join-Path $Stage 'bootstrap') -DestinationPath $OutZip -Force
Write-Host "Packed $OutZip"
Write-Host "On Linux/WSL prefer: chmod +x bootstrap && zip -j function.zip bootstrap"
