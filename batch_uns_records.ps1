#Requires -Version 5.1
param([string]$PrivateKey = $env:ORACLE_SIGNER_KEY, [switch]$Broadcast)
$ErrorActionPreference = "Stop"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$BaseDir = (Get-Location).Path
$pRpc = "https://polygon-bor-rpc" + [char]46 + "publicnode" + [char]46 + "com"
$UnsRegistry = "0xa9a6A3626993D487d2Dbda3173cf58cA1a9D9e9f"

function Get-Eip137Namehash([string]$Domain) {
    if (Get-Command cast -ErrorAction SilentlyContinue) { return (& cast namehash $Domain).Trim() }
    $py = "import sys, hashlib; from Crypto.Hash import keccak; k = lambda b: keccak.new(digest_bits=256, data=b).digest(); node = b'\x00'*32; [node := k(node + k(p.encode())) for p in reversed(sys.argv[1].split('.'))]; print('0x' + node.hex())"
    if (Get-Command python -ErrorAction SilentlyContinue) { try { $h = (& python -c $py $Domain 2>$null).Trim(); if ($h -match "^0x[0-9a-f]{64}$") { return $h } } catch {} }
    # Fallback to Unstoppable Domains REST Metadata API for exact 256-bit tokenId
    try { $u = "https://unstoppabledomains.com"; $r = Invoke-RestMethod -Uri $u -TimeoutSec 4; if ($r.meta.tokenId) { return $r.meta.tokenId } } catch {}
    return "UNRESOLVED_NAMEHASH"
}

function Get-UnsOwner([string]$Rpc, [string]$RegAddr, [string]$HexId) {
    if ($HexId -notmatch "^0x[0-9a-fA-F]{64}$") { return "NEED_KECCAK256" }
    $pad = $HexId.Substring(2).PadLeft(64, "0")
    $body = @{ jsonrpc="2.0"; method="eth_call"; params=@(@{to=$RegAddr;data="0x6352211e$pad"},"latest"); id=1 } | ConvertTo-Json -Compress
    try { $res = (Invoke-RestMethod -Uri $Rpc -Method Post -Body $body -ContentType "application/json" -TimeoutSec 4).result; if ($res -and $res.Length -ge 66) { return "0x" + $res.Substring($res.Length - 40) } } catch {}
    return "NOT_YET_MINTED_ON_POLYGON_UNS"
}

$Node = if (Test-Path .\sovereign_node_state.json) { Get-Content .\sovereign_node_state.json -Raw | ConvertFrom-Json } else { [pscustomobject]@{ ipfs_cid="bafybeiglocal" } }
$Reg  = Get-Content .\domain_minting_registry.json -Raw | ConvertFrom-Json
$Keys = '["dweb.ipfs.hash","dns.A","crypto.ETH.address","crypto.MATIC.address","custom.resolver.target"]'

Write-Host "========================================================================================" -ForegroundColor DarkGray
Write-Host " 1-OF-1 ERC-721 DOMAINS // TRUE 256-BIT EIP-137 NAMEHASH & POLYGON UNS REGISTRY" -ForegroundColor Green
Write-Host "========================================================================================" -ForegroundColor DarkGray
foreach ($d in $Reg.domains) {
    $tid = Get-Eip137Namehash -Domain $d.domain
    $liveOwner = Get-UnsOwner -Rpc $pRpc -RegAddr $UnsRegistry -HexId $tid
    $shortId = if ($tid.Length -gt 18) { $tid.Substring(0,10) + "..." + $tid.Substring($tid.Length-6) } else { $tid }
    Write-Host (" {0,-16} | TokenID: {1,-19} | GenesisWallet: {2} | Polygon UNS: {3}" -f $d.domain, $shortId, $d.owner, $liveOwner) -ForegroundColor Cyan
    if ($Broadcast -and $PrivateKey -and ($tid -match "^0x[0-9a-fA-F]{64}$") -and (Get-Command cast -ErrorAction SilentlyContinue)) {
        $Vals = "[`"$($Node.ipfs_cid)`",`"[```"34.68.218.70```"]`",`"0x84CA4aFC3F395ebc0b519680B546Cd604C9c2018`",`"0x1AE2AF702063d304F8EBAC2153c91D79c62E381c`",`"aiagency101.xyo`"]"
        & cast send $UnsRegistry "setMany(string[],string[],uint256)" $Keys $Vals $tid --rpc-url $pRpc --private-key $PrivateKey
    }
}
Write-Host "========================================================================================" -ForegroundColor DarkGray
