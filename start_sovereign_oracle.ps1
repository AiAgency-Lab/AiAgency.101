#Requires -Version 5.1
param([switch]$Continuous, [string]$CsvPath = "")
$ErrorActionPreference = "Stop"
Write-Host "================================================================================" -ForegroundColor Cyan
Write-Host " MASTER SOVEREIGN LAUNCHER // AIAGENCY101.XYO // FULL STACK EXECUTION" -ForegroundColor White
Write-Host "================================================================================" -ForegroundColor Cyan
if (Test-Path .\reconcile_portfolio_truth.ps1) { .\reconcile_portfolio_truth.ps1 -CsvPath $CsvPath }
if (Test-Path .\multiverse_72day_oracle.ps1)   { .\multiverse_72day_oracle.ps1 -Cycles 2 }
if (Test-Path .\oracle_hut_72.ps1) { if ($Continuous) { .\oracle_hut_72.ps1 -Continuous } else { .\oracle_hut_72.ps1 -Cycles 4 } }
if (Test-Path .\mint_onchain.ps1) { .\mint_onchain.ps1 }