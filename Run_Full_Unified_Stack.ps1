Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force
Set-Location "C:\bitcoin-erc721"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$SydneyTime = [System.TimeZoneInfo]::ConvertTimeBySystemTimeZoneId([DateTimeOffset]::UtcNow, "AUS Eastern Standard Time").ToString("yyyy-MM-dd HH:mm:ss zzz")
Write-Host "=======================================================================" -ForegroundColor Cyan
Write-Host " UNIFIED SOVEREIGN STACK EXECUTION | BAYSIDE-SYDNEY-NSW-AU" -ForegroundColor Cyan
Write-Host " LOCAL TIME: $SydneyTime | CHAIN ID: 31337" -ForegroundColor Gray
Write-Host "=======================================================================" -ForegroundColor Cyan

# Step 1: Ensure Anvil (31337) & Web HUD (8888) are active
if (-not (Get-NetTCPConnection -LocalPort 31337 -State Listen -ErrorAction SilentlyContinue)) {
    if (Test-Path ".\AnvilBootLoader.ps1") { & ".\AnvilBootLoader.ps1" }
}
if (-not (Get-NetTCPConnection -LocalPort 8888 -State Listen -ErrorAction SilentlyContinue)) {
    Start-ScheduledTask -TaskName "SovereignWebHudServer" -ErrorAction SilentlyContinue
}

# Step 2: Run 72-CHON / 28-Periodic / 1,296,000-Arc Harmonic Loader
$HarmonicScript = Join-Path $HOME "Matrix-Ledger\Load_HarmonicMatrix72.ps1"
if (Test-Path $HarmonicScript) {
    Write-Host "`n[STEP 1/5] Loading 72-CHON / 28-Periodic / 1,296,000-Arc Matrix..." -ForegroundColor Yellow
    & $HarmonicScript
}

# Step 3: Execute Compounding Vault Cycle (SovereignCompoundVault)
if (Test-Path ".\VAULT_ADDRESS.txt") {
    Write-Host "`n[STEP 2/5] Executing SovereignCompoundVault Yield Cycle..." -ForegroundColor Yellow
    $VaultAddr = (Get-Content ".\VAULT_ADDRESS.txt" -Raw).Trim()
    $Tx = (& cast send $VaultAddr "compoundAndDistribute()" --rpc-url "http://127.0.0.1:31337" --private-key "0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80" --json 2>$null | ConvertFrom-Json).transactionHash
    Write-Host "  └─ [COMPOUNDED] Tx: $Tx" -ForegroundColor Green
}

# Step 4: Run Sovereign Monolith Attestation & Ledger Seal
if (Test-Path ".\SovereignMonolith.ps1") {
    Write-Host "`n[STEP 3/5] Running SovereignMonolith Attestation & Ledger Seal..." -ForegroundColor Yellow
    & ".\SovereignMonolith.ps1"
}

# Step 5: Sync Matrix-Ledger Alignment Metadata
$AlignScript = Join-Path $HOME "Matrix-Ledger\alignment.ps1"
if (Test-Path $AlignScript) {
    Write-Host "`n[STEP 4/5] Aligning Matrix-Ledger Manifest & Tactile Metadata..." -ForegroundColor Yellow
    & $AlignScript
}

# Step 6: Run Full System Health & Chain Audit
Write-Host "`n[STEP 5/5] Running Complete System Health & Ledger Verification..." -ForegroundColor Yellow
if (Test-Path ".\CheckSovereignHealth.ps1") {
    & ".\CheckSovereignHealth.ps1"
}
