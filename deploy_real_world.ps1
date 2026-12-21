#Requires -Version 5.1
param(
    [string]$PolygonRpc = "https://polygon-bor-rpc.publicnode.com",
    [string]$EthRpc = "https://ethereum-rpc.publicnode.com",
    [string]$PrivateKey = $env:ORACLE_SIGNER_KEY,
    [switch]$Broadcast
)
$ErrorActionPreference = "Stop"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$BaseDir = (Get-Location).Path
Remove-Item -Path .\oracle_hut_72.ps1, .\multiverse_72day_oracle.ps1, .\reconcile_portfolio_truth.ps1, .\start_sovereign_oracle.ps1, .\portfolio_truth_seal.json, .\multiverse_72day_state.json -Force -ErrorAction SilentlyContinue

function Get-NativeBal([string]$Rpc, [string]$Addr) {
    $body = @{ jsonrpc="2.0"; method="eth_getBalance"; params=@($Addr,"latest"); id=1 } | ConvertTo-Json -Compress
    $hex  = (Invoke-RestMethod -Uri $Rpc -Method Post -Body $body -ContentType "application/json" -TimeoutSec 5).result
    return ([System.Numerics.BigInteger]::Parse("0" + $hex.Substring(2), [System.Globalization.NumberStyles]::HexNumber))
}
function Get-Erc20Bal([string]$Rpc, [string]$Token, [string]$Addr, [int]$Decimals) {
    $data = "0x70a08231000000000000000000000000" + $Addr.Substring(2).ToLower()
    $body = @{ jsonrpc="2.0"; method="eth_call"; params=@(@{to=$Token;data=$data},"latest"); id=2 } | ConvertTo-Json -Compress
    $hex  = (Invoke-RestMethod -Uri $Rpc -Method Post -Body $body -ContentType "application/json" -TimeoutSec 5).result
    if (-not $hex -or $hex -eq "0x") { return 0.0 }
    $bi = [System.Numerics.BigInteger]::Parse("0" + $hex.Substring(2), [System.Globalization.NumberStyles]::HexNumber)
    return ([double]$bi / [math]::Pow(10, $Decimals))
}

$Wallets = @(
    @{ Label="Self-Custody #1"; Addr="0x84CA4aFC3F395ebc0b519680B546Cd604C9c2018" },
    @{ Label="Self-Custody #2"; Addr="0xabf4e0A237E4632b1740fdBe118162aA33b4F5aD" },
    @{ Label="Custody Lite   "; Addr="0x1AE2AF702063d304F8EBAC2153c91D79c62E381c" }
)
$UsdcPolygon = "0x3c499c542cEF5E3811e1192ce70d8cC03d5c3359"
$UsdcEth     = "0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48"

Write-Host "========================================================================================" -ForegroundColor DarkGray
Write-Host " ROBDOENET.COM // LIVE MAINNET WALLET BALANCES & REAL-WORLD DEPLOYMENT" -ForegroundColor Green
Write-Host "========================================================================================" -ForegroundColor DarkGray
foreach ($w in $Wallets) {
    try {
        $pol  = ([double](Get-NativeBal $PolygonRpc $w.Addr)) / 1e18
        $eth  = ([double](Get-NativeBal $EthRpc     $w.Addr)) / 1e18
        $usdcP = Get-Erc20Bal $PolygonRpc $UsdcPolygon $w.Addr 6
        $usdcE = Get-Erc20Bal $EthRpc     $UsdcEth     $w.Addr 6
        Write-Host (" {0} ({1}) | POL: {2:N4} | ETH: {3:N4} | USDC(Pol): `${4:N2} | USDC(Eth): `${5:N2}" -f $w.Label, $w.Addr, $pol, $eth, $usdcP, $usdcE) -ForegroundColor Cyan
    } catch {
        Write-Host (" {0} ({1}) | RPC Query Error: {2}" -f $w.Label, $w.Addr, $_.Exception.Message) -ForegroundColor Yellow
    }
}
Write-Host "========================================================================================" -ForegroundColor DarkGray

$Seal = if (Test-Path .\btree_root_seal.json) { Get-Content .\btree_root_seal.json -Raw | ConvertFrom-Json } else { [pscustomobject]@{ btree_root="0x"+("0"*64) } }
$Node = if (Test-Path .\sovereign_node_state.json) { Get-Content .\sovereign_node_state.json -Raw | ConvertFrom-Json } else { [pscustomobject]@{ ipfs_cid="bafybeiglocal" } }
$env:BTREE_ROOT = $Seal.btree_root; $env:IPFS_CID = $Node.ipfs_cid

if (-not $Broadcast) {
    Write-Host "[READY FOR REAL-WORLD BROADCAST] To deploy ERC-20 + ERC-721 + ERC-1155 atomically:" -ForegroundColor Green
    Write-Host "  1) Set signer key : `$env:ORACLE_SIGNER_KEY = `"0xYOUR_PRIVATE_KEY`"" -ForegroundColor White
    Write-Host "  2) Broadcast live : .\deploy_real_world.ps1 -Broadcast -PolygonRpc $PolygonRpc" -ForegroundColor Yellow
    exit 0
}
if (-not $PrivateKey) { Write-Error "Set `$env:ORACLE_SIGNER_KEY or pass -PrivateKey to broadcast." }
if (-not (Get-Command forge -ErrorAction SilentlyContinue)) { Write-Error "Foundry (forge) not installed. Install Foundry (foundryup) to broadcast." }
& forge script script/DeployRobdoeNet.s.sol:DeployRobdoeNet --rpc-url $PolygonRpc --private-key $PrivateKey --broadcast
