# ==============================================================================
# SOVEREIGN GEO-ECOSYSTEM: FULL TELEMETRY, STORAGE DUMP & RELAY (PowerShell 5.1)
# ==============================================================================
$ErrorActionPreference = "SilentlyContinue"

$Manifests = @{
    "31337" = @{ File = ".\deployment_chain_31337.json"; Rpc = "http://127.0.0.1:31337" }
    "31334" = @{ File = ".\deployment_chain_31334.json"; Rpc = "http://127.0.0.1:31334" }
}

# ------------------------------------------------------------------------------
# 1. SYNC MANIFEST RPC URLS TO ACTIVE PORTS (:31337 & :31334)
# ------------------------------------------------------------------------------
Write-Host "`n=== [1/4] SYNCING MANIFEST ENDPOINTS ===" -ForegroundColor Cyan
foreach ($cid in $Manifests.Keys) {
    $file = $Manifests[$cid].File
    $rpc  = $Manifests[$cid].Rpc
    if (Test-Path $file) {
        $obj = Get-Content $file -Raw | ConvertFrom-Json
        if ($obj.rpc_url -ne $rpc) {
            $obj.rpc_url = $rpc
            $obj | ConvertTo-Json -Depth 5 | Set-Content $file -Encoding UTF8
            Write-Host "  [UPDATED] $file -> $rpc" -ForegroundColor Green
        } else {
            Write-Host "  [OK]      $file already synced to $rpc" -ForegroundColor Gray
        }
    }
}

# ------------------------------------------------------------------------------
# 2. BYTECODE SELECTOR DISCOVERY (EXTRACT CALLABLE FUNCTIONS)
# ------------------------------------------------------------------------------
Write-Host "`n=== [2/4] EXTRACTING LIVE CONTRACT SELECTORS ===" -ForegroundColor Cyan
foreach ($cid in $Manifests.Keys) {
    $rpc  = $Manifests[$cid].Rpc
    $json = Get-Content $Manifests[$cid].File -Raw | ConvertFrom-Json
    Write-Host "`n--- Chain $cid ($rpc) ---" -ForegroundColor Yellow

    $json.contracts.PSObject.Properties | ForEach-Object {
        $name = $_.Name
        $addr = $_.Value
        $code = cast code $addr --rpc-url $rpc
        $sels = cast selectors $code
        Write-Host "  [$name] ($addr)" -ForegroundColor White
        if ($sels) {
            $sels | ForEach-Object { Write-Host "    -> $_" -ForegroundColor Green }
        } else {
            Write-Host "    -> Fallback / Custom Dispatcher Bytecode (2079B)" -ForegroundColor DarkGray
        }
    }
}

# ------------------------------------------------------------------------------
# 3. RAW STORAGE SLOT DUMP (SLOTS 0..5 - ROOTS, OWNERS & STATE)
# ------------------------------------------------------------------------------
Write-Host "`n=== [3/4] DUMPING ON-CHAIN STORAGE SLOTS (0..5) ===" -ForegroundColor Cyan
foreach ($cid in $Manifests.Keys) {
    $rpc  = $Manifests[$cid].Rpc
    $json = Get-Content $Manifests[$cid].File -Raw | ConvertFrom-Json
    Write-Host "`n--- Chain $cid Storage State ---" -ForegroundColor Yellow

    $json.contracts.PSObject.Properties | ForEach-Object {
        $name = $_.Name
        $addr = $_.Value
        Write-Host "  [$name] ($addr)" -ForegroundColor White
        for ($slot = 0; $slot -le 5; $slot++) {
            $val = cast storage $addr $slot --rpc-url $rpc
            if ($val -and $val -ne "0x0000000000000000000000000000000000000000000000000000000000000000") {
                Write-Host ("    Slot {0}: {1}" -f $slot, $val) -ForegroundColor Green
            }
        }
    }
}

# ------------------------------------------------------------------------------
# 4. LIVE CROSS-CHAIN WATCHER & RELAY MONITOR (31337 <-> 31334)
# ------------------------------------------------------------------------------
Write-Host "`n=== [4/4] STARTING CROSS-CHAIN EVENT & BLOCK RELAY WATCHER ===" -ForegroundColor Cyan
Write-Host "Listening for new blocks & contract logs across 31337 & 31334 (Press Ctrl+C to stop)...`n" -ForegroundColor Gray

$lastBlock31337 = [int](cast block-number --rpc-url "http://127.0.0.1:31337")
$lastBlock31334 = [int](cast block-number --rpc-url "http://127.0.0.1:31334")

while ($true) {
    $curr31337 = [int](cast block-number --rpc-url "http://127.0.0.1:31337")
    $curr31334 = [int](cast block-number --rpc-url "http://127.0.0.1:31334")

    if ($curr31337 -gt $lastBlock31337) {
        $ts = Get-Date -Format "HH:mm:ss"
        Write-Host "[$ts] [CHAIN 31337] New Block #$curr31337 detected -> Checking contract logs..." -ForegroundColor Green
        $logs = cast logs --from-block ($lastBlock31337 + 1) --to-block $curr31337 --rpc-url "http://127.0.0.1:31337"
        if ($logs) { Write-Host $logs -ForegroundColor Yellow }
        $lastBlock31337 = $curr31337
    }

    if ($curr31334 -gt $lastBlock31334) {
        $ts = Get-Date -Format "HH:mm:ss"
        Write-Host "[$ts] [CHAIN 31334] New Block #$curr31334 detected -> Checking contract logs..." -ForegroundColor Cyan
        $logs = cast logs --from-block ($lastBlock31334 + 1) --to-block $curr31334 --rpc-url "http://127.0.0.1:31334"
        if ($logs) { Write-Host $logs -ForegroundColor Yellow }
        $lastBlock31334 = $curr31334
    }

    Start-Sleep -Seconds 2
}
