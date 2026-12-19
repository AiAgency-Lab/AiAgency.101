$ErrorActionPreference = "Stop"
$BaseDir = if ($PSScriptRoot) { $PSScriptRoot } else { (Get-Location).Path }

Get-Process -Name "anvil" -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Sleep -Seconds 1

foreach ($pt in @("8545", "8485", "31337", "31334")) {
    Start-Process -FilePath "anvil" -ArgumentList "--host 127.0.0.1 --chain-id $pt --port $pt" -WindowStyle Hidden
}
Start-Sleep -Seconds 2

foreach ($pt in @("8545", "8485", "31337", "31334")) {
    $rpc  = "http://127.0.0.1:$pt"
    $file = Join-Path $BaseDir "anvil_${pt}_locked.json"
    $data = Get-Content $file -Raw | ConvertFrom-Json

    $loadBody = @{ jsonrpc = "2.0"; method = "anvil_loadState"; params = @($data.anvil_state); id = 1 } | ConvertTo-Json -Compress
    $null = Invoke-RestMethod -Uri $rpc -Method Post -Body $loadBody -ContentType "application/json"

    $chkBody = '{"jsonrpc":"2.0","method":"eth_getBlockByNumber","params":["latest",false],"id":2}'
    $liveBlk = (Invoke-RestMethod -Uri $rpc -Method Post -Body $chkBody -ContentType "application/json").result
    $match   = ($liveBlk.stateRoot -ieq $data.state_root)

    Write-Host ("[RESTORED] Chain {0,-5} -> StateRoot {1} | Match={2}" -f $pt, $liveBlk.stateRoot, $match) -ForegroundColor $(if ($match) { "Green" } else { "Yellow" })
}
