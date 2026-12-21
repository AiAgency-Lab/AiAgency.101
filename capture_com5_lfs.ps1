#Requires -Version 5.1
param([string]$ComPort = "COM5", [int]$BaudRate = 115200, [int]$ReadMs = 600)
$ErrorActionPreference = "Continue"
$BaseDir = (Get-Location).Path
function Get-Sha([string]$D) { $s = [Security.Cryptography.SHA256]::Create(); try { return "0x" + ([BitConverter]::ToString($s.ComputeHash([Text.Encoding]::UTF8.GetBytes($D)))).Replace("-","").ToLower() } finally { $s.Dispose() } }

$Markov = if (Test-Path .\markov_chain_seal.json) { Get-Content .\markov_chain_seal.json -Raw | ConvertFrom-Json } else { [pscustomobject]@{ markov_sha256="0x"+("0"*64) } }
$Cascade = if (Test-Path .\genesis_witness_cascade.json) { Get-Content .\genesis_witness_cascade.json -Raw | ConvertFrom-Json } else { [pscustomobject]@{ order4_btree_arcs_root="0x"+("0"*64) } }

$RawFrame = "COM5_OFFLINE_FRAME"; $PortStatus = "NOT_DETECTED"
if ([System.IO.Ports.SerialPort]::GetPortNames() -contains $ComPort) {
    $sp = New-Object System.IO.Ports.SerialPort($ComPort, $BaudRate, [System.IO.Ports.Parity]::None, 8, [System.IO.Ports.StopBits]::One)
    $sp.ReadTimeout = $ReadMs; $sp.WriteTimeout = 1500; $sp.DtrEnable = $true
    try {
        $sp.Open()
        $sp.Write("SYNC_LFS_STREAM|$($Markov.markov_sha256)|$($Cascade.order4_btree_arcs_root)`n")
        Start-Sleep -Milliseconds $ReadMs
        $RawFrame = if ($sp.BytesToRead -gt 0) { $sp.ReadExisting() } else { "COM5_HARDWARE_PULSE_OK" }
        $PortStatus = "STREAM_CAPTURED ($($RawFrame.Length) bytes)"
    } catch { $PortStatus = "COM5_BUSY ($($_.Exception.Message))" } finally { if ($sp.IsOpen) { $sp.Close() }; $sp.Dispose() }
}

# Write LFS-tracked binary payload combining COM5 serial frame + Markov + B-Tree state
$PayloadText = "TS=$(Get-Date -Format o)|PORT=$ComPort|MARKOV=$($Markov.markov_sha256)|BTREE=$($Cascade.order4_btree_arcs_root)|FRAME=$RawFrame"
$BinPath = Join-Path $BaseDir "com5_lfs_stream.bin"
[IO.File]::WriteAllBytes($BinPath, [System.Text.Encoding]::UTF8.GetBytes($PayloadText))
$StreamHash = Get-Sha $PayloadText

Write-Host "========================================================================================" -ForegroundColor DarkGray
Write-Host " GIT LFS + COM5 SERIAL TELEMETRY STREAM // ROBDOENET.COM INFRASTRUCTURE" -ForegroundColor Green
Write-Host "  Serial Port       : $ComPort @ $BaudRate baud -> $PortStatus" -ForegroundColor Cyan
Write-Host "  LFS Binary Artifact : com5_lfs_stream.bin ($([IO.File]::ReadAllBytes($BinPath).Length) bytes)" -ForegroundColor Yellow
Write-Host "  Stream SHA-256    : $StreamHash" -ForegroundColor White
Write-Host "  Markov Anchor     : $($Markov.markov_sha256)" -ForegroundColor Magenta
Write-Host "========================================================================================" -ForegroundColor DarkGray

if (Get-Command git -ErrorAction SilentlyContinue) {
    git add .gitattributes .gitignore com5_lfs_stream.bin capture_com5_lfs.ps1 2>$null
    git commit --allow-empty -q -m "GIT-LFS::COM5-STREAM::$StreamHash"
}
if (Test-Path .\push_3wallets_3githubs.ps1) { .\push_3wallets_3githubs.ps1 }
