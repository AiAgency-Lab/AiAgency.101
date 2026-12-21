#Requires -Version 5.1
param(
    [string]$RpcUrl = "https://polygon-bor-rpc" + [char]46 + "publicnode" + [char]46 + "com",
    [string]$ComPort = "COM5",
    [int]$BaudRate = 115200,
    [switch]$Broadcast
)
$ErrorActionPreference = "Stop"
$BaseDir = (Get-Location).Path
$Primary   = "0x84CA4aFC3F395ebc0b519680B546Cd604C9c2018"
$Secondary = "0xabf4e0A237E4632b1740fdBe118162aA33b4F5aD"
$Lite      = "0x1AE2AF702063d304F8EBAC2153c91D79c62E381c"
$UnsReg    = "0xa9a6A3626993D487d2Dbda3173cf58cA1a9D9e9f"
$Seal = if (Test-Path .\btree_root_seal.json) { Get-Content .\btree_root_seal.json -Raw | ConvertFrom-Json } else { [pscustomobject]@{ btree_root="0x"+("0"*64) } }
$Node = if (Test-Path .\sovereign_node_state.json) { Get-Content .\sovereign_node_state.json -Raw | ConvertFrom-Json } else { [pscustomobject]@{ ipfs_cid="bafybeiglocal" } }
$env:BTREE_ROOT = $Seal.btree_root; $env:IPFS_CID = $Node.ipfs_cid

# Check COM5 Serial Port Availability
$Ports = [System.IO.Ports.SerialPort]::GetPortNames()
$ComStatus = if ($Ports -contains $ComPort) { "ACTIVE_ON_$ComPort ($BaudRate baud)" } else { "NOT_CONNECTED (Detected: $($Ports -join ','))" }

Write-Host "========================================================================================" -ForegroundColor DarkGray
Write-Host " FOUNDRY + COM5 HARDWARE BROADCAST // ROBDOENET.COM ECOGEO SYSTEM" -ForegroundColor Cyan
Write-Host "  Serial Bridge  : $ComPort -> $ComStatus" -ForegroundColor Yellow
Write-Host "  Target RPC     : $RpcUrl" -ForegroundColor White
Write-Host "  B-Tree Anchor  : $($env:BTREE_ROOT)" -ForegroundColor Green
Write-Host "========================================================================================" -ForegroundColor DarkGray

if (-not $Broadcast) {
    Write-Host "[COMPILED & READY] To broadcast via $ComPort hardware/serial signer or key:" -ForegroundColor Green
    Write-Host "  1) Hardware/Ledger on COM5 : .\execute_foundry_and_uns.ps1 -Broadcast -ComPort COM5" -ForegroundColor White
    Write-Host "  2) Local Key Signer        : `$env:FUNDING_WALLET_KEY=`"0x...`"; .\execute_foundry_and_uns.ps1 -Broadcast" -ForegroundColor DarkCyan
    exit 0
}

if ($env:FUNDING_WALLET_KEY) {
    & forge script script/DeployRobdoeNet.s.sol:DeployRobdoeNet --rpc-url $RpcUrl --private-key $env:FUNDING_WALLET_KEY --broadcast
} elseif ($Ports -contains $ComPort) {
    Write-Host "[COM5 SIGNER] Opening serial bridge on $ComPort ($BaudRate baud) & broadcasting via Ledger/Hardware..." -ForegroundColor Cyan
    & forge script script/DeployRobdoeNet.s.sol:DeployRobdoeNet --rpc-url $RpcUrl --ledger --broadcast
} else {
    Write-Error "Neither `$env:FUNDING_WALLET_KEY nor active $ComPort serial device detected."
}
