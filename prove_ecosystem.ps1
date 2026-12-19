# ==============================================================================
# SOVEREIGN 1-OF-1 ECOSYSTEM: COMPLETE CRYPTOGRAPHIC PROOF & AUDIT (PS 5.1)
# ==============================================================================
$ErrorActionPreference = "SilentlyContinue"

$Rpc31337 = "http://127.0.0.1:31337"
$Rpc31334 = "http://127.0.0.1:31334"

$Targets = @(
    @{ Manifest = "deployment_1of1_31337.json";     Chain = "31337"; Rpc = $Rpc31337; Label = "RobDoe-1of1-Root";       Addr = "0x68cAd734a0ff70C35bEB2B6D76aB329B82BE8A30" },
    @{ Manifest = "deployment_com_1of1_31337.json"; Chain = "31337"; Rpc = $Rpc31337; Label = "RobDoe-COM-1of1";        Addr = "0x848DEfD2C16C90562D0BDFc0b41492455b9a178c" },
    @{ Manifest = "deployment_chain_31337.json";    Chain = "31337"; Rpc = $Rpc31337; Label = "SovereignToken20";       Addr = "0xCf7Ed3AccA5a467e9e704C703E8D87F634fB0Fc9" },
    @{ Manifest = "deployment_chain_31337.json";    Chain = "31337"; Rpc = $Rpc31337; Label = "SovereignDomainRegV2";   Addr = "0xDc64a140Aa3E981100a9becA4E685f962f0cF6C9" },
    @{ Manifest = "deployment_chain_31337.json";    Chain = "31337"; Rpc = $Rpc31337; Label = "RobDoeNFT";              Addr = "0x5FC8d32690cc91D4c39d9d3abcBD16989F875707" },
    @{ Manifest = "deployment_chain_31337.json";    Chain = "31337"; Rpc = $Rpc31337; Label = "SovereignLattice1155";   Addr = "0x0165878A594ca255338adfa4d48449f69242Eb8F" },
    @{ Manifest = "deployment_chain_31337.json";    Chain = "31337"; Rpc = $Rpc31337; Label = "SovereignFullArchive";   Addr = "0xa513E6E4b8f2a923D98304ec87F64353C4D5C853" },
    @{ Manifest = "deployment_chain_31337.json";    Chain = "31337"; Rpc = $Rpc31337; Label = "SovereignEquilibrium";   Addr = "0x2279B7A0a67DB372996a5FaB50D91eAA73d2eBe6" },
    @{ Manifest = "deployment_chain_31334.json";    Chain = "31334"; Rpc = $Rpc31334; Label = "SovereignToken20";       Addr = "0xB7f8BC63BbcaD18155201308C8f3540b07f84F5e" },
    @{ Manifest = "deployment_chain_31334.json";    Chain = "31334"; Rpc = $Rpc31334; Label = "SovereignDomainRegV2";   Addr = "0xA51c1fc2f0D1a1b8494Ed1FE312d7C3a78Ed91C0" },
    @{ Manifest = "deployment_chain_31334.json";    Chain = "31334"; Rpc = $Rpc31334; Label = "RobDoeNFT";              Addr = "0x0DCd1Bf9A1b36cE34237eEaFef220932846BCD82" },
    @{ Manifest = "deployment_chain_31334.json";    Chain = "31334"; Rpc = $Rpc31334; Label = "SovereignLattice1155";   Addr = "0x9A676e781A523b5d0C0e43731313A708CB607508" },
    @{ Manifest = "deployment_chain_31334.json";    Chain = "31334"; Rpc = $Rpc31334; Label = "SovereignFullArchive";   Addr = "0x0B306BF915C4d645ff596e518fAf3F9669b97016" },
    @{ Manifest = "deployment_chain_31334.json";    Chain = "31334"; Rpc = $Rpc31334; Label = "SovereignEquilibrium";   Addr = "0x959922bE3CAee4b8Cd9a407cc3ac1C251C2007B1" }
)

$AuditResults = @()
Write-Host "`n==========================================================================" -ForegroundColor Cyan
Write-Host " EXECUTING FULL 14-CONTRACT SOVEREIGN 1-OF-1 ON-CHAIN PROOF AUDIT" -ForegroundColor Cyan
Write-Host "==========================================================================" -ForegroundColor Cyan

foreach ($t in $Targets) {
    $code     = cast code $t.Addr --rpc-url $t.Rpc
    $codeHash = if ($code -and $code -ne "0x") { cast keccak $code } else { "NO_CODE" }
    $byteLen  = if ($code -and $code -ne "0x") { ($code.Length - 2) / 2 } else { 0 }
    $balEth   = cast balance $t.Addr --ether --rpc-url $t.Rpc
    $name     = cast call $t.Addr "name()(string)" --rpc-url $t.Rpc
    $symbol   = cast call $t.Addr "symbol()(string)" --rpc-url $t.Rpc
    $supply   = cast call $t.Addr "totalSupply()(uint256)" --rpc-url $t.Rpc
    $owner    = cast call $t.Addr "ownerOf(uint256)(address)" 1 --rpc-url $t.Rpc
    $uri      = cast call $t.Addr "tokenURI(uint256)(string)" 1 --rpc-url $t.Rpc

    $record = [PSCustomObject]@{
        ChainId      = $t.Chain
        Manifest     = $t.Manifest
        ContractName = $t.Label
        Address      = $t.Addr
        Status       = if ($byteLen -gt 0) { "VERIFIED_LIVE" } else { "OFFLINE" }
        BytecodeSize = $byteLen
        Keccak256    = $codeHash
        BalanceETH   = $balEth
        AssetName    = $name
        Symbol       = $symbol
        TotalSupply  = $supply
        Token1Owner  = $owner
        Token1URI    = $uri
    }
    $AuditResults += $record

    $col = if ($byteLen -gt 0) { "Green" } else { "Red" }
    Write-Host ("[{0}] Chain {1} | {2,-22} | {3}" -f $record.Status, $t.Chain, $t.Label, $t.Addr) -ForegroundColor $col
    Write-Host ("   Asset: {0} ({1}) | Supply: {2} | Owner #1: {3}" -f $name, $symbol, $supply, $owner) -ForegroundColor White
    Write-Host ("   URI  : {0} | Bal: {1} ETH | Keccak256: {2}" -f $uri, $balEth, $codeHash) -ForegroundColor Gray
}

# Build & Seal Final JSON Proof Report
$ReportObj = [PSCustomObject]@{
    generated_utc      = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")
    total_contracts    = $AuditResults.Count
    verified_live      = ($AuditResults | Where-Object { $_.Status -eq "VERIFIED_LIVE" }).Count
    treasury_custody   = "0x84CA4aFC3F395ebc0b519680B546Cd604C9c2018"
    contracts          = $AuditResults
}

$ReportPath = ".\ecosystem_proof_report.json"
$ReportObj | ConvertTo-Json -Depth 6 | Set-Content -Path $ReportPath -Encoding UTF8
$FileHash = (Get-FileHash -Path $ReportPath -Algorithm SHA256).Hash

Write-Host "`n==========================================================================" -ForegroundColor Cyan
Write-Host " PROOF REPORT SEALED -> $ReportPath" -ForegroundColor Green
Write-Host " SHA-256 SEAL        -> $FileHash" -ForegroundColor Yellow
Write-Host "==========================================================================`n" -ForegroundColor Cyan
