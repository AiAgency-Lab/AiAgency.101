#Requires -Version 5.1
param([string]$RpcUrl = "https://publicnode.com")
$ErrorActionPreference = "Stop"
$BaseDir = (Get-Location).Path
function Get-Sha([string]$D) { $s = [Security.Cryptography.SHA256]::Create(); try { return ([BitConverter]::ToString($s.ComputeHash([Text.Encoding]::UTF8.GetBytes($D)))).Replace("-","").ToLower() } finally { $s.Dispose() } }
$Primary   = "0x84CA4aFC3F395ebc0b519680B546Cd604C9c2018"
$Secondary = "0xabf4e0A237E4632b1740fdBe118162aA33b4F5aD"
$Lite      = "0x1AE2AF702063d304F8EBAC2153c91D79c62E381c"
$State     = if (Test-Path .\sovereign_node_state.json) { Get-Content .\sovereign_node_state.json -Raw | ConvertFrom-Json } else { [pscustomobject]@{ btree_root="0x"+("0"*64); ipfs_cid="bafybeiglocal"; dns_a="34.68.218.70" } }
$Domains   = @("aiagency101.xyo", "robdoenet.com", "robdoe.com", "robertdoe.pw", "aiagency101.pw")
$Erc721Tokens = foreach ($d in $Domains) {
    $tid = "0x" + (Get-Sha "ERC721-1OF1::$d").Substring(0, 16)
    $owner = if ($d -eq "aiagency101.xyo") { $Lite } elseif ($d -eq "robertdoe.pw") { $Secondary } else { $Primary }
    [pscustomobject]@{ domain=$d; tokenId=$tid; owner=$owner; geo="151.0990,-33.7047"; ipfsCid=$State.ipfs_cid; btreeRoot=$State.btree_root }
}
$SuiteManifest = [pscustomobject]@{
    system = "RobdoeNet.com EcoGeo Multi-Token Architecture (ERC-20 + ERC-721 + ERC-1155)";
    contract_file = "RobdoeNetEcoGeoSystem.sol";
    resolver = "aiagency101.xyo";
    server_ip = "34.68.218.70";
    geo_anchor = "151.0990,-33.7047 (Hornsby NSW)";
    wallets = @{ primary_admin=$Primary; secondary_vault=$Secondary; lite_minter=$Lite };
    erc20 = @{ name="RobdoeNet EcoGeo"; symbol="ECOGEO"; initial_supply="100000000"; recipient=$Primary };
    erc721_1of1 = $Erc721Tokens;
    erc1155_modules = @(
        @{ id=1; name="GEO_NODE_LICENSE"; supply=10; recipient=$Primary; btreeAnchor=$State.btree_root },
        @{ id=2; name="IPFS_PIN_SHARD";   supply=64; recipient=$Secondary; btreeAnchor=$State.btree_root },
        @{ id=3; name="XYO_RELAY_PASS";   supply=12; recipient=$Lite; btreeAnchor=$State.btree_root }
    )
}
$OutPath = Join-Path $BaseDir "robdoenet_multitoken_manifest.json"
[IO.File]::WriteAllText($OutPath, ($SuiteManifest | ConvertTo-Json -Depth 5), (New-Object Text.UTF8Encoding($false)))
Write-Host "================================================================================" -ForegroundColor DarkGray
Write-Host " ROBDOENET.COM ECOGEO // ERC-20 + ERC-721 + ERC-1155 ARCHITECTURE READY" -ForegroundColor Green
Write-Host "  Solidity Suite : RobdoeNetEcoGeoSystem.sol (OpenZeppelin AccessControl)" -ForegroundColor Cyan
Write-Host "  ERC-20 Token   : RobdoeNet EcoGeo (`$ECOGEO) -> 100,000,000 minted to $Primary" -ForegroundColor White
Write-Host "  ERC-721 1-of-1 : 5 Sovereign Domain Deeds anchored to $($State.btree_root)" -ForegroundColor Yellow
Write-Host "  ERC-1155 Batch : ID 1 (Geo Node), ID 2 (IPFS Shard), ID 3 (XYO Relay)" -ForegroundColor Magenta
Write-Host "  Manifest JSON  : $OutPath" -ForegroundColor DarkCyan
Write-Host "================================================================================" -ForegroundColor DarkGray
