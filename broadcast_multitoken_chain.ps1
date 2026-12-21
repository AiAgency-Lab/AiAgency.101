#Requires -Version 5.1
param(
    [string]$RpcUrl = "https://publicnode.com",
    [string]$PrivateKey = $env:ORACLE_SIGNER_KEY,
    [string]$Erc721Address = "",
    [string]$Erc1155Address = "",
    [switch]$Broadcast
)
$ErrorActionPreference = "Stop"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$BaseDir = (Get-Location).Path
$ManifestPath = Join-Path $BaseDir "robdoenet_multitoken_manifest.json"
$LedgerPath   = Join-Path $BaseDir "sovereign_chain_ledger.jsonl"
$SealPath     = Join-Path $BaseDir "btree_root_seal.json"
if (-not (Test-Path $ManifestPath)) { Write-Error "Run .\deploy_robdoenet_tokens.ps1 first." }
function Get-Sha([string]$D) { $s = [Security.Cryptography.SHA256]::Create(); try { return ([BitConverter]::ToString($s.ComputeHash([Text.Encoding]::UTF8.GetBytes($D)))).Replace("-","").ToLower() } finally { $s.Dispose() } }

# 1. Hash Multi-Token Manifest & Append to Cryptographic Chain Ledger
$RawManifest  = Get-Content $ManifestPath -Raw
$ManifestObj  = $RawManifest | ConvertFrom-Json
$ManifestHash = Get-Sha $RawManifest
$PrevHash     = "0" * 64; $Seq = 1
if (Test-Path $LedgerPath) {
    $Lines = @(Get-Content $LedgerPath)
    if ($Lines.Count -gt 0) {
        $Last = $Lines[-1] | ConvertFrom-Json
        $PrevHash = [string]$Last.chain_hash; $Seq = [int]$Last.seq + 1
    }
}
$ChainHash = Get-Sha "$Seq|$PrevHash|$ManifestHash|ERC20+ERC721+ERC1155"
$LedgerEntry = [pscustomobject]@{
    seq = $Seq; timestamp = (Get-Date).ToString("o"); system = "RobdoeNet.com-EcoGeo";
    standards = @("ERC20", "ERC721", "ERC1155"); manifest_sha256 = "0x$ManifestHash";
    prev_hash = "0x$PrevHash"; chain_hash = $ChainHash
}
Add-Content -Path $LedgerPath -Value ($LedgerEntry | ConvertTo-Json -Compress) -Encoding UTF8

# 2. Recompute Order-4 B-Tree Root across All Sovereign Ledger Entries
$Leaves = @(foreach ($l in (Get-Content $LedgerPath)) { ($l | ConvertFrom-Json).chain_hash })
$Cur = $Leaves; $Depth = 0
while ($Cur.Count -gt 1) {
    $Depth++; $Next = @()
    for ($i = 0; $i -lt $Cur.Count; $i += 4) { $End = [math]::Min($i + 3, $Cur.Count - 1); $Next += (Get-Sha ($Cur[$i..$End] -join "|")) }
    $Cur = $Next
}
$BTreeRoot = "0x" + $Cur[0]

# 3. Seal B-Tree Root + Multi-Token Ledger into Git
$GitCommit = "NO_GIT"
if (Get-Command git -ErrorAction SilentlyContinue) {
    $SealObj = [pscustomobject]@{ timestamp=(Get-Date).ToString("o"); seq=$Seq; btree_root=$BTreeRoot; btree_depth=$Depth; ledger_entries=$Leaves.Count; manifest_sha256="0x$ManifestHash"; chain_head="0x$ChainHash" }
    [IO.File]::WriteAllText($SealPath, ($SealObj | ConvertTo-Json -Depth 3), (New-Object Text.UTF8Encoding($false)))
    git add RobdoeNetEcoGeoSystem.sol robdoenet_multitoken_manifest.json sovereign_chain_ledger.jsonl btree_root_seal.json broadcast_multitoken_chain.ps1 2>$null
    git commit --allow-empty -q -m "LEDGER+CHAIN-SEAL::SEQ-$Seq::$BTreeRoot"
    $GitCommit = (git rev-parse HEAD).Trim()
}

# 4. Live Chain Block Check & Foundry On-Chain Broadcast
$ChainIdHex = "OFFLINE"; $BlockHex = "OFFLINE"
try {
    $cReq = @{jsonrpc="2.0";method="eth_chainId";params=@();id=1}|ConvertTo-Json -Compress
    $bReq = @{jsonrpc="2.0";method="eth_blockNumber";params=@();id=2}|ConvertTo-Json -Compress
    $ChainIdHex = (Invoke-RestMethod -Uri $RpcUrl -Method Post -Body $cReq -ContentType "application/json" -TimeoutSec 4).result
    $BlockHex   = (Invoke-RestMethod -Uri $RpcUrl -Method Post -Body $bReq -ContentType "application/json" -TimeoutSec 4).result
} catch {}

Write-Host "================================================================================" -ForegroundColor DarkGray
Write-Host " ROBDOENET.COM ECOGEO // LEDGER & ON-CHAIN MULTI-TOKEN SEAL" -ForegroundColor Green
Write-Host "  Ledger Seq #$Seq   : 0x$ChainHash" -ForegroundColor Cyan
Write-Host "  Order-4 B-Tree  : $BTreeRoot (Leaves: $($Leaves.Count) | Depth: $Depth)" -ForegroundColor Yellow
Write-Host "  Git Seal Commit : $GitCommit" -ForegroundColor Magenta
Write-Host "  Target Chain    : $RpcUrl (ChainID: $ChainIdHex | Block: $BlockHex)" -ForegroundColor White
Write-Host "================================================================================" -ForegroundColor DarkGray

$Primary = $ManifestObj.wallets.primary_admin; $Lite = $ManifestObj.wallets.lite_minter
if (-not $Broadcast) {
    Write-Host "[LEDGER SEALED & CALLDATA READY] To broadcast transactions on-chain:" -ForegroundColor Green
    Write-Host "  1) Deploy ERC-20   : forge create RobdoeNetEcoGeoSystem.sol:RobdoeNetEcoGeoToken --rpc-url $RpcUrl --private-key `$env:ORACLE_SIGNER_KEY --constructor-args $Primary $Lite" -ForegroundColor DarkCyan
    Write-Host "  2) Deploy ERC-721  : forge create RobdoeNetEcoGeoSystem.sol:RobdoeNetSovereign721 --rpc-url $RpcUrl --private-key `$env:ORACLE_SIGNER_KEY --constructor-args $Primary $Lite" -ForegroundColor DarkCyan
    Write-Host "  3) Deploy ERC-1155 : forge create RobdoeNetEcoGeoSystem.sol:RobdoeNetEcoGeo1155 --rpc-url $RpcUrl --private-key `$env:ORACLE_SIGNER_KEY --constructor-args $Primary $Lite `"ipfs://$($ManifestObj.erc721_1of1[0].ipfsCid)/{id}.json`"" -ForegroundColor DarkCyan
    Write-Host "  4) Mint All Tokens : .\broadcast_multitoken_chain.ps1 -Broadcast -RpcUrl $RpcUrl -Erc721Address <0x...> -Erc1155Address <0x...> -PrivateKey `$env:ORACLE_SIGNER_KEY" -ForegroundColor Yellow
    exit 0
}
if (-not $PrivateKey -or -not $Erc721Address -or -not $Erc1155Address) { Write-Error "Provide -PrivateKey, -Erc721Address, and -Erc1155Address with -Broadcast." }
if (-not (Get-Command cast -ErrorAction SilentlyContinue)) { Write-Error "Foundry (cast) is required in PATH for -Broadcast." }
foreach ($nft in $ManifestObj.erc721_1of1) {
    $uri = "ipfs://$($nft.ipfsCid)/$($nft.domain).json"
    & cast send $Erc721Address "mintDomain1of1(address,uint256,string,string,bytes32,string,string)" $nft.owner $nft.tokenId $nft.domain $nft.geo $BTreeRoot $nft.ipfsCid $uri --rpc-url $RpcUrl --private-key $PrivateKey
}
& cast send $Erc1155Address "mintBatchModules(address,uint256[],uint256[],bytes32)" $Primary "[1,2,3]" "[10,64,12]" $BTreeRoot --rpc-url $RpcUrl --private-key $PrivateKey
Write-Host "[ON-CHAIN BROADCAST COMPLETE] All ERC-721 1-of-1 deeds & ERC-1155 modules minted." -ForegroundColor Green
