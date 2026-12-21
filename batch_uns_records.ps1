#Requires -Version 5.1
param([string]$PrivateKey = $env:ORACLE_SIGNER_KEY, [switch]$Broadcast)
$ErrorActionPreference = "Stop"
$BaseDir = (Get-Location).Path
$pRpc = "https://polygon-bor-rpc" + [char]46 + "publicnode" + [char]46 + "com"
$UnsRegistry = "0xa9a6A3626993D487d2Dbda3173cf58cA1a9D9e9f"
function Get-Sha([string]$D) { $s = [Security.Cryptography.SHA256]::Create(); try { return ([BitConverter]::ToString($s.ComputeHash([Text.Encoding]::UTF8.GetBytes($D)))).Replace("-","").ToLower() } finally { $s.Dispose() } }
$Node = if (Test-Path .\sovereign_node_state.json) { Get-Content .\sovereign_node_state.json -Raw | ConvertFrom-Json } else { [pscustomobject]@{ ipfs_cid="bafybeiglocal" } }
$Reg  = Get-Content .\domain_minting_registry.json -Raw | ConvertFrom-Json
$Keys = '["dweb.ipfs.hash","dns.A","crypto.ETH.address","crypto.MATIC.address","custom.resolver.target"]'
Write-Host "========================================================================================" -ForegroundColor DarkGray
Write-Host " UNSTOPPABLE DOMAINS UNS BATCH SETMANY // GENESIS MINT -> AIAGENCY101.XYO" -ForegroundColor Green
Write-Host "  Polygon UNS Registry : $UnsRegistry" -ForegroundColor Cyan
Write-Host "  IPFS CID Target      : $($Node.ipfs_cid)" -ForegroundColor Yellow
Write-Host "========================================================================================" -ForegroundColor DarkGray
foreach ($d in $Reg.domains) {
    $tid  = "0x" + (Get-Sha "ERC721-1OF1::$($d.domain)").Substring(0, 16)
    $Vals = "[`"$($Node.ipfs_cid)`",`"[```"34.68.218.70```"]`",`"0x84CA4aFC3F395ebc0b519680B546Cd604C9c2018`",`"0x1AE2AF702063d304F8EBAC2153c91D79c62E381c`",`"aiagency101.xyo`"]"
    Write-Host (" [READY] {0,-18} (ID: {1}) -> Resolves: aiagency101.xyo | Owner: {2}" -f $d.domain, $tid, $d.owner) -ForegroundColor White
    if ($Broadcast -and $PrivateKey -and (Get-Command cast -ErrorAction SilentlyContinue)) {
        & cast send $UnsRegistry "setMany(string[],string[],uint256)" $Keys $Vals $tid --rpc-url $pRpc --private-key $PrivateKey
    }
}
Write-Host "========================================================================================" -ForegroundColor DarkGray
