$ErrorActionPreference = "Stop"
$BtcRoot      = "C:\bitcoin-erc721"
$RobclawRoot  = "C:\RobclawD"
$SpaceWitness = "C:\SPACE\Witnessing_state_layer"
foreach ($Dir in @($BtcRoot, $RobclawRoot, $SpaceWitness)) {
    if (-not (Test-Path $Dir)) { New-Item -ItemType Directory -Path $Dir -Force | Out-Null }
}

$SealJson     = Join-Path $BtcRoot "ROBCLAWD_AUTONOMOUS_SEAL.json"
$SealSha      = Join-Path $BtcRoot "ROBCLAWD_AUTONOMOUS_SEAL.json.sha256"
$LedgerFile   = Join-Path $RobclawRoot "autonomous_witness_ledger.jsonl"
$EhfLiveFile  = Join-Path $SpaceWitness "ehf_live_state.json"

[string]$SerialPortName = "COM5"
[int]$BaudRate          = 115200
[int]$ClockMHz          = 40
$Seeds                  = @(0.034, 0.052, 0.75, 0.15)
$SatorFlat              = "SATORAREPOTENETOPERAROTAS"

function Get-FileSha256Stream([string]$FilePath) {
    $Sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $Stream = [System.IO.File]::Open($FilePath, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
        try {
            $Hash = $Sha.ComputeHash($Stream)
            return "0x" + ([System.BitConverter]::ToString($Hash) -replace "-", "").ToLowerInvariant()
        } finally { $Stream.Dispose() }
    } finally { $Sha.Dispose() }
}

function Get-TextSha256([string]$Text) {
    $Sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $Hash = $Sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($Text))
        return "0x" + ([System.BitConverter]::ToString($Hash) -replace "-", "").ToLowerInvariant()
    } finally { $Sha.Dispose() }
}

$PrevRoot = "0x9284a348b8e7eb805fe3210453740e870510949744d581835a8b9b9aae4d116d"
if (Test-Path $SealJson) {
    try {
        $LastSeal = Get-Content $SealJson -Raw | ConvertFrom-Json
        if ($null -ne $LastSeal.merkle_root) { $PrevRoot = [string]$LastSeal.merkle_root }
    } catch { }
}

$SerialPort = $null
$SerialTag  = "OFFLINE"
if ([System.IO.Ports.SerialPort]::GetPortNames() -contains $SerialPortName) {
    try {
        $SerialPort = New-Object System.IO.Ports.SerialPort($SerialPortName, $BaudRate, [System.IO.Ports.Parity]::None, 8, [System.IO.Ports.StopBits]::One)
        $SerialPort.DtrEnable = $true; $SerialPort.RtsEnable = $true; $SerialPort.WriteTimeout = 50
        $SerialPort.Open()
        $SerialTag = "COM5@115200"
    } catch { $SerialPort = $null; $SerialTag = "COM5_BUSY" }
}

# Track baseline timestamps of watched artifacts
$FileTimes = @{}
function Scan-WorkspaceChanges {
    $Changed = New-Object System.Collections.Generic.List[string]
    $Targets = @($BtcRoot, $RobclawRoot, $SpaceWitness)
    foreach ($Root in $Targets) {
        $Files = Get-ChildItem -Path $Root -File -ErrorAction SilentlyContinue | Where-Object {
            $_.Extension -notin @(".sha256", ".sig", ".tmp") -and $_.Name -notlike "ROBCLAWD_AUTONOMOUS_SEAL*"
        }
        foreach ($F in $Files) {
            $Key = $F.FullName
            $Ticks = $F.LastWriteTimeUtc.Ticks
            if (-not $FileTimes.ContainsKey($Key)) {
                $FileTimes[$Key] = $Ticks
            } elseif ($FileTimes[$Key] -ne $Ticks) {
                $FileTimes[$Key] = $Ticks
                $Changed.Add($F.FullName)
            }
        }
    }
    return $Changed
}

# Prime initial baseline without triggering false drift on startup
Scan-WorkspaceChanges | Out-Null
[int]$SealSeq = 0
[double]$CumulativeYield = 9.16259581
$Dollar = [char]36

Clear-Host
Write-Host "================================================================================" -ForegroundColor Cyan
Write-Host (" ROBCLAWD // ZERO-INPUT AUTONOMOUS PATTERN & BFT WITNESS DAEMON [" + $ClockMHz + "MHz | " + $SerialTag + "]") -ForegroundColor White
Write-Host " WATCHING : C:\bitcoin-erc721 | C:\RobclawD | C:\SPACE\Witnessing_state_layer" -ForegroundColor Green
Write-Host (" GENESIS  : " + $PrevRoot) -ForegroundColor DarkGray
Write-Host " STATUS   : LISTENING FOR PATTERNS (NO INPUT REQUIRED) [CTRL+C TO HALT]" -ForegroundColor Yellow
Write-Host "================================================================================`n" -ForegroundColor Cyan

try {
    while ($true) {
        $Events = Scan-WorkspaceChanges
        if ($Events.Count -gt 0) {
            $SealSeq++
            $PrimaryFile = $Events[0]
            $LeafName    = [System.IO.Path]::GetFileName($PrimaryFile)
            $PatternType = if ($LeafName -like "*.sol" -or $LeafName -like "*.vy") { "SMART_CONTRACT_MUTATION" } elseif ($LeafName -like "*ehf*") { "EHF_HARMONIC_SYNC" } else { "DATA_ARTIFACT_DRIFT" }

            Write-Host ("[DETECT] Pattern: " + $PatternType + " (" + $Events.Count + " events) -> " + $LeafName) -ForegroundColor Yellow

            $ArtifactHash = Get-FileSha256Stream $PrimaryFile
            $EhfContext   = "STANDALONE_40MHz"
            if (Test-Path $EhfLiveFile) {
                try {
                    $EhfObj = Get-Content $EhfLiveFile -Raw -Encoding UTF8 -Encoding UTF8 | ConvertFrom-Json
                    $EhfContext = "EHF:" + $EhfObj.readiness_level + "|XYO:" + $EhfObj.xyo_bound_witness
                } catch { }
            }

            [int]$Sator625Idx = ($SealSeq * 40) % 625
            [string]$SatorGlyph = $SatorFlat.Substring(($Sator625Idx % 25), 1)
            [double]$StepYield = [Math]::Round(($Seeds[$SealSeq % $Seeds.Count] * 1.6180339) + ($Events.Count * 0.034), 8)
            $CumulativeYield = [Math]::Round($CumulativeYield + $StepYield, 8)

            $Timestamp = [DateTime]::UtcNow.ToString("o")
            $NewRoot   = Get-TextSha256 ("$SealSeq|$Timestamp|$PatternType|$LeafName|$ArtifactHash|$EhfContext|S625:$Sator625Idx|$PrevRoot")

            $SealPayload = [ordered]@{
                seal_sequence    = $SealSeq
                timestamp        = $Timestamp
                clock_mhz        = $ClockMHz
                pattern          = $PatternType
                event_count      = $Events.Count
                primary_artifact = $LeafName
                artifact_sha256  = $ArtifactHash
                sator_625_index  = $Sator625Idx
                sator_glyph      = $SatorGlyph
                ehf_witness_link = $EhfContext
                cumulative_yield = $CumulativeYield
                prev_root        = $PrevRoot
                merkle_root      = $NewRoot
            }

            $JsonOut = $SealPayload | ConvertTo-Json -Depth 4
            [System.IO.File]::WriteAllText($SealJson, $JsonOut)
            [System.IO.File]::WriteAllText($SealSha, ($NewRoot + "  ROBCLAWD_AUTONOMOUS_SEAL.json`r`n"))
            [System.IO.File]::AppendAllText($LedgerFile, ($SealPayload | ConvertTo-Json -Compress) + [Environment]::NewLine)

            if ($null -ne $SerialPort -and $SerialPort.IsOpen) {
                try { $SerialPort.Write("${Dollar}SEAL,$SealSeq,$PatternType,$LeafName,$NewRoot,$CumulativeYield*`r`n") } catch { }
            }

            # Safe Local Git Witness Commit & Tag (Skips remote push if origin is absent)
            if (Test-Path (Join-Path $BtcRoot ".git")) {
                try {
                    Push-Location $BtcRoot
                    & git add ROBCLAWD_AUTONOMOUS_SEAL.json ROBCLAWD_AUTONOMOUS_SEAL.json.sha256 2>$null
                    & git commit -m "witness(seal-#$SealSeq): $PatternType -> $LeafName [$($NewRoot.Substring(0,12))]" --quiet 2>$null
                    & git tag -f "robclawd-seal-$SealSeq" 2>$null
                    $Remotes = & git remote 2>$null
                    if ($Remotes -contains "origin") {
                        & git push origin HEAD --follow-tags --quiet 2>$null
                    }
                } catch { } finally { Pop-Location }
            }

            Write-Host ("[SEALED] #" + $SealSeq + " | Root: " + $NewRoot + " | Yield: " + $CumulativeYield) -ForegroundColor Green
            $PrevRoot = $NewRoot
        }
        Start-Sleep -Milliseconds 250
    }
}
finally {
    if ($null -ne $SerialPort) {
        if ($SerialPort.IsOpen) { $SerialPort.Close() }
        $SerialPort.Dispose()
    }
    Write-Host "`n[HALT] Autonomous Pattern Daemon stopped cleanly. Session preserved." -ForegroundColor Cyan
}