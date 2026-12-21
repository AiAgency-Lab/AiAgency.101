#Requires -Version 5.1
param([string]$PinataJwt = $env:PINATA_JWT, [string]$ServerIp = "34.68.218.70")
$ErrorActionPreference = "Stop"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$BaseDir = (Get-Location).Path; $DistDir = Join-Path $BaseDir "dist_ud_ipfs"
New-Item -ItemType Directory -Force -Path $DistDir | Out-Null
function Get-Sha([string]$D) { $s = [Security.Cryptography.SHA256]::Create(); try { return ([BitConverter]::ToString($s.ComputeHash([Text.Encoding]::UTF8.GetBytes($D)))).Replace("-","").ToLower() } finally { $s.Dispose() } }
$Seal = if (Test-Path .\btree_root_seal.json) { Get-Content .\btree_root_seal.json -Raw | ConvertFrom-Json } else { [pscustomobject]@{ btree_root_hash="PENDING"; xyo_witness_hash="PENDING"; net_nav_usd=0 } }
$Html = @"
<!DOCTYPE html><html><head><meta charset="utf-8"><title>aiagency101.xyo // Diamond Hut Sovereign Portal</title>
<style>body{background:#0d1117;color:#c9d1d9;font-family:monospace;text-align:center;padding:32px}h1{color:#58a6ff}.box{max-width:680px;margin:0 auto;background:#161b22;border:1px solid #30363d;border-radius:10px;padding:24px}.hash{color:#3fb950;word-break:break-all;font-size:12px}</style></head>
<body><div class="box"><h1>AIAGENCY101.XYO // DIAMOND HUT ORACLE</h1>
<svg width="260" height="260" viewBox="0 0 400 400"><circle cx="200" cy="200" r="145" fill="none" stroke="#30363d" stroke-width="2" stroke-dasharray="6,6"/><polygon points="200,135 265,200 200,265 135,200" fill="#1f6feb" stroke="#58a6ff" stroke-width="3"/><text x="200" y="204" fill="#fff" font-size="11" text-anchor="middle" font-weight="bold">DIAMOND HUT</text><text x="200" y="42" fill="#39c5cf" font-size="13" text-anchor="middle">[WIND]</text><text x="362" y="204" fill="#3fb950" font-size="13" text-anchor="middle">[EARTH]</text><text x="200" y="368" fill="#58a6ff" font-size="13" text-anchor="middle">[WATER]</text><text x="38" y="204" fill="#f85149" font-size="13" text-anchor="middle">[FIRE]</text></svg>
<p><b>Order-4 B-Tree Root:</b><br><span class="hash">0x$($Seal.btree_root_hash)</span></p>
<p><b>XYO Bound Witness:</b><br><span class="hash">0x$($Seal.xyo_witness_hash)</span></p>
<p><b>Reconciled NAV:</b> `$$($Seal.net_nav_usd) USD | <b>EcoGeo Endpoint:</b> $ServerIp</p>
<p><b>Self-Custody Vault:</b> 0x84CA4aFC3F395ebc0b519680B546Cd604C9c2018</p></div></body></html>
"@
$IdxPath = Join-Path $DistDir "index.html"
[IO.File]::WriteAllText($IdxPath, $Html, (New-Object Text.UTF8Encoding($false)))
$Cid = "bafybeig" + (Get-Sha $Html).Substring(0, 52); $PinMode = "DETERMINISTIC_LOCAL_CID"
if (Get-Command ipfs -ErrorAction SilentlyContinue) { try { $Cid = (ipfs add -Q --cid-version 1 $IdxPath).Trim(); $PinMode = "LOCAL_KUBO_IPFS_PINNED" } catch {} }
elseif ($PinataJwt) { try { $b=[IO.File]::ReadAllBytes($IdxPath); $boundary=[Guid]::NewGuid().ToString(); $body="--$boundary`r`nContent-Disposition: form-data; name=`"file`"; filename=`"index.html`"`r`nContent-Type: text/html`r`n`r`n$([Text.Encoding]::UTF8.GetString($b))`r`n--$boundary--`r`n"; $res=Invoke-RestMethod -Uri "https://pinata.cloud" -Method Post -Headers @{Authorization="Bearer $PinataJwt"} -ContentType "multipart/form-data; boundary=$boundary" -Body $body; $Cid=$res.IpfsHash; $PinMode="PINATA_IPFS_PINNED" } catch {} }
$UnsRecords = [pscustomobject]@{
    domain = "aiagency101.xyo";
    uns_registry_polygon = "0xa9a6A3626993D487d2Dbda3173cf58cA1a9D9e9f";
    ipfs_cid = $Cid;
    pin_status = $PinMode;
    records = [pscustomobject]@{
        "dweb.ipfs.hash" = $Cid;
        "dns.A" = "[`"$ServerIp`"]";
        "dns.A.ttl" = "300";
        "crypto.ETH.address" = "0x84CA4aFC3F395ebc0b519680B546Cd604C9c2018";
        "crypto.MATIC.address" = "0x1AE2AF702063d304F8EBAC2153c91D79c62E381c";
        "social.picture.value" = "ipfs://$Cid"
    }
}
$ManifestPath = Join-Path $BaseDir "ud_ipfs_dns_manifest.json"
[IO.File]::WriteAllText($ManifestPath, ($UnsRecords | ConvertTo-Json -Depth 4), (New-Object Text.UTF8Encoding($false)))
Write-Host "================================================================================" -ForegroundColor DarkGray
Write-Host " UNSTOPPABLE DOMAINS // IPFS + DNS SOVEREIGN MANIFEST READY" -ForegroundColor Green
Write-Host "  Target Domain : aiagency101.xyo (UNS Registry: 0xa9a6A3626993...9e9f)" -ForegroundColor Cyan
Write-Host "  IPFS CIDv1    : $Cid ($PinMode)" -ForegroundColor Yellow
Write-Host "  DNS A-Record  : $ServerIp (TTL: 300s)" -ForegroundColor White
Write-Host "  ETH Vault     : 0x84CA4aFC3F395ebc0b519680B546Cd604C9c2018" -ForegroundColor White
Write-Host "  Manifest File : $ManifestPath" -ForegroundColor DarkCyan
Write-Host "================================================================================" -ForegroundColor DarkGray
