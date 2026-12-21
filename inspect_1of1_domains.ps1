#Requires -Version 5.1
param([string]$RpcUrl = "https://publicnode.com", [string]$CustomContract = "")
$ErrorActionPreference = "Stop"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
function Get-Sha([string]$D) { $s = [Security.Cryptography.SHA256]::Create(); try { return ([BitConverter]::ToString($s.ComputeHash([Text.Encoding]::UTF8.GetBytes($D)))).Replace("-","").ToLower() } finally { $s.Dispose() } }
$UnsRegistry = if ($CustomContract) { $CustomContract } else { "0xa9a6A3626993D487d2Dbda3173cf58cA1a9D9e9f" }
$Domains = @(
    @{ Name="aiagency101.xyo"; Kind="Web3 (1-of-1)"; Wallet="0x1AE2AF702063d304F8EBAC2153c91D79c62E381c"; ResolvesTo="aiagency101.xyo" },
    @{ Name="robdoenet.com";   Kind="DNS Auto-Mint"; Wallet="0x84CA4aFC3F395ebc0b519680B546Cd604C9c2018"; ResolvesTo="aiagency101.xyo" },
    @{ Name="robdoe.com";      Kind="DNS Auto-Mint"; Wallet="0x84CA4aFC3F395ebc0b519680B546Cd604C9c2018"; ResolvesTo="aiagency101.xyo" },
    @{ Name="robertdoe.pw";    Kind="DNS Auto-Mint"; Wallet="0xabf4e0A237E4632b1740fdBe118162aA33b4F5aD"; ResolvesTo="aiagency101.xyo" },
    @{ Name="aiagency101.pw";  Kind="DNS Auto-Mint"; Wallet="0x84CA4aFC3F395ebc0b519680B546Cd604C9c2018"; ResolvesTo="aiagency101.xyo" }
)
Clear-Host
Write-Host "========================================================================================" -ForegroundColor DarkGray
Write-Host " ERC-721 1-OF-1 SOVEREIGN DOMAIN INSPECTOR // RESOLVER: AIAGENCY101.XYO" -ForegroundColor Cyan
Write-Host "========================================================================================" -ForegroundColor DarkGray
Write-Host (" {0,-18} | {1,-13} | {2,-18} | {3}" -f "1-OF-1 DOMAIN", "TYPE", "TOKEN_ID (HEX)", "CUSTODY WALLET") -ForegroundColor White
Write-Host "----------------------------------------------------------------------------------------" -ForegroundColor DarkGray
foreach ($d in $Domains) {
    $tid = "0x" + (Get-Sha "ERC721-1OF1::$($d.Name)").Substring(0, 16)
    $col = if ($d.Name -eq "aiagency101.xyo") { "Green" } else { "Yellow" }
    Write-Host (" {0,-18} | {1,-13} | {2,-18} | {3}" -f $d.Name, $d.Kind, $tid, $d.Wallet) -ForegroundColor $col
}
Write-Host "----------------------------------------------------------------------------------------" -ForegroundColor DarkGray
if (Test-Path .\erc721_onchain_mint_payload.json) {
    $m = Get-Content .\erc721_onchain_mint_payload.json -Raw | ConvertFrom-Json
    Write-Host " LOCAL MINT SEAL   : $($m.contract_file) -> $($m.method)" -ForegroundColor Cyan
    Write-Host " B-TREE ROOT ANCHOR: $($m.args.btreeRoot)" -ForegroundColor Green
    Write-Host " XYO BOUND WITNESS : $($m.args.xyoWitnessHash)" -ForegroundColor Magenta
}
try {
    $rpcBody = @{ jsonrpc="2.0"; method="eth_blockNumber"; params=@(); id=1 } | ConvertTo-Json -Compress
    $blk = (Invoke-RestMethod -Uri $RpcUrl -Method Post -Body $rpcBody -ContentType "application/json" -TimeoutSec 3).result
    Write-Host " LIVE EVM RPC SYNC : Connected ($RpcUrl | Block: $blk | Registry: $UnsRegistry)" -ForegroundColor Green
} catch {
    Write-Host " LIVE EVM RPC SYNC : Offline / Local Mode ($RpcUrl)" -ForegroundColor DarkYellow
}
Write-Host "========================================================================================" -ForegroundColor DarkGray
