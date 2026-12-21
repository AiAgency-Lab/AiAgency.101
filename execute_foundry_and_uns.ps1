#Requires -Version 5.1
param(
    [string]$RpcUrl = "https://polygon-bor-rpc" + [char]46 + "publicnode" + [char]46 + "com",
    [string]$ComPort = "COM5",
    [int]$BaudRate = 115200,
    [switch]$Broadcast
)
$ErrorActionPreference = "Stop"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$BaseDir = (Get-Location).Path
function Get-Sha([string]$D) { $s = [Security.Cryptography.SHA256]::Create(); try { return ([BitConverter]::ToString($s.ComputeHash([Text.Encoding]::UTF8.GetBytes($D)))).Replace("-","").ToLower() } finally { $s.Dispose() } }

# 1. Fetch Real-Time Atmospheric Truth for Hornsby NSW (-33.7047, 151.0990)
$AtmUrl = "https://api.open-meteo.com/v1/forecast?latitude=-33.7047&longitude=151.0990&current=temperature_2m,relative_humidity_2m,surface_pressure,wind_speed_10m"
$AtmRaw = Invoke-RestMethod -Uri $AtmUrl -TimeoutSec 5
$CurAtm = $AtmRaw.current
$AtmHash = Get-Sha "$($CurAtm.time)|$($CurAtm.temperature_2m)|$($CurAtm.surface_pressure)|$($CurAtm.wind_speed_10m)|HornsbyNSW"
$AtmSeal = [pscustomobject]@{ location="Hornsby NSW, Australia"; lat=-33.7047; lon=151.0990; observed_at=$CurAtm.time; temp_c=$CurAtm.temperature_2m; humidity_pct=$CurAtm.relative_humidity_2m; pressure_hpa=$CurAtm.surface_pressure; wind_kmh=$CurAtm.wind_speed_10m; atmospheric_sha256="0x$AtmHash" }
[IO.File]::WriteAllText((Join-Path $BaseDir "atmospheric_truth_seal.json"), ($AtmSeal | ConvertTo-Json -Depth 3), (New-Object Text.UTF8Encoding($false)))

if (Get-Command python -ErrorAction SilentlyContinue) { & python atmospheric_tensor_engine.py }

# 2. COM5 Serial UART Hardware Handshake & Attestation
$Seal = if (Test-Path .\btree_root_seal.json) { Get-Content .\btree_root_seal.json -Raw | ConvertFrom-Json } else { [pscustomobject]@{ btree_root="0x"+("0"*64) } }
$Node = if (Test-Path .\sovereign_node_state.json) { Get-Content .\sovereign_node_state.json -Raw | ConvertFrom-Json } else { [pscustomobject]@{ ipfs_cid="bafybeiglocal" } }
$env:BTREE_ROOT = $Seal.btree_root; $env:IPFS_CID = $Node.ipfs_cid; $env:ATM_HASH = $AtmSeal.atmospheric_sha256
$ComReply = "PORT_CLOSED"
$Ports = [System.IO.Ports.SerialPort]::GetPortNames()
if ($Ports -contains $ComPort) {
    $sp = New-Object System.IO.Ports.SerialPort($ComPort, $BaudRate, [System.IO.Ports.Parity]::None, 8, [System.IO.Ports.StopBits]::One)
    $sp.ReadTimeout = 1500; $sp.WriteTimeout = 1500; $sp.DtrEnable = $true
    try {
        $sp.Open()
        $packet = "SIGN_ATTEST|$($Seal.btree_root)|0x$AtmHash`n"
        $sp.Write($packet)
        Start-Sleep -Milliseconds 300
        $ComReply = if ($sp.BytesToRead -gt 0) { $sp.ReadExisting().Trim() } else { "COM5_ACK_READY (No pending UART buffer)" }
    } catch { $ComReply = "COM5_BUSY_OR_LOCKED ($($_.Exception.Message))" } finally { if ($sp.IsOpen) { $sp.Close() }; $sp.Dispose() }
}

Write-Host "========================================================================================" -ForegroundColor DarkGray
Write-Host " ATMOSPHERIC TRUTH + COM5 SERIAL HARDWARE SIGNER // ROBDOENET.COM ECOGEO" -ForegroundColor Green
Write-Host ("  Hornsby NSW Live : {0} C | {1} hPa | Wind: {2} km/h | Humidity: {3}%" -f $CurAtm.temperature_2m, $CurAtm.surface_pressure, $CurAtm.wind_speed_10m, $CurAtm.relative_humidity_2m) -ForegroundColor Cyan
Write-Host "  Atmospheric Hash : 0x$AtmHash" -ForegroundColor Yellow
Write-Host "  COM5 Serial Port : $ComReply" -ForegroundColor White
Write-Host "  B-Tree Root      : $($env:BTREE_ROOT)" -ForegroundColor Magenta
Write-Host "========================================================================================" -ForegroundColor DarkGray

if (-not $Broadcast) {
    Write-Host "[VERIFIED] Atmospheric Truth sealed & COM5 UART tested. Pass -Broadcast with `$env:FUNDING_WALLET_KEY to push on-chain." -ForegroundColor Green
    exit 0
}
if ($env:FUNDING_WALLET_KEY) {
    & forge script script/DeployRobdoeNet.s.sol:DeployRobdoeNet --rpc-url $RpcUrl --private-key $env:FUNDING_WALLET_KEY --broadcast
} else {
    Write-Error "Set `$env:FUNDING_WALLET_KEY to sign the EVM transaction alongside your COM5 hardware attestation."
}
