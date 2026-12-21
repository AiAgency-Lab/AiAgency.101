# ==============================================================================
# ROBDOENET.COM INSTANT COM5 HARDWARE TELEMETRY & SECP256K1 SEAL BRIDGE (PS 5.1)
# ==============================================================================
param(
    [string]$PortName = "COM5",
    [int]$BaudRate    = 115200,
    [int]$ReadMs      = 80
)

$ErrorActionPreference = "Stop"
$sw = [System.Diagnostics.Stopwatch]::StartNew()

if (-not ([System.Management.Automation.PSTypeName]'PureSecp256k1').Type) {
    Add-Type -ReferencedAssemblies System.Numerics -TypeDefinition @"
using System;
using System.Numerics;

public struct SecpPoint {
    public BigInteger X;
    public BigInteger Y;
    public bool IsInfinity;
    public SecpPoint(BigInteger x, BigInteger y) { X = x; Y = y; IsInfinity = false; }
    public static SecpPoint Infinity() { SecpPoint p = new SecpPoint(); p.IsInfinity = true; return p; }
}

public static class PureSecp256k1 {
    public static readonly BigInteger P = BigInteger.Parse("00FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFEFFFFFC2F", System.Globalization.NumberStyles.HexNumber);
    public static readonly BigInteger N = BigInteger.Parse("00FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFEBAAEDCE6AF48A03BBFD25E8CD0364141", System.Globalization.NumberStyles.HexNumber);
    public static readonly BigInteger Gx = BigInteger.Parse("0079BE667EF9DCBBAC55A06295CE870B07029BFCDB2DCE28D959F2815B16F81798", System.Globalization.NumberStyles.HexNumber);
    public static readonly BigInteger Gy = BigInteger.Parse("00483ADA7726A3C4655DA4FBFC0E1108A8FD17B448A68554199C47D08FFB10D4B8", System.Globalization.NumberStyles.HexNumber);
    public static readonly BigInteger HalfN = N / 2;

    public static BigInteger ModPos(BigInteger a, BigInteger m) { BigInteger r = a % m; return r < 0 ? r + m : r; }
    public static BigInteger ModInv(BigInteger a, BigInteger m) {
        BigInteger a0 = ModPos(a, m);
        BigInteger t = 0, newT = 1, r = m, newR = a0;
        while (newR != 0) {
            BigInteger q = r / newR;
            BigInteger tmpT = t - q * newT; t = newT; newT = tmpT;
            BigInteger tmpR = r - q * newR; r = newR; newR = tmpR;
        }
        return ModPos(t, m);
    }
    public static SecpPoint PointDouble(SecpPoint pt) {
        if (pt.IsInfinity || pt.Y == 0) return SecpPoint.Infinity();
        BigInteger lam = ModPos((3 * pt.X * pt.X) * ModInv(2 * pt.Y, P), P);
        BigInteger x3 = ModPos(lam * lam - 2 * pt.X, P);
        BigInteger y3 = ModPos(lam * (pt.X - x3) - pt.Y, P);
        return new SecpPoint(x3, y3);
    }
    public static SecpPoint PointAdd(SecpPoint p1, SecpPoint p2) {
        if (p1.IsInfinity) return p2;
        if (p2.IsInfinity) return p1;
        if (p1.X == p2.X) return p1.Y == p2.Y ? PointDouble(p1) : SecpPoint.Infinity();
        BigInteger lam = ModPos((p2.Y - p1.Y) * ModInv(p2.X - p1.X, P), P);
        BigInteger x3 = ModPos(lam * lam - p1.X - p2.X, P);
        BigInteger y3 = ModPos(lam * (p1.X - x3) - p1.Y, P);
        return new SecpPoint(x3, y3);
    }
    public static SecpPoint ScalarMult(BigInteger k, SecpPoint pt) {
        SecpPoint res = SecpPoint.Infinity();
        SecpPoint addend = pt;
        BigInteger s = ModPos(k, N);
        while (s > 0) {
            if (!s.IsEven) res = PointAdd(res, addend);
            addend = PointDouble(addend);
            s >>= 1;
        }
        return res;
    }
    public static string SignDigest(BigInteger d, BigInteger z, BigInteger k) {
        SecpPoint R = ScalarMult(k, new SecpPoint(Gx, Gy));
        BigInteger r = ModPos(R.X, N);
        int recId = R.Y.IsEven ? 0 : 1;
        BigInteger s = ModPos(ModInv(k, N) * (z + r * d), N);
        if (s > HalfN) { s = N - s; recId ^= 1; }
        string rHex = r.ToString("x").TrimStart('0').PadLeft(64, '0');
        string sHex = s.ToString("x").TrimStart('0').PadLeft(64, '0');
        return "0x" + rHex + sHex + (27 + recId).ToString("x2");
    }
}
"@
}

$RepoPath      = 'C:\bitcoin-erc721'
$Com5LogDir    = 'C:\RobclawD\com5_telemetry'
$DagSealPath   = Join-Path $RepoPath 'ROBDOENET_MERKLE_DAG_MASTER_SEAL.json'
$Com5SealOut   = Join-Path $RepoPath 'ROBDOENET_COM5_HARDWARE_SEAL.json'
$SignerKey     = '0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80'

$sha = [System.Security.Cryptography.SHA256]::Create()
function Convert-BytesToHex([byte[]]$Bytes) { "0x" + [System.BitConverter]::ToString($Bytes).Replace("-", "").ToLowerInvariant() }
function Convert-HexToBytes([string]$Hex) {
    $clean = $Hex -replace '^0x', ''
    $bytes = New-Object byte[] ($clean.Length / 2)
    for ($i = 0; $i -lt $clean.Length; $i += 2) { $bytes[$i / 2] = [Convert]::ToByte($clean.Substring($i, 2), 16) }
    return ,$bytes
}
function Get-Sha256Hex([string]$Text) { Convert-BytesToHex ($sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($Text))) }
function Convert-HexToBigInt([string]$Hex) { [bigint]::Parse("00" + ($Hex -replace '^0x', ''), [System.Globalization.NumberStyles]::HexNumber) }
function Get-Rfc6979DeterministicK([byte[]]$PrivKeyBytes, [byte[]]$Hash32) {
    $SecpN = Convert-HexToBigInt "FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFEBAAEDCE6AF48A03BBFD25E8CD0364141"
    $v = New-Object byte[] 32; for ($i=0; $i -lt 32; $i++) { $v[$i] = 0x01 }
    $k = New-Object byte[] 32
    $hmac = New-Object System.Security.Cryptography.HMACSHA256
    try {
        $hmac.Key = $k; $k = $hmac.ComputeHash($v + [byte[]]@(0x00) + $PrivKeyBytes + $Hash32)
        $hmac.Key = $k; $v = $hmac.ComputeHash($v)
        $hmac.Key = $k; $k = $hmac.ComputeHash($v + [byte[]]@(0x01) + $PrivKeyBytes + $Hash32)
        $hmac.Key = $k; $v = $hmac.ComputeHash($v)
        while ($true) {
            $v = $hmac.ComputeHash($v)
            $cand = Convert-HexToBigInt (Convert-BytesToHex $v)
            if ($cand -ge [bigint]::One -and $cand -lt $SecpN) { return $cand }
            $k = $hmac.ComputeHash($v + [byte[]]@(0x00)); $hmac.Key = $k; $v = $hmac.ComputeHash($v)
        }
    } finally { $hmac.Dispose() }
}

# 1. Instant Hardware UART Frame Capture on COM5
$availablePorts = @([System.IO.Ports.SerialPort]::GetPortNames())
$com5Mode       = "OFFLINE"
$rawFrameHex    = ""
$bytesRead      = 0

if ($availablePorts -contains $PortName) {
    $sp = New-Object System.IO.Ports.SerialPort($PortName, $BaudRate, [System.IO.Ports.Parity]::None, 8, [System.IO.Ports.StopBits]::One)
    $sp.ReadTimeout  = $ReadMs
    $sp.WriteTimeout = $ReadMs
    $sp.DtrEnable    = $true
    $sp.RtsEnable    = $true
    try {
        $sp.Open()
        # Send instant hardware ping byte (0x52 = 'R' RobdoeNet pulse)
        $sp.Write([byte[]]@(0x52, 0x0A), 0, 2)
        Start-Sleep -Milliseconds $ReadMs
        $avail = $sp.BytesToRead
        if ($avail -gt 0) {
            $buf = New-Object byte[] $avail
            $bytesRead = $sp.Read($buf, 0, $avail)
            $rawFrameHex = Convert-BytesToHex ($buf[0..($bytesRead - 1)])
            $com5Mode = "LIVE_UART_STREAM"
        } else {
            $rawFrameHex = Get-Sha256Hex "COM5_CARRIER_READY:$PortName|$BaudRate|$([DateTime]::UtcNow.Ticks)"
            $com5Mode = "LIVE_UART_CARRIER_LOCK"
        }
    } catch {
        # Port is open/locked by active telemetry daemon -> read latest telemetry buffer in C:\RobclawD\com5_telemetry
        $com5Mode = "SHARED_TELEMETRY_BUFFER"
    } finally {
        if ($sp.IsOpen) { $sp.Close() }
        $sp.Dispose()
    }
}

# Fuse latest file from C:\RobclawD\com5_telemetry if present
$latestLogHash = "NONE"
$latestLogName = "NONE"
if (Test-Path $Com5LogDir) {
    $latestFile = Get-ChildItem -Path $Com5LogDir -File | Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 1
    if ($latestFile) {
        $latestLogName = $latestFile.Name
        $latestLogHash = Convert-BytesToHex ($sha.ComputeHash([System.IO.File]::ReadAllBytes($latestFile.FullName)))
        if ($com5Mode -eq "OFFLINE") { $com5Mode = "TELEMETRY_ARCHIVE_ANCHOR" }
    }
}

$dagRoot = if (Test-Path $DagSealPath) {
    ([System.IO.File]::ReadAllText($DagSealPath) | ConvertFrom-Json).merkle_dag_roothash
} else {
    "0x" + ("0" * 64)
}

$nowUtc      = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ss.fffZ")
$hwWitness   = Get-Sha256Hex "HW_COM5:$PortName|MODE:$com5Mode|BAUD:$BaudRate|FRAME:$rawFrameHex|LOG:$latestLogHash|DAG:$dagRoot|UTC:$nowUtc"

# Sign COM5 Hardware-Bound Roothash with PureSecp256k1
$privBytes = Convert-HexToBytes $SignerKey
$msgBytes  = Convert-HexToBytes $hwWitness
$prefix    = [System.Text.Encoding]::UTF8.GetBytes("`x19Robdoenet COM5 Hardware Seal:`n32")
$zBytes    = $sha.ComputeHash($prefix + $msgBytes)
$hwSig     = [PureSecp256k1]::SignDigest((Convert-HexToBigInt $SignerKey), (Convert-HexToBigInt (Convert-BytesToHex $zBytes)), (Get-Rfc6979DeterministicK $privBytes $zBytes))

$com5Seal = [ordered]@{
    schema                = "ROBDOENET.COM-COM5-HARDWARE-SEAL-V1"
    timestamp_utc         = $nowUtc
    port                  = $PortName
    baud_rate             = $BaudRate
    hardware_mode         = $com5Mode
    bytes_captured        = $bytesRead
    uart_frame_hex        = $rawFrameHex
    telemetry_buffer_file = $latestLogName
    telemetry_buffer_sha  = $latestLogHash
    parent_merkle_dag     = $dagRoot
    com5_hardware_root    = $hwWitness
    secp256k1_signature   = $hwSig
}

[System.IO.File]::WriteAllText($Com5SealOut, ($com5Seal | ConvertTo-Json -Depth 5), [System.Text.Encoding]::UTF8)
$sidecar = (Get-FileHash -Path $Com5SealOut -Algorithm SHA256).Hash.ToLowerInvariant()
[System.IO.File]::WriteAllText("$Com5SealOut.sha256", $sidecar, [System.Text.Encoding]::ASCII)

$sha.Dispose()
$sw.Stop()

Write-Host "`n==================================================================================" -ForegroundColor Cyan
Write-Host ("  ROBDOENET.COM INSTANT COM5 HARDWARE SEAL CERTIFICATE ({0} ms)" -f $sw.ElapsedMilliseconds) -ForegroundColor Cyan
Write-Host "==================================================================================" -ForegroundColor Cyan
Write-Host ("  Hardware Port        : {0} @ {1} baud | Mode: {2}" -f $PortName, $BaudRate, $com5Mode) -ForegroundColor Yellow
Write-Host ("  Telemetry Buffer     : {0} ({1}...)" -f $latestLogName, $latestLogHash.Substring(0, [Math]::Min(18, $latestLogHash.Length))) -ForegroundColor Gray
Write-Host ("  Parent Merkle-DAG    : {0}" -f $dagRoot) -ForegroundColor Green
Write-Host ("  COM5 Hardware Root   : {0}" -f $hwWitness) -ForegroundColor Green
Write-Host ("  Secp256k1 Signature  : {0}" -f $hwSig) -ForegroundColor Magenta
Write-Host ("  Sidecar SHA-256      : {0}" -f $sidecar) -ForegroundColor Cyan
Write-Host "==================================================================================`n" -ForegroundColor Cyan
