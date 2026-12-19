param(
    [Parameter(Mandatory)][string]$TargetPath,
    [string]$SealPath = 'C:\bitcoin-erc721\ROBDOENET_MASTER_BTREE_ROOTHASH_SEAL.json',
    [string]$ExpectedPubKey = '0x048318535b54105d4a7aae60c08fc45f9687181b4fdfc625bd1a753fa7397fed753547f11ca8696646f2f3acb08e31016afac23e630c5d11f59f61fef57b0d2aa5'
)

$ErrorActionPreference = "Stop"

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

    public static BigInteger ModPos(BigInteger a, BigInteger m) {
        BigInteger r = a % m;
        return r < 0 ? r + m : r;
    }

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

    public static string RecoverPubKey(BigInteger z, BigInteger r, BigInteger s, int v) {
        int recId = v >= 27 ? v - 27 : v;
        BigInteger ySq = ModPos(BigInteger.ModPow(r, 3, P) + 7, P);
        BigInteger y = BigInteger.ModPow(ySq, (P + 1) / 4, P);
        if ((y.IsEven ? 0 : 1) != (recId & 1)) y = P - y;
        SecpPoint R = new SecpPoint(r, y);
        BigInteger rInv = ModInv(r, N);
        SecpPoint sR = ScalarMult(s, R);
        SecpPoint zG = ScalarMult(z, new SecpPoint(Gx, Gy));
        SecpPoint negZG = new SecpPoint(zG.X, ModPos(-zG.Y, P));
        SecpPoint Q = ScalarMult(rInv, PointAdd(sR, negZG));
        string xHex = Q.X.ToString("x").TrimStart('0').PadLeft(64, '0');
        string yHex = Q.Y.ToString("x").TrimStart('0').PadLeft(64, '0');
        return "0x04" + xHex + yHex;
    }
}
"@
}

$sha = [System.Security.Cryptography.SHA256]::Create()

function Unwrap-JsonArray($Obj) {
    if ($null -eq $Obj) { return ,@() }
    if ($Obj -is [PSCustomObject] -and $Obj.PSObject.Properties['value'] -and $Obj.PSObject.Properties['Count']) {
        return ,@($Obj.value)
    }
    return ,@($Obj)
}

function Convert-BytesToHex([byte[]]$Bytes) {
    "0x" + [System.BitConverter]::ToString($Bytes).Replace("-", "").ToLowerInvariant()
}
function Convert-HexToBytes([string]$Hex) {
    $clean = $Hex -replace '^0x', ''
    $bytes = New-Object byte[] ($clean.Length / 2)
    for ($i = 0; $i -lt $clean.Length; $i += 2) {
        $bytes[$i / 2] = [Convert]::ToByte($clean.Substring($i, 2), 16)
    }
    return ,$bytes
}
function Get-Sha256Hex([string]$Text) {
    Convert-BytesToHex ($sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($Text)))
}
function Convert-HexToBigInt([string]$Hex) {
    [bigint]::Parse("00" + ($Hex -replace '^0x', ''), [System.Globalization.NumberStyles]::HexNumber)
}

function Recover-Secp256k1PubKey([string]$MsgDigestHex, [string]$SigHex) {
    $clean = $SigHex -replace '^0x', ''
    $r = Convert-HexToBigInt $clean.Substring(0, 64)
    $s = Convert-HexToBigInt $clean.Substring(64, 64)
    $v = [Convert]::ToInt32($clean.Substring(128, 2), 16)
    $prefix = [System.Text.Encoding]::UTF8.GetBytes("`x19Robdoenet Signed Root:`n32")
    $zBytes = $sha.ComputeHash($prefix + (Convert-HexToBytes $MsgDigestHex))
    $z = Convert-HexToBigInt (Convert-BytesToHex $zBytes)
    return [PureSecp256k1]::RecoverPubKey($z, $r, $s, $v)
}

if (-not (Test-Path $SealPath)) { throw "Seal file not found: $SealPath" }
$manifest = [System.IO.File]::ReadAllText($SealPath) | ConvertFrom-Json
$sidecarPath = "$SealPath.sha256"
$sidecarValid = $false
if (Test-Path $sidecarPath) {
    $expectedSidecar = ([System.IO.File]::ReadAllText($sidecarPath)).Trim().ToLowerInvariant()
    $actualSidecar   = (Get-FileHash -Path $SealPath -Algorithm SHA256).Hash.ToLowerInvariant()
    $sidecarValid    = ($expectedSidecar -eq $actualSidecar)
}

$fullPath = (Resolve-Path $TargetPath).Path
$normKey  = ($fullPath -replace '^[A-Za-z]:\\', '') -replace '\\', '/'
$liveSha  = Convert-BytesToHex ($sha.ComputeHash([System.IO.File]::ReadAllBytes($fullPath)))

$leafNodes = Unwrap-JsonArray $manifest.nodes
$layers    = Unwrap-JsonArray $manifest.internal_layers
$tMaxChild = [int]$manifest.max_children

$leafIdx = -1
$indexedEntry = $null
for ($i = 0; $i -lt $leafNodes.Count; $i++) {
    if ($normKey -ge $leafNodes[$i].first_key -and $normKey -le $leafNodes[$i].last_key) {
        $nKeys = Unwrap-JsonArray $leafNodes[$i].keys
        foreach ($entry in $nKeys) {
            if ($entry.Key -eq $normKey) {
                $leafIdx = $i
                $indexedEntry = $entry
                break
            }
        }
        if ($leafIdx -ge 0) { break }
    }
}
if ($leafIdx -lt 0) { throw "Key '$normKey' is NOT indexed in $SealPath" }

$leafNode = $leafNodes[$leafIdx]
$fileMatchesSeal = ($liveSha -eq $indexedEntry.Sha256)

$sb = New-Object System.Text.StringBuilder
$leafKeysArr = Unwrap-JsonArray $leafNode.keys
for ($k = 0; $k -lt $leafKeysArr.Count; $k++) {
    if ($k -gt 0) { [void]$sb.Append('|') }
    [void]$sb.Append($leafKeysArr[$k].Key).Append('=').Append($leafKeysArr[$k].Sha256)
}
$currHash = Get-Sha256Hex ("BTREE_NODE:$($leafNode.node_id)|" + $sb.ToString())
$currIdx  = $leafIdx

for ($h = 0; $h -lt $layers.Count; $h++) {
    $levelHashes = if ($h -eq 0) {
        $arr = New-Object string[] $leafNodes.Count
        for ($m = 0; $m -lt $leafNodes.Count; $m++) { $arr[$m] = $leafNodes[$m].node_hash }
        $arr
    } else {
        Unwrap-JsonArray $layers[$h - 1].hashes
    }
    $gStart = [int]([Math]::Floor($currIdx / $tMaxChild)) * $tMaxChild
    $gEnd   = [Math]::Min($gStart + $tMaxChild - 1, $levelHashes.Count - 1)
    $pos    = $currIdx - $gStart
    $chunk  = @($levelHashes[$gStart..$gEnd])
    if ($chunk[$pos] -ne $currHash) { throw "B-Tree structural mismatch at layer $($h+1)!" }
    $currHash = Get-Sha256Hex ("BTREE_INTERNAL:H$($h+1)|" + ($chunk -join '|'))
    $currIdx  = [int]([Math]::Floor($currIdx / $tMaxChild))
}

$rootValid = ($currHash -eq $manifest.btree_roothash)
$recoveredPubKey = Recover-Secp256k1PubKey -MsgDigestHex $manifest.btree_roothash -SigHex $manifest.secp256k1_signature
$signerAuthorized = ($recoveredPubKey.ToLowerInvariant() -eq $ExpectedPubKey.ToLowerInvariant())

$sha.Dispose()

Write-Host "`n================ ROBDOENET B-TREE INCLUSION & ECDSA AUDIT ================" -ForegroundColor Cyan
Write-Host ("  Target Key        : {0}" -f $normKey) -ForegroundColor White
Write-Host ("  Live Disk SHA-256 : {0}" -f $liveSha) -ForegroundColor Gray
Write-Host ("  Seal Leaf SHA-256 : {0} (Match: {1})" -f $indexedEntry.Sha256, $fileMatchesSeal) -ForegroundColor $(if ($fileMatchesSeal) { "Green" } else { "Red" })
Write-Host ("  B-Tree Root Proof : {0} (Verified: {1} in {2} hops)" -f $currHash, $rootValid, $layers.Count) -ForegroundColor $(if ($rootValid) { "Green" } else { "Red" })
Write-Host ("  Sidecar Integrity : {0}" -f $sidecarValid) -ForegroundColor $(if ($sidecarValid) { "Green" } else { "Yellow" })
Write-Host ("  Recovered PubKey  : {0}..." -f $recoveredPubKey.Substring(0, 44)) -ForegroundColor Magenta
Write-Host ("  Signer Authorized : {0}" -f $signerAuthorized) -ForegroundColor $(if ($signerAuthorized) { "Green" } else { "Red" })
Write-Host "==========================================================================`n" -ForegroundColor Cyan
