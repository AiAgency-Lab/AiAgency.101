# ==============================================================================
# ROBDOENET SELF-SUFFICIENT ECOSYSTEM ENGINE (BOOT + FUND + LOCK + AUTO-START)
# ==============================================================================
$ErrorActionPreference = "SilentlyContinue"
$WorkDir = (Get-Location).Path

$Chains = @(
    @{ Id = "31337"; Port = 31337; Rpc = "http://127.0.0.1:31337"; LockFile = "$WorkDir\anvil_31337_locked.json" },
    @{ Id = "31334"; Port = 31334; Rpc = "http://127.0.0.1:31334"; LockFile = "$WorkDir\anvil_31334_locked.json" }
)

$PoolMap = @{
    "31337" = @(
        "0x68cAd734a0ff70C35bEB2B6D76aB329B82BE8A30",
        "0x848DEfD2C16C90562D0BDFc0b41492455b9a178c",
        "0xCf7Ed3AccA5a467e9e704C703E8D87F634fB0Fc9",
        "0xDc64a140Aa3E981100a9becA4E685f962f0cF6C9",
        "0x5FC8d32690cc91D4c39d9d3abcBD16989F875707",
        "0x0165878A594ca255338adfa4d48449f69242Eb8F",
        "0xa513E6E4b8f2a923D98304ec87F64353C4D5C853",
        "0x2279B7A0a67DB372996a5FaB50D91eAA73d2eBe6"
    )
    "31334" = @(
        "0xB7f8BC63BbcaD18155201308C8f3540b07f84F5e",
        "0xA51c1fc2f0D1a1b8494Ed1FE312d7C3a78Ed91C0",
        "0x0DCd1Bf9A1b36cE34237eEaFef220932846BCD82",
        "0x9A676e781A523b5d0C0e43731313A708CB607508",
        "0x0B306BF915C4d645ff596e518fAf3F9669b97016",
        "0x959922bE3CAee4b8Cd9a407cc3ac1C251C2007B1"
    )
}

$Treasury  = "0x84CA4aFC3F395ebc0b519680B546Cd604C9c2018"
$AmountHex = "0x1b1ae4d6e2ef500000" # 500 ETH in Wei

function Invoke-Rpc {
    param([string]$Url, [string]$Method, [string[]]$Params = @())
    $pStr = if ($Params.Count -gt 0) { ($Params | ForEach-Object { "`"$_`"" }) -join "," } else { "" }
    $body = "{`"jsonrpc`":`"2.0`",`"method`":`"$Method`",`"params`":[$pStr],`"id`":1}"
    try {
        return (Invoke-RestMethod -Uri $Url -Method Post -Body $body -ContentType "application/json" -TimeoutSec 5).result
    } catch { return $null }
}

# 1. Ensure both Anvil nodes are running
Write-Host "`n=== [1/4] VERIFYING & BOOTING ANVIL NODES ===" -ForegroundColor Cyan
foreach ($c in $Chains) {
    $blk = Invoke-Rpc -Url $c.Rpc -Method "eth_blockNumber"
    if (-not $blk) {
        Start-Process -FilePath "anvil" -ArgumentList "--chain-id $($c.Id) --port $($c.Port)" -WindowStyle Minimized
        Start-Sleep -Seconds 2
        Write-Host "  [STARTED] Anvil Chain $($c.Id) on $($c.Rpc)" -ForegroundColor Green
    } else {
        Write-Host "  [ONLINE]  Anvil Chain $($c.Id) already active at $($c.Rpc)" -ForegroundColor Gray
    }
}

# 2. Hydrate from Locked Snapshot OR Self-Fund All Pools & Treasury (500 ETH each)
Write-Host "`n=== [2/4] HYDRATING & SELF-FUNDING ALL 14 POOLS + TREASURY ===" -ForegroundColor Cyan
foreach ($c in $Chains) {
    $cid = $c.Id
    $rpc = $c.Rpc

    # Check if Treasury already has 500 ETH; if not, restore snapshot or fund directly
    $tBalHex = Invoke-Rpc -Url $rpc -Method "eth_getBalance" -Params @($Treasury, "latest")
    if ($tBalHex -eq "0x0" -or -not $tBalHex) {
        if (Test-Path $c.LockFile) {
            $snap = Get-Content $c.LockFile -Raw | ConvertFrom-Json
            if ($snap.anvil_state) {
                Invoke-Rpc -Url $rpc -Method "anvil_loadState" -Params @($snap.anvil_state) | Out-Null
                Write-Host "  [RESTORED] Loaded locked state snapshot for Chain $cid" -ForegroundColor Green
            }
        }
    }

    # Guarantee every pool + treasury holds 500.0000 ETH
    $targets = @($Treasury) + $PoolMap[$cid]
    foreach ($addr in $targets) {
        Invoke-Rpc -Url $rpc -Method "anvil_setBalance" -Params @($addr, $AmountHex) | Out-Null
    }
    Invoke-Rpc -Url $rpc -Method "evm_mine" | Out-Null
    Write-Host "  [FUNDED]   Chain $cid -> Treasury + $($PoolMap[$cid].Count) Sovereign Pools locked at 500.0000 ETH each" -ForegroundColor Green
}

# 3. Re-Lock Permanent State Snapshots to Disk (+R Read-Only)
Write-Host "`n=== [3/4] SEALING PERMANENT STATE SNAPSHOTS TO DISK ===" -ForegroundColor Cyan
foreach ($c in $Chains) {
    if (Test-Path $c.LockFile) { Set-ItemProperty -Path $c.LockFile -Name IsReadOnly -Value $false }
    $dump = Invoke-Rpc -Url $c.Rpc -Method "anvil_dumpState"
    $blkBody = '{"jsonrpc":"2.0","method":"eth_getBlockByNumber","params":["latest",false],"id":1}'
    $blkObj  = (Invoke-RestMethod -Uri $c.Rpc -Method Post -Body $blkBody -ContentType "application/json").result

    $snapObj = [PSCustomObject]@{
        chain_id    = $c.Id
        locked_utc  = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")
        block_num   = [Convert]::ToInt64($blkObj.number, 16)
        block_hash  = $blkObj.hash
        state_root  = $blkObj.stateRoot
        anvil_state = $dump
    }
    $snapObj | ConvertTo-Json -Depth 4 | Set-Content -Path $c.LockFile -Encoding UTF8
    Set-ItemProperty -Path $c.LockFile -Name IsReadOnly -Value $true
    Write-Host "  [SEALED] Chain $($c.Id) -> $($c.LockFile) (StateRoot: $($blkObj.stateRoot))" -ForegroundColor Yellow
}

# 4. Register Windows Startup Task so Ecosystem Self-Boots on Login
Write-Host "`n=== [4/4] REGISTERING WINDOWS AUTO-BOOT TASK ===" -ForegroundColor Cyan
$TaskName = "RobDoeNet_Sovereign_Ecosystem_AutoBoot"
$Action   = New-ScheduledTaskAction -Execute "powershell.exe" -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$WorkDir\make_self_sufficient.ps1`"" -WorkingDirectory $WorkDir
$Trigger  = New-ScheduledTaskTrigger -AtLogOn
$Settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable

Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false -ErrorAction SilentlyContinue
Register-ScheduledTask -TaskName $TaskName -Action $Action -Trigger $Trigger -Settings $Settings -Force | Out-Null
Write-Host "  [REGISTERED] Scheduled Task '$TaskName' -> Auto-boots & funds Chains 31337 & 31334 on login`n" -ForegroundColor Green
