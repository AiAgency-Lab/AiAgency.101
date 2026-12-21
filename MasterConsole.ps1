Set-Location "C:\bitcoin-erc721"
$RpcUrl    = "http://127.0.0.1:31337"
$PrivKey   = "0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80"
$VaultAddr = if (Test-Path ".\VAULT_ADDRESS.txt") { (Get-Content ".\VAULT_ADDRESS.txt" -Raw).Trim() } else { "" }

while ($true) {
    Write-Host "`n=======================================================================" -ForegroundColor Cyan
    Write-Host " SOVEREIGN MONOLITH MASTER CONSOLE | BAYSIDE-SYDNEY-NSW-AU (PS 5.1)" -ForegroundColor Cyan
    Write-Host "=======================================================================" -ForegroundColor Cyan
    Write-Host " [1] Run Full System Health & Ledger Audit (CheckSovereignHealth.ps1)" -ForegroundColor Green
    Write-Host " [2] Execute Compound & Distribute Yield Cycle (SovereignCompoundVault)" -ForegroundColor Green
    Write-Host " [3] Mint Attestation & Seal Ledger Entry (SovereignMonolith.ps1)" -ForegroundColor Green
    Write-Host " [4] Open Live Browser Web HUD (http://127.0.0)" -ForegroundColor Cyan
    Write-Host " [5] Freeze Anvil Chain State Snapshot (ANVIL_CHAIN_STATE.hex)" -ForegroundColor Yellow
    Write-Host " [6] Reload Frozen Snapshot into Anvil (anvil_loadState)" -ForegroundColor Yellow
    Write-Host " [Q] Exit Console" -ForegroundColor Gray
    Write-Host "=======================================================================" -ForegroundColor Cyan

    $Choice = Read-Host "Select Action"
    switch ($Choice.ToUpper()) {
        "1" { & ".\CheckSovereignHealth.ps1" }
        "2" {
            if ($VaultAddr) {
                $Tx = (& cast send $VaultAddr "compoundAndDistribute()" --rpc-url $RpcUrl --private-key $PrivKey --json | ConvertFrom-Json).transactionHash
                Write-Host "[COMPOUNDED] Tx: $Tx" -ForegroundColor Green
                & ".\CheckSovereignHealth.ps1"
            } else { Write-Host "[ERROR] VAULT_ADDRESS.txt not found." -ForegroundColor Red }
        }
        "3" { & ".\SovereignMonolith.ps1" }
        "4" { Start-Process "http://127.0.0" }
        "5" {
            $DumpRes = Invoke-RestMethod -Uri $RpcUrl -Method Post -Body '{"jsonrpc":"2.0","id":1,"method":"anvil_dumpState","params":[]}' -ContentType "application/json"
            if (Test-Path ".\ANVIL_CHAIN_STATE.hex") { Set-ItemProperty ".\ANVIL_CHAIN_STATE.hex" -Name IsReadOnly -Value $false }
            $DumpRes.result | Out-File ".\ANVIL_CHAIN_STATE.hex" -Encoding ascii -Force
            Set-ItemProperty ".\ANVIL_CHAIN_STATE.hex" -Name IsReadOnly -Value $true
            Write-Host "[FROZEN] Chain state saved to ANVIL_CHAIN_STATE.hex" -ForegroundColor Green
        }
        "6" {
            if (Test-Path ".\ANVIL_CHAIN_STATE.hex") {
                $Hex = (Get-Content ".\ANVIL_CHAIN_STATE.hex" -Raw).Trim()
                $Body = @{ jsonrpc = "2.0"; id = 1; method = "anvil_loadState"; params = @($Hex) } | ConvertTo-Json -Compress
                Invoke-RestMethod -Uri $RpcUrl -Method Post -Body $Body -ContentType "application/json" | Out-Null
                Write-Host "[RESTORED] Frozen state loaded into Anvil 31337." -ForegroundColor Green
            } else { Write-Host "[ERROR] ANVIL_CHAIN_STATE.hex not found." -ForegroundColor Red }
        }
        "Q" { break }
        default { Write-Host "Invalid selection." -ForegroundColor DarkYellow }
    }
    if ($Choice.ToUpper() -eq "Q") { break }
}
