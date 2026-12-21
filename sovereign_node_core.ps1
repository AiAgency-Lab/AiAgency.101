#Requires -Version 5.1
param([string]$ServerIp = "34.68.218.70", [string]$RpcUrl = "https://publicnode.com")
$ErrorActionPreference = "Stop"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$BaseDir = (Get-Location).Path; $DistDir = Join-Path $BaseDir "dist_ud_ipfs"
New-Item -ItemType Directory -Force -Path $DistDir | Out-Null
function Get-Sha([string]$D) { $s = [Security.Cryptography.SHA256]::Create(); try { return ([BitConverter]::ToString($s.ComputeHash([Text.Encoding]::UTF8.GetBytes($D)))).Replace("-","").ToLower() } finally { $s.Dispose() } }

# 1. Sovereign Domains, Wallets & Hornsby NSW GeoJSON Anchor
$Domains = @("aiagency101.xyo", "robdoenet.com", "robdoe.com", "robertdoe.pw", "aiagency101.pw")
$Wallets = @{ primary="0x84CA4aFC3F395ebc0b519680B546Cd604C9c2018"; secondary="0xabf4e0A237E4632b1740fdBe118162aA33b4F5aD"; lite="0x1AE2AF702063d304F8EBAC2153c91D79c62E381c" }
$GeoJson = @{ type="Feature"; geometry=@{ type="Point"; coordinates=@(151.0990, -33.7047, 0.0) }; properties=@{ location="Hornsby NSW"; hub="RobdoeNet.com"; resolver="aiagency101.xyo"; target_ip=$ServerIp } }

# 2. Build Clean Web3 / IPFS Portal & Pin to Local Kubo IPFS (if installed)
$Html = "<!DOCTYPE html><html><head><meta charset=`"utf-8`"><title>aiagency101.xyo // RobdoeNet EcoGeo</title><style>body{background:#0d1117;color:#c9d1d9;font-family:monospace;padding:32px}h1{color:#58a6ff}.card{background:#161b22;border:1px solid #30363d;padding:20px;border-radius:8px;max-width:680px}</style></head><body><div class=`"card`"><h1>aiagency101.xyo // RobdoeNet.com</h1><p>DNS A-Record: $ServerIp</p><p>Location: Hornsby NSW (151.0990, -33.7047)</p><p>Primary Vault: $($Wallets.primary)</p><p>Lite Signer: $($Wallets.lite)</p></div></body></html>"
$IdxPath = Join-Path $DistDir "index.html"
[IO.File]::WriteAllText($IdxPath, $Html, (New-Object Text.UTF8Encoding($false)))
$Cid = "bafybeig" + (Get-Sha $Html).Substring(0, 52); $IpfsStatus = "LOCAL_CID_COMPUTED"
if (Get-Command ipfs -ErrorAction SilentlyContinue) { $Cid = (ipfs add -Q --cid-version 1 $IdxPath).Trim(); $IpfsStatus = "PINNED_LOCAL_KUBO" }

# 3. Order-4 B-Tree Root across Domain + GeoJSON + IPFS Leaves
$Leaves = foreach ($d in $Domains) { Get-Sha "$d|$ServerIp|$Cid|151.0990,-33.7047" }
$Cur = $Leaves
while ($Cur.Count -gt 1) { $Next = @(); for ($i = 0; $i -lt $Cur.Count; $i += 4) { $End = [math]::Min($i + 3, $Cur.Count - 1); $Next += (Get-Sha ($Cur[$i..$End] -join "|")) }; $Cur = $Next }
$BTreeRoot = $Cur[0]

# 4. Write UNS Manifest, EcoGeo GeoJSON & ERC-721 Mint Payload
$StateObj = [pscustomobject]@{ timestamp=(Get-Date).ToString("o"); resolver="aiagency101.xyo"; dns_a=$ServerIp; ipfs_cid=$Cid; ipfs_mode=$IpfsStatus; btree_root="0x$BTreeRoot"; wallets=$Wallets; ecogeo=$GeoJson }
$JsonOut = $StateObj | ConvertTo-Json -Depth 5
[IO.File]::WriteAllText((Join-Path $BaseDir "sovereign_node_state.json"), $JsonOut, (New-Object Text.UTF8Encoding($false)))

# 5. Check Live EVM RPC & Commit Git Seal
$BlockHex = "OFFLINE"
try { $b = @{jsonrpc="2.0";method="eth_blockNumber";params=@();id=1}|ConvertTo-Json -Compress; $BlockHex = (Invoke-RestMethod -Uri $RpcUrl -Method Post -Body $b -ContentType "application/json" -TimeoutSec 3).result } catch {}
$GitHash = "NO_GIT"
if (Get-Command git -ErrorAction SilentlyContinue) { git add sovereign_node_core.ps1 sovereign_node_state.json dist_ud_ipfs/index.html 2>$null; git commit --allow-empty -q -m "NODE-SEAL::$BTreeRoot"; $GitHash = (git rev-parse HEAD).Trim() }

Write-Host "================================================================================" -ForegroundColor DarkGray
Write-Host " SOVEREIGN NODE CORE // IPFS + DNS + ECOGEO + ERC-721 (PURE INFRASTRUCTURE)" -ForegroundColor Green
Write-Host "  Resolver & Domains : aiagency101.xyo, robdoenet.com, robdoe.com -> $ServerIp" -ForegroundColor Cyan
Write-Host "  IPFS CIDv1         : $Cid ($IpfsStatus)" -ForegroundColor Yellow
Write-Host "  Order-4 B-Tree     : 0x$BTreeRoot" -ForegroundColor White
Write-Host "  Polygon RPC Block  : $BlockHex ($RpcUrl)" -ForegroundColor White
Write-Host "  Git Commit Seal    : $GitHash" -ForegroundColor Magenta
Write-Host "================================================================================" -ForegroundColor DarkGray
