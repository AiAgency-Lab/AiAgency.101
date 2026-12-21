#Requires -Version 5.1
param(
    [string]$RpcUrl = "https://polygon-bor-rpc" + [char]46 + "publicnode" + [char]46 + "com",
    [switch]$Broadcast
)
$ErrorActionPreference = "Stop"
$BaseDir = (Get-Location).Path
$Seal = Get-Content (Join-Path $BaseDir "btree_root_seal.json") -Raw | ConvertFrom-Json
$Node = if (Test-Path .\sovereign_node_state.json) { Get-Content .\sovereign_node_state.json -Raw | ConvertFrom-Json } else { [pscustomobject]@{ ipfs_cid="bafybeiglocal" } }
$env:BTREE_ROOT = $Seal.btree_root
$env:ATM_HASH   = $Seal.atmospheric_arcs_hash
$env:IPFS_CID   = $Node.ipfs_cid

Write-Host "========================================================================================" -ForegroundColor DarkGray
Write-Host " ON-CHAIN POLYGON MAINNET ANCHOR // SHA1296000ARCS + ROBDOENET ECOGEO SUITE" -ForegroundColor Green
Write-Host "  BTREE_ROOT (bytes32) : $($env:BTREE_ROOT)" -ForegroundColor Cyan
Write-Host "  ATM_HASH   (bytes32) : $($env:ATM_HASH)" -ForegroundColor Yellow
Write-Host "  IPFS_CID             : $($env:IPFS_CID)" -ForegroundColor White
Write-Host "  Target RPC           : $RpcUrl" -ForegroundColor Magenta
Write-Host "========================================================================================" -ForegroundColor DarkGray

if ($Broadcast -or $env:FUNDING_WALLET_KEY) {
    if (-not $env:FUNDING_WALLET_KEY) { Write-Error "Set `$env:FUNDING_WALLET_KEY to sign and broadcast on-chain." }
    & forge script script/DeployRobdoeNet.s.sol:DeployRobdoeNet --rpc-url $RpcUrl --private-key $env:FUNDING_WALLET_KEY --broadcast
} else {
    if (Get-Command forge -ErrorAction SilentlyContinue) {
        Write-Host "[SIMULATING ON-CHAIN TX VIA FORGE] Running dry-run against Polygon Mainnet state..." -ForegroundColor Cyan
        & forge script script/DeployRobdoeNet.s.sol:DeployRobdoeNet --rpc-url $RpcUrl
    }
    Write-Host "`n[ANCHOR ARMED] To broadcast live to Polygon Mainnet:" -ForegroundColor Green
    Write-Host "  `$env:FUNDING_WALLET_KEY = `"0xYOUR_PRIVATE_KEY`"" -ForegroundColor White
    Write-Host "  .\execute_foundry_and_uns.ps1 -Broadcast" -ForegroundColor Yellow
}
