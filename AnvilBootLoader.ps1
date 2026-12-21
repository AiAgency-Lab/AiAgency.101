$WorkingDir   = "C:\bitcoin-erc721"
$SnapshotFile = Join-Path $WorkingDir "ANVIL_CHAIN_STATE.hex"
$RpcUrl       = "http://127.0.0.1:31337"

# Check if Anvil is already listening on 31337
$Listening = Get-NetTCPConnection -LocalPort 31337 -State Listen -ErrorAction SilentlyContinue
if (-not $Listening) {
    Start-Process -FilePath "anvil" -ArgumentList "--port 31337 --host 127.0.0.1" -WindowStyle Hidden
    Start-Sleep -Seconds 3
}

# Reload saved blockchain state if snapshot exists
if (Test-Path -Path $SnapshotFile) {
    $StateHex = (Get-Content -Path $SnapshotFile -Raw).Trim()
    if (-not [string]::IsNullOrWhiteSpace($StateHex)) {
        $LoadBody = @{
            jsonrpc = "2.0"
            id      = 1
            method  = "anvil_loadState"
            params  = @($StateHex)
        } | ConvertTo-Json -Compress
        Invoke-RestMethod -Uri $RpcUrl -Method Post -Body $LoadBody -ContentType "application/json" -TimeoutSec 5 | Out-Null
    }
}
