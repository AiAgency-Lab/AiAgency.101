# ==============================================================================
# ROBDOENET MASTER CAPSTONE ROLLUP: B-TREE + TRI-WITNESS SEAL + DAEMON (PS 5.1)
# ==============================================================================
$ErrorActionPreference = "Stop"

$RepoPath  = 'C:\bitcoin-erc721'
$RobPath   = 'C:\RobclawD'
$GeoPath   = Join-Path $RepoPath 'ROBDOENET_EVEN_GEO_ECOSYSTEM_SEAL.json'
$BTreeOut  = Join-Path $RepoPath 'ROBDOENET_MASTER_BTREE_ROOTHASH_SEAL.json'
$PinOut    = Join-Path $RepoPath 'seal_pin_manifest.json'
$SignerKey = "0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80"

$Chains = @(
    @{ Id = "31337"; Rpc = "http://127.0.0.1:31337" },
    @{ Id = "31334"; Rpc = "http://127.0.0.1:31334" }
)

$sha = [System.Security.Cryptography.SHA256]::Create()

function Get-Sha256Hex([string]$Text) {
    $b = [System.Text.Encoding]::UTF8.GetBytes($Text)
    "0x" + (($sha.ComputeHash($b) | ForEach-Object { $_.ToString("x2") }) -join '')
}

function Get-FastFileSha256([string]$FilePath) {
    $stream = [System.IO.File]::OpenRead($FilePath)
    try {
        return "0x" + (($sha.ComputeHash($stream) | ForEach-Object { $_.ToString("x2") }) -join '')
    } finally {
        $stream.Close()
    }
}

function Invoke-Rpc([string]$Url, [string]$Method, [string]$ParamsJson = "[]") {
    $payload = "{`"jsonrpc`":`"2.0`",`"method`":`"$Method`",`"params`":$ParamsJson,`"id`":1}"
    try {
        return (Invoke-RestMethod -Uri $Url -Method Post -Body $payload -ContentType "application/json" -TimeoutSec 3 -ErrorAction Stop).result
    } catch { return $null }
}

$nowUtc = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")
$entries = New-Object System.Collections.Generic.List[PSObject]

# 1. BIND LIVE CHAIN CONSENSUS ROOTS
$chainAnchors = @()
foreach ($c in $Chains) {
    $blk = Invoke-Rpc -Url $c.Rpc -Method "eth_getBlockByNumber" -Params '["latest",false]'
    if ($blk) {
        $bNum = [Convert]::ToInt64($blk.number, 16)
        $digest = Get-Sha256Hex "CHAIN:$($c.Id)|BLK:$bNum|HASH:$($blk.hash)|STATEROOT:$($blk.stateRoot)"
        $entries.Add([PSCustomObject]@{ Key = "_chain_consensus/chain_$($c.Id)"; Sha256 = $digest })
        $chainAnchors += [PSCustomObject]@{ chain_id = $c.Id; block = $bNum; hash = $blk.hash; state_root = $blk.stateRoot; anchor = $digest }
    }
}

# 2. COLLECT ALL ARTIFACTS ACROSS C:\bitcoin-erc721 & C:\RobclawD
$skipFiles = @('ROBDOENET_MASTER_BTREE_ROOTHASH_SEAL.json', 'ROBDOENET_EVEN_GEO_ECOSYSTEM_SEAL.json', 'seal_pin_manifest.json')
foreach ($dir in @($RepoPath, $RobPath)) {
    if (Test-Path $dir) {
        Get-ChildItem -Path $dir -Recurse -File -ErrorAction SilentlyContinue |
            Where-Object { $_.FullName -notmatch '\\(\.git|out|cache|node_modules)\\' -and $_.Name -notlike '*.sha256' -and ($skipFiles -notcontains $_.Name) } |
            ForEach-Object {
                try {
                    $rel = ($_.FullName -replace '^[A-Za-z]:\\', '') -replace '\\', '/'
                    $entries.Add([PSCustomObject]@{ Key = $rel; Sha256 = (Get-FastFileSha256 $_.FullName) })
                } catch {}
            }
    }
}

# 3. BUILD ORDER t=4 B-TREE (7 KEYS / LEAF, 8 CHILDREN / INTERNAL NODE)
$sorted = @($entries | Sort-Object Key)
$orderT = 4; $maxKeys = 7; $maxChildren = 8
$buckets = New-Object System.Collections.Generic.List[PSObject]

for ($i = 0; $i -lt $sorted.Count; $i += $maxKeys) {
    $end = [math]::Min($i + $maxKeys - 1, $sorted.Count - 1)
    $slice = @($sorted[$i..$end])
    $joined = ($slice | ForEach-Object { "$($_.Key)=$($_.Sha256)" }) -join '|'
    $id = [math]::Floor($i / $maxKeys) + 1
    $buckets.Add([PSCustomObject]@{
        node_id   = $id
        key_count = $slice.Count
        first_key = $slice[0].Key
        last_key  = $slice[-1].Key
        node_hash = (Get-Sha256Hex "BTREE_NODE:$id|$joined")
    })
}

$layer = @($buckets | ForEach-Object { $_.node_hash })
$height = 1
while ($layer.Count -gt 1) {
    $next = New-Object System.Collections.Generic.List[string]
    for ($i = 0; $i -lt $layer.Count; $i += $maxChildren) {
        $end = [math]::Min($i + $maxChildren - 1, $layer.Count - 1)
        $chunk = ($layer[$i..$end]) -join '|'
        $next.Add((Get-Sha256Hex "BTREE_INTERNAL:H$height|$chunk"))
    }
    $layer = @($next); $height++
}

$masterRoot = if ($layer.Count -gt 0) { $layer[0] } else { "0x" + ("0" * 64) }
$sig = if (Get-Command "cast" -ErrorAction SilentlyContinue) { (cast wallet sign --private-key $SignerKey $masterRoot 2>$null).Trim() } else { "UNSIGNED" }

# 4. WRITE MASTER B-TREE SEAL & BIND INTO GEO ECOSYSTEM SEAL
$btreeObj = [ordered]@{
    schema             = "ROBDOENET-MASTER-BTREE-ROOTHASH-V2"
    timestamp_utc      = $nowUtc
    btree_roothash     = $masterRoot
    eip191_signature   = $sig
    order_t            = $orderT
    total_indexed_keys = $sorted.Count
    leaf_bucket_nodes  = $buckets.Count
    tree_height        = $height
    chain_anchors      = $chainAnchors
    nodes              = $buckets
}
$btreeObj | ConvertTo-Json -Depth 6 | Set-Content -Path $BTreeOut -Encoding UTF8

if (Test-Path $GeoPath) {
    $geo = Get-Content $GeoPath -Raw | ConvertFrom-Json
    $ref = [PSCustomObject]@{
        btree_roothash     = $masterRoot
        eip191_signature   = $sig
        order_t            = $orderT
        total_indexed_keys = $sorted.Count
        leaf_bucket_nodes  = $buckets.Count
        tree_height        = $height
        sealed_utc         = $nowUtc
    }
    if ($geo.PSObject.Properties['master_btree_rollup']) { $geo.master_btree_rollup = $ref }
    else { $geo | Add-Member -NotePropertyName 'master_btree_rollup' -NotePropertyValue $ref }
    $geo | ConvertTo-Json -Depth 10 | Set-Content -Path $GeoPath -Encoding UTF8
}

# 5. RE-SEAL ALL *SEAL*.JSON ARTIFACTS & UPDATE PIN MANIFEST
$allSeals = @(Get-ChildItem -Path $RepoPath -Recurse -Filter '*seal*.json' -File -ErrorAction SilentlyContinue | Where-Object { $_.FullName -notmatch '\\\.git\\' -and $_.Name -ne 'seal_pin_manifest.json' })
$pins = @()
foreach ($s in $allSeals) {
    $h = (Get-FileHash -Path $s.FullName -Algorithm SHA256).Hash.ToLower()
    Set-Content -Path "$($s.FullName).sha256" -Value $h -NoNewline -Encoding ASCII
    $pins += [PSCustomObject]@{ artifact = $s.Name; bytes = $s.Length; sha256 = $h; sealed_utc = $nowUtc }
}

$pinManifest = [ordered]@{
    schema        = "ROBDOENET-SEAL-PIN-MANIFEST-V2"
    timestamp_utc = $nowUtc
    total_seals   = $pins.Count
    btree_root    = $masterRoot
    pins          = $pins
}
$pinManifest | ConvertTo-Json -Depth 5 | Set-Content -Path $PinOut -Encoding UTF8
$pinHash = (Get-FileHash -Path $PinOut -Algorithm SHA256).Hash.ToLower()
Set-Content -Path "$PinOut.sha256" -Value $pinHash -NoNewline -Encoding ASCII

# 6. INSTALL PERSISTENT STARTUP BOOT DAEMON
if (Test-Path "$RobPath\Invoke-SovereignCapstoneSync.ps1") {
    $taskName = "RobClawD_Sovereign_Capstone_Daemon"
    $action   = New-ScheduledTaskAction -Execute "powershell.exe" -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$RobPath\Invoke-SovereignCapstoneSync.ps1`"" -WorkingDirectory $RobPath
    $trigger  = New-ScheduledTaskTrigger -AtStartup
    $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1)
    Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger -Settings $settings -Force -ErrorAction SilentlyContinue | Out-Null
}

$sha.Dispose()

Write-Host "`n==================================================================================" -ForegroundColor Cyan
Write-Host " MASTER CAPSTONE ROLLUP & TRI-WITNESS SEAL PINNING COMPLETE" -ForegroundColor Cyan
Write-Host "==================================================================================" -ForegroundColor Cyan
Write-Host ("  Indexed Artifacts  : {0} files + {1} live chains" -f $sorted.Count, $chainAnchors.Count) -ForegroundColor White
Write-Host ("  Master B-Tree Root : {0}" -f $masterRoot) -ForegroundColor Green
Write-Host ("  EIP-191 Signature  : {0}" -f $sig) -ForegroundColor Magenta
Write-Host ("  Pinned Seals Count : {0} artifacts re-sealed & pinned in seal_pin_manifest.json" -f $pins.Count) -ForegroundColor Yellow
Write-Host "==================================================================================`n" -ForegroundColor Cyan
