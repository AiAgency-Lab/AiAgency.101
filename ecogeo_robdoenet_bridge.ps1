#Requires -Version 5.1
param([string]$EcoGeoEndpoint = "https://robdoenet.com", [switch]$PushRemote)
$ErrorActionPreference = "Stop"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$BaseDir = (Get-Location).Path
function Read-JsonSafe([string]$Name) { $p = Join-Path $BaseDir $Name; if (Test-Path $p) { return (Get-Content $p -Raw | ConvertFrom-Json) }; return $null }
$Truth = Read-JsonSafe "portfolio_truth_seal.json"
$Mv72  = Read-JsonSafe "multiverse_72day_state.json"
$Xyo   = Read-JsonSafe "xyo_bound_witness.json"
$Seal  = Read-JsonSafe "btree_root_seal.json"
$Reg   = Read-JsonSafe "domain_minting_registry.json"

$EcoGeoPayload = [pscustomobject]@{
    schema = "com.robdoenet.ecogeo.v1"
    system = "RobdoeNet.com EcoGeo Sovereign Telemetry Bridge"
    timestamp_aedt = (Get-Date).ToString("o")
    anchor_geo = [pscustomobject]@{
        type = "Feature"
        geometry = [pscustomobject]@{ type = "Point"; coordinates = @(151.0990, -33.7047, 0.0) }
        properties = [pscustomobject]@{ region = "Hornsby NSW, Australia"; resolver = "aiagency101.xyo"; hub = "RobdoeNet.com"; mirror_ip = "34.68.218.70" }
    }
    spatial_mesh = @(
        @{ id="node_robdoenet_com"; domain="robdoenet.com"; coord="0,0,0"; role="ecogeo_hub" },
        @{ id="node_robdoe_com";    domain="robdoe.com";    coord="0,0,0"; role="identity" },
        @{ id="node_robertdoe_pw";  domain="robertdoe.pw";  coord="0,1,0"; role="sovereign" },
        @{ id="node_aiagency101_pw";domain="aiagency101.pw";coord="1,0,0"; role="agency" },
        @{ id="node_aiagency101_xyo";domain="aiagency101.xyo";coord="1,1,0"; role="xyo_witness" }
    )
    custody_wallets = @{ primary = "0x84CA4aFC3F395ebc0b519680B546Cd604C9c2018"; secondary = "0xabf4e0A237E4632b1740fdBe118162aA33b4F5aD"; lite_signer = "0x1AE2AF702063d304F8EBAC2153c91D79c62E381c" }
    cryptographic_anchors = @{
        btree_root_hash = if ($Seal) { $Seal.btree_root_hash } else { "PENDING" }
        xyo_witness_hash = if ($Xyo) { $Xyo.witness_hash } else { "PENDING" }
        portfolio_truth_sha256 = if ($Truth) { $Truth.reconciliation_sha256 } else { "PENDING" }
        multiverse_root = if ($Mv72) { $Mv72.multiverse_root } else { "PENDING" }
    }
    telemetry_metrics = @{
        net_nav_usd = if ($Truth) { $Truth.net_portfolio_usd } else { 0 }
        btc_concentration_pct = if ($Truth) { $Truth.btc_concentration_pct } else { 0 }
        epoch_72_day = if ($Mv72) { $Mv72.epoch_72.Day } else { 0 }
    }
}

$OutFile = Join-Path $BaseDir "robdoenet_ecogeo_payload.json"
$JsonBody = $EcoGeoPayload | ConvertTo-Json -Depth 6
[IO.File]::WriteAllText($OutFile, $JsonBody, (New-Object Text.UTF8Encoding($false)))

$PushStatus = "LOCAL_PACKAGE_READY (Use -PushRemote to transmit)"
if ($PushRemote) {
    try {
        $resp = Invoke-RestMethod -Uri $EcoGeoEndpoint -Method Post -Body $JsonBody -ContentType "application/json" -TimeoutSec 4
        $PushStatus = "SYNCED_TO_ROBDOENET_COM"
    } catch {
        $PushStatus = "OFFLINE_QUEUED_LOCALLY ($($_.Exception.Message))"
    }
}

Write-Host "================================================================================" -ForegroundColor DarkGray
Write-Host " ROBDOENET.COM // ECOGEO SPATIAL & SOVEREIGN ORACLE BRIDGE" -ForegroundColor Green
Write-Host "  EcoGeo Hub     : RobdoeNet.com -> Resolves to aiagency101.xyo" -ForegroundColor Cyan
Write-Host "  Geo Anchor     : 151.0990 E, -33.7047 S (Hornsby NSW / Mesh 0,0,0 -> 1,1,0)" -ForegroundColor White
Write-Host "  B-Tree Root    : $($EcoGeoPayload.cryptographic_anchors.btree_root_hash)" -ForegroundColor Yellow
Write-Host "  Portfolio NAV  : `$$($EcoGeoPayload.telemetry_metrics.net_nav_usd) USD" -ForegroundColor White
Write-Host "  Sync Status    : $PushStatus" -ForegroundColor Magenta
Write-Host "  Local Artifact : $OutFile" -ForegroundColor DarkCyan
Write-Host "================================================================================" -ForegroundColor DarkGray
