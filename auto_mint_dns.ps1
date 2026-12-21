#Requires -Version 5.1
param(
    [string]$NewDomain = "",
    [string]$OwnerWallet = "0x84CA4aFC3F395ebc0b519680B546Cd604C9c2018",
    [string]$Erc721Contract = "",
    [switch]$Broadcast
)
$ErrorActionPreference = "Stop"
$BaseDir = (Get-Location).Path
$RegPath = Join-Path $BaseDir "domain_minting_registry.json"
$pRpc = "https://polygon-bor-rpc" + [char]46 + "publicnode" + [char]46 + "com"
function Get-Sha([string]$D) { $s = [Security.Cryptography.SHA256]::Create(); try { return ([BitConverter]::ToString($s.ComputeHash([Text.Encoding]::UTF8.GetBytes($D)))).Replace("-","").ToLower() } finally { $s.Dispose() } }

if (-not (Test-Path $RegPath)) { Write-Error "domain_minting_registry.json not found." }
$Reg = Get-Content $RegPath -Raw | ConvertFrom-Json

if ($NewDomain) {
    $Clean = $NewDomain.Trim().ToLower()
    $Exists = $Reg.domains | Where-Object { $_.domain -eq $Clean }
    if (-not $Exists) {
        $Entry = [pscustomobject]@{ domain=$Clean; kind="DNS"; auto_mint=$true; resolves_to="aiagency101.xyo"; owner=$OwnerWallet; coord="0,0,0" }
        $Reg.domains = @($Reg.domains) + $Entry
        [IO.File]::WriteAllText($RegPath, ($Reg | ConvertTo-Json -Depth 5), (New-Object Text.UTF8Encoding($false)))
        Write-Host "[DNS AUTO-MINT ADDED] $Clean -> Resolves to aiagency101.xyo (Owner: $OwnerWallet)" -ForegroundColor Green
    } else {
        Write-Host "[DNS EXISTS] $Clean is already registered and resolving to aiagency101.xyo" -ForegroundColor Cyan
    }
}

$Seal = if (Test-Path .\btree_root_seal.json) { Get-Content .\btree_root_seal.json -Raw | ConvertFrom-Json } else { [pscustomobject]@{ btree_root="0x"+("0"*64) } }
$Node = if (Test-Path .\sovereign_node_state.json) { Get-Content .\sovereign_node_state.json -Raw | ConvertFrom-Json } else { [pscustomobject]@{ ipfs_cid="bafybeiglocal" } }

Write-Host "========================================================================================" -ForegroundColor DarkGray
Write-Host " AUTOMATIC DNS & WEB3 1-OF-1 MINT QUEUE // RESOLVER: AIAGENCY101.XYO" -ForegroundColor Cyan
Write-Host "========================================================================================" -ForegroundColor DarkGray
foreach ($d in $Reg.domains) {
    $tid = "0x" + (Get-Sha "ERC721-1OF1::$($d.domain)").Substring(0, 16)
    $uri = "ipfs://$($Node.ipfs_cid)/$($d.domain).json"
    Write-Host (" {0,-18} | Kind: {1,-4} | TokenID: {2} | ResolvesTo: {3} | Owner: {4}" -f $d.domain, $d.kind, $tid, $d.resolves_to, $d.owner) -ForegroundColor White
    if ($Broadcast -and $Erc721Contract -and $env:ORACLE_SIGNER_KEY -and (Get-Command cast -ErrorAction SilentlyContinue)) {
        & cast send $Erc721Contract "mintDomain1of1(address,uint256,string,string,bytes32,string,string)" $d.owner $tid $d.domain "151.0990,-33.7047" $Seal.btree_root $Node.ipfs_cid $uri --rpc-url $pRpc --private-key $env:ORACLE_SIGNER_KEY
    }
}
Write-Host "========================================================================================" -ForegroundColor DarkGray
if (Get-Command git -ErrorAction SilentlyContinue) { git add domain_minting_registry.json foundry.toml auto_mint_dns.ps1 2>$null; git commit --allow-empty -q -m "DNS-AUTOMINT::QUEUE-SYNCED" }
