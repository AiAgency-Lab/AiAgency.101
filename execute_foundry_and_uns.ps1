#Requires -Version 5.1
param(
    [string]$RpcUrl = "https://polygon-bor-rpc" + [char]46 + "publicnode" + [char]46 + "com",
    [string]$GasAmountPol = "0.5ether",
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

if (Get-Command forge -ErrorAction SilentlyContinue) { & forge build }
Write-Host "========================================================================================" -ForegroundColor DarkGray
Write-Host " FOUNDRY & CAST EXECUTION PIPELINE // ROBDOENET.COM ECOGEO SYSTEM" -ForegroundColor Cyan
Write-Host "========================================================================================" -ForegroundColor DarkGray
if (-not $Broadcast) {
    Write-Host "[DRY-RUN READY] Set your local signer keys in PowerShell, then run with -Broadcast:" -ForegroundColor Green
    Write-Host "  `$env:FUNDING_WALLET_KEY = `"0xYOUR_FUNDED_WALLET_PRIVATE_KEY`"" -ForegroundColor White
    Write-Host "  `$env:LITE_SIGNER_KEY    = `"0xYOUR_0x1AE2_LITE_WALLET_PRIVATE_KEY`"" -ForegroundColor White
    Write-Host "  .\execute_foundry_and_uns.ps1 -Broadcast" -ForegroundColor Yellow
    exit 0
}
if (-not $env:FUNDING_WALLET_KEY) { Write-Error "Set `$env:FUNDING_WALLET_KEY before running with -Broadcast." }

# Step 1: Fund all 3 Genesis Wallets with POL Gas via cast send
foreach ($target in @($Primary, $Secondary, $Lite)) {
    Write-Host "[GAS FUND] Sending $GasAmountPol to $target..." -ForegroundColor Cyan
    & cast send $target --value $GasAmountPol --rpc-url $RpcUrl --private-key $env:FUNDING_WALLET_KEY
}

# Step 2: Deploy ERC-20 + ERC-721 + ERC-1155 & Mint All 1-of-1 Deeds via forge script
Write-Host "[FOUNDRY DEPLOY] Broadcasting DeployRobdoeNet.s.sol..." -ForegroundColor Green
& forge script script/DeployRobdoeNet.s.sol:DeployRobdoeNet --rpc-url $RpcUrl --private-key $env:FUNDING_WALLET_KEY --broadcast

# Step 3: Update Polygon UNS Records for Confirmed Domains (robdoe.com, robertdoe.pw, aiagency101.pw)
$UnsKey = if ($env:LITE_SIGNER_KEY) { $env:LITE_SIGNER_KEY } else { $env:FUNDING_WALLET_KEY }
$Keys = '["dweb.ipfs.hash","dns.A","crypto.ETH.address","crypto.MATIC.address","custom.resolver.target"]'
$Vals = "[`"$($Node.ipfs_cid)`",`"[```"34.68.218.70```"]`",`"$Primary`",`"$Lite`",`"aiagency101.xyo`"]"
foreach ($dom in @("robdoe.com", "robertdoe.pw", "aiagency101.pw")) {
    $tid = (& cast namehash $dom).Trim()
    Write-Host "[UNS UPDATE] Setting records for $dom ($tid)..." -ForegroundColor Yellow
    & cast send $UnsReg "setMany(string[],string[],uint256)" $Keys $Vals $tid --rpc-url $RpcUrl --private-key $UnsKey
}
