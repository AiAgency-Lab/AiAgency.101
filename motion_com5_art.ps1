param(
    [string]$PortName = 'COM5',
    [int]$BaudRate = 115200,
    [int]$Frames = 30,
    [int]$DelayMs = 120
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$ESC = [char]27

function Get-Utf8Sha256Hex {
    param([string]$Text)
    $sha256 = [System.Security.Cryptography.SHA256]::Create()
    try {
        $bytes = [System.Text.Encoding]::UTF8.GetBytes($Text)
        $hashBytes = $sha256.ComputeHash($bytes)
        ([System.BitConverter]::ToString($hashBytes) -replace '-', '').ToLowerInvariant()
    } finally {
        $sha256.Dispose()
    }
}

function New-MotionAsciiFrame {
    param(
        [int]$Step,
        [double]$Energy,
        [double]$TiltX,
        [double]$TiltY,
        [int]$Width = 25,
        [int]$Height = 9
    )
    $clampedEnergy = [math]::Max(0.0, [math]::Min(1.0, $Energy))
    $glyphs = @(' ', '.', ':', '+', '*', '#', '@')
    $maxIdx = $glyphs.Count - 1

    $cx = ($Width - 1) / 2.0 + ($TiltX * (($Width - 3) / 2.0))
    $cy = ($Height - 1) / 2.0 + ($TiltY * (($Height - 3) / 2.0))
    $ringRadius = 1.2 + ($clampedEnergy * 4.5)

    $lines = New-Object System.Collections.Generic.List[string]
    $lines.Add("+" + ("-" * $Width) + "+")

    for ($y = 0; $y -lt $Height; $y++) {
        $rowChars = New-Object char[] $Width
        for ($x = 0; $x -lt $Width; $x++) {
            $dx = $x - $cx
            $dy = ($y - $cy) * 1.45
            $dist = [math]::Sqrt(($dx * $dx) + ($dy * $dy))
            $wave = [math]::Sin(($dist - $ringRadius) * 2.1 - ($Step * 0.45))
            $intensity = (($wave + 1.0) / 2.0) * (0.35 + (0.65 * $clampedEnergy))
            $idx = [int][math]::Round([math]::Max(0.0, [math]::Min(1.0, $intensity)) * $maxIdx)
            $rowChars[$x] = $glyphs[$idx]
        }
        $lines.Add("|" + (-join $rowChars) + "|")
    }

    $lines.Add("+" + ("-" * $Width) + "+")
    $artText = ($lines -join "`n")
    $frameHash = Get-Utf8Sha256Hex -Text "$Step|$artText"

    [PSCustomObject]@{
        step       = $Step
        energy     = [math]::Round($clampedEnergy, 3)
        tilt_x     = [math]::Round($TiltX, 3)
        tilt_y     = [math]::Round($TiltY, 3)
        frame_sha  = $frameHash.Substring(0, 12)
        lines      = $lines
        wire_frame = "FRAME_BEGIN|$Step|$($frameHash.Substring(0, 12))`n$artText`nFRAME_END"
    }
}

function Send-Com5Packet {
    param(
        [System.IO.Ports.SerialPort]$Port,
        [string]$Payload
    )
    if ($null -eq $Port -or -not $Port.IsOpen) {
        return $false
    }
    $normalized = $Payload -replace "`r`n", "`n"
    $parts = $normalized -split "`n"
    foreach ($line in $parts) {
        $Port.WriteLine($line)
    }
    return $true
}

$serialPort = $null
$portReady = $false

try {
    $serialPort = New-Object System.IO.Ports.SerialPort $PortName, $BaudRate, 'None', 8, 'One'
    $serialPort.NewLine = "`r`n"
    $serialPort.WriteTimeout = 500
    $serialPort.ReadTimeout = 200
    $serialPort.Open()
    $portReady = $true
    Write-Host "$ESC[92mConnected to $PortName @ $BaudRate baud.$ESC[0m"
} catch {
    Write-Host "$ESC[93m$PortName not open ($($_.Exception.Message)) - running local preview mode.$ESC[0m"
}

try {
    $smoothedEnergy = 0.25
    $alpha = 0.35

    for ($i = 0; $i -lt $Frames; $i++) {
        $rawEnergy = 0.5 + 0.45 * [math]::Sin($i * 0.32) * [math]::Cos($i * 0.11)
        $smoothedEnergy = ($alpha * $rawEnergy) + ((1.0 - $alpha) * $smoothedEnergy)
        $tx = [math]::Sin($i * 0.24)
        $ty = [math]::Cos($i * 0.19)

        $frame = New-MotionAsciiFrame -Step $i -Energy $smoothedEnergy -TiltX $tx -TiltY $ty
        $sent = $false
        if ($portReady) {
            $sent = Send-Com5Packet -Port $serialPort -Payload $frame.wire_frame
        }

        Clear-Host
        $statusTag = if ($sent) { "$ESC[92mTX -> $PortName ($BaudRate)$ESC[0m" } else { "$ESC[93mDRY-RUN (no $PortName)$ESC[0m" }
        Write-Host "Motion Art Stream | Step: $i/$($Frames - 1) | $statusTag"
        Write-Host "Energy: $($frame.energy) | TiltX: $($frame.tilt_x) | TiltY: $($frame.tilt_y) | SHA: $($frame.frame_sha)`n"
        foreach ($ln in $frame.lines) {
            Write-Host $ln
        }

        Start-Sleep -Milliseconds $DelayMs
    }
} finally {
    if ($null -ne $serialPort -and $serialPort.IsOpen) {
        $serialPort.Close()
        $serialPort.Dispose()
        Write-Host "`nClosed $PortName cleanly."
    }
}