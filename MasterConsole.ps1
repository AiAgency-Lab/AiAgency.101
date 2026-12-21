Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force
Set-Location "C:\bitcoin-erc721"

$RpcUrl    = "http://127.0.0.1:31337"
$PrivKey   = "0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80"
$VaultAddr = if (Test-Path ".\VAULT_ADDRESS.txt") { (Get-Content ".\VAULT_ADDRESS.txt" -Raw).Trim() } else { "" }

while ($true) {
    Write-Host "`n=======================================================================" -ForegroundColor Cyan
    Write-Host " ROBDOENET & AIAGENCY101.XYO // UNIFIED MASTER CONSOLE (PS 5.1)" -ForegroundColor Cyan
    Write-Host "=======================================================================" -ForegroundColor Cyan
    Write-Host " [1] Execute FULL UNIFIED PIPELINE (All Modules + Compound + Seal)" -ForegroundColor Magenta
    Write-Host " [2] System Health, Quad-Contracts & Ledger Audit (CheckSovereignHealth)" -ForegroundColor Green
    Write-Host " [3] Trigger Compound & Distribute Yield Cycle (SovereignCompoundVault)" -ForegroundColor Green
    Write-Host " [4] Load 72-CHON / 28-Periodic / 1,296,000-Arc Matrix" -ForegroundColor Cyan
    Write-Host " [5] Launch RobdoeNet ATL v5.0.0 HONC & Hyper-V Cockpit HUD" -ForegroundColor Cyan
    Write-Host " [6] Run XYO.2 Interactive Token & Multiplier Engine" -ForegroundColor Yellow
    Write-Host " [7] Run Audio Transceiver Engine (7 Rings x 3 Slots)" -ForegroundColor Yellow
    Write-Host " [8] Open Live Browser Web HUD (http://127.0.0)" -ForegroundColor White
    Write-Host " [9] Freeze / Reload Anvil Chain State Snapshot (ANVIL_CHAIN_STATE.hex)" -ForegroundColor Gray
    Write-Host " [Q] Exit Master Console" -ForegroundColor DarkGray
    Write-Host "=======================================================================" -ForegroundColor Cyan

    $Choice = (Read-Host "Select Module").Trim().ToUpper()
    switch ($Choice) {
        "1" { & ".\Run_Full_Unified_Stack.ps1" }
        "2" { if (Test-Path ".\CheckSovereignHealth.ps1") { & ".\CheckSovereignHealth.ps1" } }
        "3" {
            if ($VaultAddr) {
                $Tx = (& cast send $VaultAddr "compoundAndDistribute()" --rpc-url $RpcUrl --private-key $PrivKey --json | ConvertFrom-Json).transactionHash
                Write-Host "[COMPOUNDED] Tx: $Tx" -ForegroundColor Green
                & ".\CheckSovereignHealth.ps1"
            }
        }
        "4" {
            $HPath = Join-Path $HOME "Matrix-Ledger\Load_HarmonicMatrix72.ps1"
            if (Test-Path $HPath) { & $HPath }
        }
        "5" {
            $CPath = Join-Path $HOME "RobdoeNet_Cockpit.ps1"
            if (Test-Path $CPath) { & $CPath }
        }
        "6" {
            if (Test-Path ".\Xyo2TokenEngine.ps1") { & ".\Xyo2TokenEngine.ps1" }
            else { Write-Host "Save Xyo2TokenEngine.ps1 in C:\bitcoin-erc721 to launch from menu." -ForegroundColor DarkYellow }
        }
        "7" {
            if (Test-Path ".\RadioEngine.ps1") { & ".\RadioEngine.ps1" }
            else { Write-Host "Save RadioEngine.ps1 in C:\bitcoin-erc721 to launch from menu." -ForegroundColor DarkYellow }
        }
        "8" { Start-Process "http://127.0.0" }
        "9" {
            $Sub = (Read-Host "Type [F] to Freeze snapshot or [R] to Reload into Anvil").Trim().ToUpper()
            if ($Sub -eq "F") {
                $DumpRes = Invoke-RestMethod -Uri $RpcUrl -Method Post -Body '{"jsonrpc":"2.0","id":1,"method":"anvil_dumpState","params":[]}' -ContentType "application/json"
                if (Test-Path ".\ANVIL_CHAIN_STATE.hex") { Set-ItemProperty ".\ANVIL_CHAIN_STATE.hex" -Name IsReadOnly -Value $false }
                $DumpRes.result | Out-File ".\ANVIL_CHAIN_STATE.hex" -Encoding ascii -Force
                Set-ItemProperty ".\ANVIL_CHAIN_STATE.hex" -Name IsReadOnly -Value $true
                Write-Host "[FROZEN] Snapshot saved to ANVIL_CHAIN_STATE.hex" -ForegroundColor Green
            } elseif ($Sub -eq "R" -and (Test-Path ".\ANVIL_CHAIN_STATE.hex")) {
                $Hex = (Get-Content ".\ANVIL_CHAIN_STATE.hex" -Raw).Trim()
                $Body = @{ jsonrpc = "2.0"; id = 1; method = "anvil_loadState"; params = @($Hex) } | ConvertTo-Json -Compress
                Invoke-RestMethod -Uri $RpcUrl -Method Post -Body $Body -ContentType "application/json" | Out-Null
                Write-Host "[RESTORED] Frozen state loaded into Anvil 31337." -ForegroundColor Green
            }
        }
        "Q" { return }
        default { Write-Host "Invalid selection." -ForegroundColor DarkYellow }
    }
}
