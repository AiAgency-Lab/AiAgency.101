Set-Location "C:\bitcoin-erc721"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$SydneyTime = [System.TimeZoneInfo]::ConvertTimeBySystemTimeZoneId([DateTimeOffset]::UtcNow, "AUS Eastern Standard Time").ToString("yyyy-MM-dd HH:mm:ss zzz")
$RpcUrl     = "http://127.0.0.1:31337"
$Wallets    = @(
    "0x84CA4aFC3F395ebc0b519680B546Cd604C9c2018",
    "0xabf4e0A237E4632b1740fdBe118162aA33b4F5aD",
    "0x1AE2AF702063d304F8EBAC2153c91D79c62E381c"
)

Write-Host "`n=======================================================================" -ForegroundColor Cyan
Write-Host " SOVEREIGN MONOLITH SYSTEM HEALTH HUD | $SydneyTime" -ForegroundColor Cyan
Write-Host "=======================================================================" -ForegroundColor Cyan

$AnvilOnline = [bool](Get-NetTCPConnection -LocalPort 31337 -State Listen -ErrorAction SilentlyContinue)
$HudOnline   = [bool](Get-NetTCPConnection -LocalPort 8888 -State Listen -ErrorAction SilentlyContinue)
$BlockNum    = if ($AnvilOnline) { (& cast block-number --rpc-url $RpcUrl 2>$null).Trim() } else { "OFFLINE" }

Write-Host "`n[1] LIVE SERVICES & ENDPOINTS" -ForegroundColor Yellow
Write-Host ("  ├─ Anvil EVM Node (31337) : {0} (Block #{1})" -f $(if ($AnvilOnline) { "ONLINE" } else { "OFFLINE" }), $BlockNum) -ForegroundColor $(if ($AnvilOnline) { "Green" } else { "Red" })
Write-Host ("  └─ Web HUD Server (8888)  : {0} (http://127.0.0)" -f $(if ($HudOnline) { "ONLINE" } else { "OFFLINE" })) -ForegroundColor $(if ($HudOnline) { "Green" } else { "Red" })

Write-Host "`n[2] WINDOWS SCHEDULED AUTOMATION" -ForegroundColor Yellow
foreach ($TName in @("AnvilSovereignBootLoader", "SovereignWebHudServer", "SovereignContinuumMonolith")) {
    $Task  = Get-ScheduledTask -TaskName $TName -ErrorAction SilentlyContinue
    $State = if ($Task) { $Task.State } else { "MISSING" }
    Write-Host ("  ├─ {0,-28} : {1}" -f $TName, $State) -ForegroundColor $(if ($State -eq "Ready" -or $State -eq "Running") { "Green" } else { "DarkYellow" })
}

Write-Host "`n[3] QUAD-CONTRACT REGISTRY & COMPOUND VAULT" -ForegroundColor Yellow
if (Test-Path ".\DEPLOYED_CONTRACTS.json") {
    $Contracts = Get-Content ".\DEPLOYED_CONTRACTS.json" -Raw | ConvertFrom-Json
    Write-Host "  ├─ SovereignDomainERC721     : $($Contracts.SovereignDomainERC721)" -ForegroundColor Cyan
    Write-Host "  ├─ SovereignCompoundVault    : $($Contracts.SovereignCompoundVault)" -ForegroundColor Cyan
    Write-Host "  ├─ RobdoeNetGeoEco1of1       : $($Contracts.RobdoeNetGeoEco1of1)" -ForegroundColor Cyan
    Write-Host "  └─ SovereignStringTheory1of1 : $($Contracts.SovereignStringTheory1of1)" -ForegroundColor Cyan

    if ($AnvilOnline -and $Contracts.SovereignCompoundVault) {
        $Cycles = (& cast call $Contracts.SovereignCompoundVault "cycleCount()(uint256)" --rpc-url $RpcUrl 2>$null).Trim()
        $Pool   = (& cast call $Contracts.SovereignCompoundVault "principalPool()(uint256)" --rpc-url $RpcUrl 2>$null).Trim()
        Write-Host "     └─ Vault Status           : Cycle #$Cycles | Principal Pool: $Pool wei" -ForegroundColor Green
    }
}

Write-Host "`n[4] AIAGENCY101.XYO & ROBDOENET.COM WALLET BALANCES" -ForegroundColor Yellow
foreach ($W in $Wallets) {
    $Bal = if ($AnvilOnline) { (& cast balance $W --ether --rpc-url $RpcUrl 2>$null).Trim() } else { "N/A" }
    Write-Host "  ├─ $W -> $Bal ETH" -ForegroundColor Green
}

Write-Host "`n[5] SOVEREIGN LEDGER & GIT IMMUTABILITY AUDIT" -ForegroundColor Yellow
$LedgerFile = ".\SOVEREIGN_LEDGER.jsonl"
if (Test-Path $LedgerFile) {
    $Lines    = @(Get-Content $LedgerFile | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    $PrevHash = "0000000000000000000000000000000000000000000000000000000000000000"
    $Valid    = $true
    foreach ($L in $Lines) {
        $Obj = ($L.TrimStart([char]0xFEFF)) | ConvertFrom-Json
        if ($Obj.prev_entry_hash -ne $PrevHash) { $Valid = $false; break }
        $PrevHash = $Obj.entry_hash
    }
    $LatestTag = (& git describe --tags --abbrev=0 2>$null).Trim()
    Write-Host ("  ├─ Ledger Chain Integrity   : {0} ({1} Entries)" -f $(if ($Valid) { "100% VERIFIED INTACT" } else { "BROKEN LINK" }), $Lines.Count) -ForegroundColor $(if ($Valid) { "Green" } else { "Red" })
    Write-Host "  └─ Latest Git Seal Tag      : $LatestTag" -ForegroundColor Cyan
}
Write-Host "`n=======================================================================" -ForegroundColor Cyan
