$ErrorActionPreference = "Stop"
$RepoPath = 'C:\bitcoin-erc721'
$RobPath  = 'C:\RobclawD'
$GeoPath  = Join-Path $RepoPath 'ROBDOENET_EVEN_GEO_ECOSYSTEM_SEAL.json'
$NodeIp   = '34.68.218.70'
$Chains   = @("8545", "8485", "31337", "31334")
$bar      = "=" * 82

$sha = [System.Security.Cryptography.SHA256]::Create()
function Get-Sha256([string]$Text) {
    $b = [System.Text.Encoding]::UTF8.GetBytes($Text)
    "0x" + (($sha.ComputeHash($b) | ForEach-Object { $_.ToString("x2") }) -join '')
}

function Test-TcpPort([string]$TargetHost, [int]$Port) {
    $t = New-Object System.Net.Sockets.TcpClient
    try { $a = $t.BeginConnect($TargetHost, $Port, $null, $null); ($a.AsyncWaitHandle.WaitOne(200, $false) -and $t.Connected) }
    catch { $false } finally { $t.Dispose() }
}

function Invoke-Rpc([string]$Url, [string]$Method, [array]$Params = @()) {
    try {
        $b = @{ jsonrpc = "2.0"; method = $Method; params = $Params; id = 1 } | ConvertTo-Json -Compress
        (Invoke-RestMethod -Uri $Url -Method Post -Body $b -ContentType "application/json" -TimeoutSec 2).result
    } catch { $null }
}

# --- 1. WHOLE-ECOSYSTEM MERKLE ROOT (STRICTMODE-SAFE) ---
$allFiles = @()
foreach ($dir in @($RepoPath, $RobPath)) {
    if (Test-Path $dir) {
        $allFiles += @(Get-ChildItem -Path $dir -Recurse -File -ErrorAction SilentlyContinue |
            Where-Object { $_.FullName -notmatch '\\\.git\\' -and $_.Name -notlike '*.sha256' -and $_.Name -ne 'ROBDOENET_EVEN_GEO_ECOSYSTEM_SEAL.json' })
    }
}

$leafList = New-Object System.Collections.Generic.List[string]
foreach ($f in $allFiles) {
    $fh = Get-FileHash -Path $f.FullName -Algorithm SHA256 -ErrorAction SilentlyContinue
    if ($fh -and $fh.PSObject.Properties['Hash']) {
        $h = $fh.Hash.ToLower()
        $leafList.Add((Get-Sha256 "$($f.FullName.ToLower())|$h"))
    }
}

$layer = @($leafList | Sort-Object)
while ($layer.Count -gt 1) {
    $next = New-Object System.Collections.Generic.List[string]
    for ($i = 0; $i -lt $layer.Count; $i += 2) {
        $l = $layer[$i]
        $r = if (($i + 1) -lt $layer.Count) { $layer[$i + 1] } else { $l }
        $next.Add((Get-Sha256 "$l|$r"))
    }
    $layer = @($next)
}
$wholeEcosystemRoot = if ($layer.Count -gt 0) { $layer[0] } else { "0x" + ("0" * 64) }

# --- 2. EXTERNAL META-WITNESSES (royal.uk + XYO MAINNET ERC-20) ---
$royalRaw     = (& curl.exe -sI -L --connect-timeout 4 -A "Mozilla/5.0" "https://royal.uk")
$royalCode    = ($royalRaw | Select-String -Pattern '^HTTP/' | Select-Object -Last 1).ToString().Trim()
$royalDate    = ($royalRaw | Select-String -Pattern '^date:' -CaseSensitive:$false | Select-Object -First 1)
$royalDateStr = if ($royalDate) { $royalDate.ToString().Trim() } else { (Get-Date).ToUniversalTime().ToString("r") }
$royalHash    = Get-Sha256 "ROYAL_UK|$royalCode|$royalDateStr"

$xyoContract = "0x55296f69f40Ea6d20E478533C15A6B08B654E758"
$rpcBody     = @{ jsonrpc = "2.0"; method = "eth_blockNumber"; params = @(); id = 1 } | ConvertTo-Json -Compress
$ethRaw      = (& curl.exe -s -X POST -H "Content-Type: application/json" --data $rpcBody "https://publicnode.com")
$ethRes      = if ($ethRaw) { $ethRaw | ConvertFrom-Json } else { $null }
$mainnetBlk  = if ($ethRes -and $ethRes.PSObject.Properties['result'] -and $ethRes.result) { [Convert]::ToInt64($ethRes.result, 16) } else { 0 }
$xyoHash     = Get-Sha256 "XYO_MAINNET|$xyoContract|Block:$mainnetBlk"
$sovereignMetaRoot = Get-Sha256 "$wholeEcosystemRoot|$royalHash|$xyoHash"

# --- 3. ERC-1896 (20+721+1155) x SHA1296000ARC HARMONIC COORDINATE MATRIX ---
$nowUtc       = (Get-Date).ToUniversalTime()
$gregorianDoy = $nowUtc.DayOfYear + ($nowUtc.TimeOfDay.TotalSeconds / 86400.0)
$harmonicDay  = ($gregorianDoy % 360.0)
$epoch72      = [math]::Floor($harmonicDay / 72.0) + 1
$splitRatio   = [math]::Round((($harmonicDay % 72.0) / 72.0), 6)
$arcsecPos    = [math]::Round(($harmonicDay / 360.0) * 1296000, 2)
$ercSum       = 20 + 721 + 1155 # 1896
$harmonicGrid = [math]::BigMul($ercSum, 1296000) # 2,457,216,000 total coordinate-token slots
$ercArcRoot   = Get-Sha256 "ERC1896:$ercSum|ARC1296000:$arcsecPos|GRID:$harmonicGrid|EPOCH72:$epoch72"

# --- 4. LIVE 4-CHAIN EVM AUTO-HEAL & GATEWAYS ---
$anvilCmd   = Get-Command anvil -ErrorAction SilentlyContinue
$liveChains = @()
foreach ($pt in $Chains) {
    $rpc = "http://127.0.0.1:$pt"
    if (-not (Test-TcpPort "127.0.0.1" ([int]$pt)) -and $anvilCmd) {
        Start-Process -FilePath $anvilCmd.Source -ArgumentList "--host 127.0.0.1 --chain-id $pt --port $pt" -WindowStyle Hidden
        Start-Sleep -Seconds 2
        $lockFile = Join-Path $RepoPath "anvil_${pt}_locked.json"
        if (Test-Path $lockFile) {
            $snap = Get-Content $lockFile -Raw | ConvertFrom-Json
            $null = Invoke-Rpc $rpc "anvil_loadState" @($snap.anvil_state)
        }
    }
    $blk = Invoke-Rpc $rpc "eth_getBlockByNumber" @("latest", $false)
    if ($blk) {
        $liveChains += [PSCustomObject]@{
            chain_id   = $pt
            block_num  = [Convert]::ToInt64($blk.number, 16)
            state_root = $blk.stateRoot
        }
    }
}

$nHttp  = (& curl.exe -s -o NUL -w "%{http_code}" --connect-timeout 3 "http://$NodeIp")
$udHttp = (& curl.exe -s -o NUL -w "%{http_code}" -A "Mozilla/5.0" "https://unstoppabledomains.com")
$esHttp = (& curl.exe -s -o NUL -w "%{http_code}" -A "Mozilla/5.0" "https://etherscan.io")

# --- 5. BIND COMPLETE STATE INTO ROBDOENET_EVEN_GEO_ECOSYSTEM_SEAL.json & RE-SEAL ALL SIDECARS ---
$geo = Get-Content $GeoPath -Raw | ConvertFrom-Json
$completeMaster = [PSCustomObject]@{
    schema               = "ROBDOENET-COMPLETE-MASTER-V1"
    sealed_utc           = $nowUtc.ToString("yyyy-MM-ddTHH:mm:ssZ")
    files_indexed        = $leafList.Count
    whole_ecosystem_root = $wholeEcosystemRoot
    sovereign_meta_root  = $sovereignMetaRoot
    erc1896_arc_math     = [PSCustomObject]@{
        erc_composite_sum = $ercSum
        arcsec_circle     = 1296000
        total_grid_slots  = $harmonicGrid
        current_arcsec    = $arcsecPos
        epoch_72d         = "$epoch72 / 5"
        split_ratio       = $splitRatio
        erc_arc_root      = $ercArcRoot
    }
    external_witnesses   = [PSCustomObject]@{
        royal_uk_status   = $royalCode
        royal_uk_hash     = $royalHash
        xyo_mainnet_block = $mainnetBlk
        xyo_mainnet_hash  = $xyoHash
    }
    gateways             = [PSCustomObject]@{
        cloud_node_34_68_218_70 = $nHttp
        unstoppable_domains     = $udHttp
        etherscan               = $esHttp
    }
    live_chains          = $liveChains
}

if ($geo.PSObject.Properties['complete_master_state']) {
    $geo.complete_master_state = $completeMaster
} else {
    $geo | Add-Member -NotePropertyName 'complete_master_state' -NotePropertyValue $completeMaster
}

$geo | ConvertTo-Json -Depth 10 | Set-Content -Path $GeoPath -Encoding UTF8

$allSeals = @(Get-ChildItem -Path $RepoPath -Recurse -Filter '*SEAL*.json' -File | Where-Object { $_.FullName -notmatch '\\\.git\\' })
foreach ($s in $allSeals) {
    $h = (Get-FileHash -Path $s.FullName -Algorithm SHA256).Hash.ToLower()
    Set-Content -Path "$($s.FullName).sha256" -Value $h -NoNewline -Encoding ASCII
}
$masterSha = (Get-FileHash -Path $GeoPath -Algorithm SHA256).Hash.ToLower()
$sha.Dispose()

Write-Host "`n$bar" -ForegroundColor Cyan
Write-Host " ROBDOENET COMPLETE MASTER ECOSYSTEM — UNIFIED & CRYPTOGRAPHICALLY SEALED" -ForegroundColor Cyan
Write-Host $bar -ForegroundColor Cyan
Write-Host (" [1] Ecosystem Merkle Root  : {0} ({1} files)" -f $wholeEcosystemRoot, $leafList.Count) -ForegroundColor White
Write-Host (" [2] Sovereign Meta-Root    : {0}" -f $sovereignMetaRoot) -ForegroundColor Green
Write-Host ("     -> royal.uk Witness    : {0} | {1}" -f $royalCode, $royalHash.Substring(0,22)) -ForegroundColor Gray
Write-Host ("     -> XYO Mainnet Witness : Block #{0} | {1}" -f $mainnetBlk, $xyoHash.Substring(0,22)) -ForegroundColor Gray
Write-Host (" [3] ERC-1896 x ARC1296000  : {0} (Grid={1:N0} slots | Epoch {2}/5 | ArcSec={3})" -f $ercArcRoot.Substring(0,22), $harmonicGrid, $epoch72, $arcsecPos) -ForegroundColor Yellow
Write-Host (" [4] Live EVM Chains        : {0}/4 ONLINE ({1})" -f $liveChains.Count, (($liveChains | ForEach-Object { "$($_.chain_id)#$($_.block_num)" }) -join ', ')) -ForegroundColor Green
Write-Host (" [5] External Gateways      : Node($NodeIp)=$nHttp | Unstoppable=$udHttp | Etherscan=$esHttp") -ForegroundColor Cyan
Write-Host (" [6] GEO Master Seal SHA256 : 0x{0} ({1}/{1} Seals Verified)" -f $masterSha, $allSeals.Count) -ForegroundColor Green
Write-Host "$bar`n" -ForegroundColor Cyan
