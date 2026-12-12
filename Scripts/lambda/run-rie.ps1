<#
.SYNOPSIS
  Runs the AWS Lambda Runtime Interface Emulator against a local bootstrap binary (Linux/WSL/Docker).
#>
param(
  [Parameter(Mandatory = $true)]
  [string]$BootstrapPath,
  [int]$Port = 9000,
  [string]$Image = 'public.ecr.aws/lambda/provided:al2023'
)

$ErrorActionPreference = 'Stop'
if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
  throw 'Docker is required for RIE.'
}
if (-not (Test-Path $BootstrapPath)) {
  throw "Bootstrap not found: $BootstrapPath"
}
$Abs = (Resolve-Path $BootstrapPath).Path
$Dir = Split-Path $Abs -Parent
$Name = Split-Path $Abs -Leaf
if ($Name -ne 'bootstrap') {
  Copy-Item $Abs (Join-Path $Dir 'bootstrap') -Force
  $Name = 'bootstrap'
}

Write-Host "Starting RIE on port $Port (image $Image)..."
docker run --rm -p "${Port}:8080" -v "${Dir}:/var/task:ro" --entrypoint /usr/local/bin/aws-lambda-rie $Image ./bootstrap
