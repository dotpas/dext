<#
.SYNOPSIS
  Creates or updates a provided.al2023 Lambda from a bootstrap zip and enables a Function URL.
#>
param(
  [Parameter(Mandatory = $true)]
  [string]$ZipPath,
  [string]$FunctionName = 'dext-hello',
  [string]$Region = 'us-east-1',
  [string]$RoleArn = '',
  [int]$MemoryMb = 128,
  [int]$TimeoutSec = 10
)

$ErrorActionPreference = 'Stop'
if (-not (Get-Command aws -ErrorAction SilentlyContinue)) {
  throw 'AWS CLI (aws) is required on PATH.'
}
if (-not (Test-Path $ZipPath)) {
  throw "Zip not found: $ZipPath"
}
if (-not $RoleArn) {
  $RoleArn = $env:DEXT_LAMBDA_ROLE_ARN
}
if (-not $RoleArn) {
  throw 'Pass -RoleArn or set DEXT_LAMBDA_ROLE_ARN (execution role with AWSLambdaBasicExecutionRole).'
}

$exists = $false
try {
  aws lambda get-function --function-name $FunctionName --region $Region 2>$null | Out-Null
  if ($LASTEXITCODE -eq 0) { $exists = $true }
} catch { $exists = $false }

if ($exists) {
  Write-Host "Updating code for $FunctionName..."
  aws lambda update-function-code --function-name $FunctionName --zip-file "fileb://$ZipPath" --region $Region | Out-Null
  aws lambda wait function-updated --function-name $FunctionName --region $Region
  aws lambda update-function-configuration --function-name $FunctionName --memory-size $MemoryMb --timeout $TimeoutSec --region $Region | Out-Null
} else {
  Write-Host "Creating $FunctionName (provided.al2023)..."
  aws lambda create-function `
    --function-name $FunctionName `
    --runtime provided.al2023 `
    --role $RoleArn `
    --handler bootstrap `
    --zip-file "fileb://$ZipPath" `
    --memory-size $MemoryMb `
    --timeout $TimeoutSec `
    --architectures x86_64 `
    --region $Region | Out-Null
  aws lambda wait function-active --function-name $FunctionName --region $Region
}

$url = aws lambda create-function-url-config `
  --function-name $FunctionName `
  --auth-type NONE `
  --region $Region 2>$null | ConvertFrom-Json
if (-not $url.FunctionUrl) {
  $url = aws lambda get-function-url-config --function-name $FunctionName --region $Region | ConvertFrom-Json
}
aws lambda add-permission `
  --function-name $FunctionName `
  --statement-id FunctionURLAllowPublicAccess `
  --action lambda:InvokeFunctionUrl `
  --principal '*' `
  --function-url-auth-type NONE `
  --region $Region 2>$null | Out-Null

Write-Host "Function URL: $($url.FunctionUrl)"
Write-Host "Smoke: curl -s `"$($url.FunctionUrl)health`""
