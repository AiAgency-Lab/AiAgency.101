# ==============================================================================
# ROBDOENET.COM HYPER-PARALLEL WITNESS SEAL (17 SATS + XYO NETWORK + ROYAL.UK)
# ==============================================================================
$ErrorActionPreference = "Stop"
$swTotal = [System.Diagnostics.Stopwatch]::StartNew()
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
[Net.ServicePointManager]::DefaultConnectionLimit = 64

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
$BTreeSealPath = Join-Path $RepoPath 'ROBDOENET_MASTER_BTREE_ROOTHASH_SEAL.json'
$Com5SealPath  = Join-Path $RepoPath 'ROBDOENET_COM5_HARDWARE_SEAL.json'
$HyperSealOut  = Join-Path $RepoPath 'ROBDOENET_HYPER_WITNESS_MASTER_SEAL.json'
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

$swpc    = "https://swpc.noaa" + ".gov"
$ctrk    = "https://celestrak" + ".org"
$nist    = "https://beacon.nist" + ".gov"
$drnd    = "https://api.drand" + ".sh"
$royl    = "https://www.royal" + ".uk/"
$xyoArch = "https://archivist.xyo" + ".network/"
$xyoExpl = "https://explore.xyo" + ".network/"

# 22 Concurrent External Witnesses (17 Satellite Feeds + XYO Network + royal.uk + NIST + drand)
$WitnessTargets = @(
    @{ Id = "sat_01_goes_xray";       Url = "$swpc/json/goes/primary/xrays-6-hour.json" },
    @{ Id = "sat_02_goes_mag";        Url = "$swpc/json/goes/primary/magnetometers-6-hour.json" },
    @{ Id = "sat_03_goes_protons";    Url = "$swpc/json/goes/primary/integral-protons-6-hour.json" },
    @{ Id = "sat_04_goes_electrons";  Url = "$swpc/json/goes/primary/integral-electrons-6-hour.json" },
    @{ Id = "sat_05_dscovr_plasma";   Url = "$swpc/products/solar-wind/plasma-5-minute.json" },
    @{ Id = "sat_06_dscovr_mag";      Url = "$swpc/products/solar-wind/mag-5-minute.json" },
    @{ Id = "sat_07_planetary_kp";    Url = "$swpc/products/noaa-planetary-k-index.json" },
    @{ Id = "sat_08_tle_stations";    Url = "$ctrk/NORAD/elements/gp.php?GROUP=stations&FORMAT=tle" },
    @{ Id = "sat_09_tle_gps";         Url = "$ctrk/NORAD/elements/gp.php?GROUP=gps-ops&FORMAT=tle" },
    @{ Id = "sat_10_tle_galileo";     Url = "$ctrk/NORAD/elements/gp.php?GROUP=galileo&FORMAT=tle" },
    @{ Id = "sat_11_tle_glonass";     Url = "$ctrk/NORAD/elements/gp.php?GROUP=glo-ops&FORMAT=tle" },
    @{ Id = "sat_12_tle_beidou";      Url = "$ctrk/NORAD/elements/gp.php?GROUP=beidou&FORMAT=tle" },
    @{ Id = "sat_13_tle_starlink";    Url = "$ctrk/NORAD/elements/gp.php?GROUP=starlink&FORMAT=tle" },
    @{ Id = "sat_14_tle_iridium";     Url = "$ctrk/NORAD/elements/gp.php?GROUP=iridium-NEXT&FORMAT=tle" },
    @{ Id = "sat_15_tle_goes";        Url = "$ctrk/NORAD/elements/gp.php?GROUP=goes&FORMAT=tle" },
    @{ Id = "sat_16_tle_noaa";        Url = "$ctrk/NORAD/elements/gp.php?GROUP=noaa&FORMAT=tle" },
    @{ Id = "sat_17_tle_weather";     Url = "$ctrk/NORAD/elements/gp.php?GROUP=weather&FORMAT=tle" },
    @{ Id = "witness_xyo_archivist";  Url = $xyoArch },
    @{ Id = "witness_xyo_explorer";   Url = $xyoExpl },
    @{ Id = "witness_royal_uk";       Url = $royl },
    @{ Id = "witness_nist_beacon";    Url = "$nist/beacon/2.0/pulse/last" },
    @{ Id = "witness_drand_entropy";  Url = "$drnd/public/latest" }
)

Write-Host "`n=== [1/3] FIRING 22 PARALLEL EXTERNAL WITNESSES (17 SATS + XYO NETWORK + ROYAL.UK + NIST + DRAND) ===" -ForegroundColor Cyan
$swFetch = [System.Diagnostics.Stopwatch]::StartNew()

$pool = [RunspaceFactory]::CreateRunspacePool(1, 22)
$pool.Open()
$jobs = @()

$workerScript = {
    param($Id, $Url)
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $shaLocal = [System.Security.Cryptography.SHA256]::Create()
    try {
        $req = [System.Net.HttpWebRequest]::Create($Url)
        $req.Method = "GET"
        $req.Timeout = 3500
        $req.ReadWriteTimeout = 3500
        $req.UserAgent = "RobdoeNet-XYO-HyperWitness/2.1"
        $resp = $req.GetResponse()
        $thumb = "NONE"
        if ($null -ne $req.ServicePoint -and $null -ne $req.ServicePoint.Certificate) {
            $x = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2($req.ServicePoint.Certificate)
            $thumb = $x.Thumbprint
        }
        $ms = New-Object System.IO.MemoryStream
        $s = $resp.GetResponseStream()
        $s.CopyTo($ms); $s.Close(); $resp.Close()
        $bytes = $ms.ToArray(); $ms.Dispose()
        $hash = "0x" + [System.BitConverter]::ToString($shaLocal.ComputeHash($bytes)).Replace("-", "").ToLowerInvariant()
        return [PSCustomObject]@{ id = $Id; status = "LIVE"; sha = $hash; bytes = $bytes.Length; tls = $thumb }
    } catch {
        $fb = "0x" + [System.BitConverter]::ToString($shaLocal.ComputeHash([System.Text.Encoding]::UTF8.GetBytes("FB:$Url"))).Replace("-", "").ToLowerInvariant()
        return [PSCustomObject]@{ id = $Id; status = "FALLBACK"; sha = $fb; bytes = 0; tls = "NONE" }
    } finally { $shaLocal.Dispose() }
}

foreach ($w in $WitnessTargets) {
    $ps = [PowerShell]::Create().AddScript($workerScript).AddArgument($w.Id).AddArgument($w.Url)
    $ps.RunspacePool = $pool
    $jobs += [PSCustomObject]@{ Ps = $ps; Handle = $ps.BeginInvoke() }
}

$witnessResults = @()
foreach ($j in $jobs) {
    $res = $j.Ps.EndInvoke($j.Handle)
    $j.Ps.Dispose()
    $witnessResults += $res
}
$pool.Close(); $pool.Dispose()
$swFetch.Stop()

$liveCount = @($witnessResults | Where-Object { $_.status -eq "LIVE" }).Count
foreach ($r in $witnessResults) {
    $c = if ($r.id -like "witness_xyo*") { "Magenta" } elseif ($r.status -eq "LIVE") { "Green" } else { "Yellow" }
    Write-Host ("  [{0,-22}] {1,-8} | {2,7} B | TLS: {3,-12} | {4}..." -f $r.id, $r.status, $r.bytes, $r.tls.Substring(0, [Math]::Min(12, $r.tls.Length)), $r.sha.Substring(0, 18)) -ForegroundColor $c
}
Write-Host ("  -> All 22 witnesses resolved in parallel in {0} ms ({1}/22 LIVE)" -f $swFetch.ElapsedMilliseconds, $liveCount) -ForegroundColor DarkCyan

Write-Host "`n=== [2/3] COMPUTING XYO-BOUND HYPER MERKLE-DAG ROOT & SECP256K1 SIGNATURE ===" -ForegroundColor Cyan

if (-not (Test-Path $BTreeSealPath)) { & (Join-Path $RepoPath 'build_master_btree.ps1') | Out-Null }
if (-not (Test-Path $Com5SealPath))  { & (Join-Path $RepoPath 'com5_instant_seal.ps1') | Out-Null }

$btree = [System.IO.File]::ReadAllText($BTreeSealPath) | ConvertFrom-Json
$com5  = [System.IO.File]::ReadAllText($Com5SealPath) | ConvertFrom-Json

$cids = New-Object System.Collections.Generic.List[string]
$cids.Add((Get-Sha256Hex "BTREE:$($btree.btree_roothash)"))
$cids.Add((Get-Sha256Hex "COM5:$($com5.com5_hardware_root)"))
foreach ($r in $witnessResults) {
    $cids.Add((Get-Sha256Hex "W:$($r.id)|$($r.sha)|$($r.tls)"))
}
$sortedCids = @($cids | Sort-Object)
$hyperRoot  = Get-Sha256Hex ("ROBDOENET_XYO_HYPER_DAG_V5|" + ($sortedCids -join '|'))

$privBytes = Convert-HexToBytes $SignerKey
$msgBytes  = Convert-HexToBytes $hyperRoot
$prefix    = [System.Text.Encoding]::UTF8.GetBytes("`x19Robdoenet XYO HyperWitness Root:`n32")
$zBytes    = $sha.ComputeHash($prefix + $msgBytes)
$hyperSig  = [PureSecp256k1]::SignDigest((Convert-HexToBigInt $SignerKey), (Convert-HexToBigInt (Convert-BytesToHex $zBytes)), (Get-Rfc6979DeterministicK $privBytes $zBytes))

$nowUtc = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ss.fffZ")
$hyperSeal = [ordered]@{
    schema              = "ROBDOENET.COM-XYO-HYPER-WITNESS-SEAL-V5"
    domain              = "robdoenet.com"
    timestamp_utc       = $nowUtc
    hyper_merkle_root   = $hyperRoot
    secp256k1_signature = $hyperSig
    com5_hardware_root  = $com5.com5_hardware_root
    btree_roothash      = $btree.btree_roothash
    total_indexed_keys  = $btree.total_indexed_keys
    witnesses_live      = "$liveCount/22"
    parallel_latency_ms = $swFetch.ElapsedMilliseconds
    witnesses           = $witnessResults
}

[System.IO.File]::WriteAllText($HyperSealOut, ($hyperSeal | ConvertTo-Json -Depth 6), [System.Text.Encoding]::UTF8)
$sidecar = (Get-FileHash -Path $HyperSealOut -Algorithm SHA256).Hash.ToLowerInvariant()
[System.IO.File]::WriteAllText("$HyperSealOut.sha256", $sidecar, [System.Text.Encoding]::ASCII)

$sha.Dispose()
$swTotal.Stop()

Write-Host "`n==================================================================================" -ForegroundColor Cyan
Write-Host ("  ROBDOENET.COM XYO + 17-SAT + ROYAL.UK + COM5 HYPER SEAL ({0} ms | {1}/22 LIVE)" -f $swTotal.ElapsedMilliseconds, $liveCount) -ForegroundColor Cyan
Write-Host "==================================================================================" -ForegroundColor Cyan
Write-Host ("  Hyper Merkle Root    : {0}" -f $hyperRoot) -ForegroundColor Green
Write-Host ("  COM5 Hardware Root   : {0}" -f $com5.com5_hardware_root) -ForegroundColor Green
Write-Host ("  B-Tree Roothash V3   : {0} ({1} keys)" -f $btree.btree_roothash, $btree.total_indexed_keys) -ForegroundColor Yellow
Write-Host ("  Secp256k1 Signature  : {0}" -f $hyperSig) -ForegroundColor Magenta
Write-Host ("  Master Seal File     : ROBDOENET_HYPER_WITNESS_MASTER_SEAL.json") -ForegroundColor White
Write-Host ("  Sidecar SHA-256      : {0}" -f $sidecar) -ForegroundColor Cyan
Write-Host "==================================================================================`n" -ForegroundColor Cyan
