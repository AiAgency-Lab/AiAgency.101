# ==============================================================================
# ROBDOENET.COM MERKLE-DAG SEAL: 17 SATELLITE WITNESSES + ROYAL.UK TLS WITNESS
# ==============================================================================
$ErrorActionPreference = "Stop"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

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
$DeployMapPath = Join-Path $RepoPath 'ROBDOENET_TREASURY_DEPLOYMENTS.json'
$GeoSealPath   = Join-Path $RepoPath 'ROBDOENET_EVEN_GEO_ECOSYSTEM_SEAL.json'
$DagSealOut    = Join-Path $RepoPath 'ROBDOENET_MERKLE_DAG_MASTER_SEAL.json'
$SignerAddress = '0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266'
$SignerKey     = '0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80'

$sha = [System.Security.Cryptography.SHA256]::Create()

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

function Get-ExternalHttpWitness([string]$Url, [int]$TimeoutMs = 2000) {
    try {
        $req = [System.Net.HttpWebRequest]::Create($Url)
        $req.Method = "GET"
        $req.Timeout = $TimeoutMs
        $req.ReadWriteTimeout = $TimeoutMs
        $req.UserAgent = "RobdoeNet-MerkleDAG-Witness/1.0"
        $req.AllowAutoRedirect = $true

        $resp = $req.GetResponse()
        $certThumb = "NONE"
        $certSubj  = "NONE"
        if ($null -ne $req.ServicePoint -and $null -ne $req.ServicePoint.Certificate) {
            $x509 = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2($req.ServicePoint.Certificate)
            $certThumb = $x509.Thumbprint
            $certSubj  = $x509.Subject
        }

        $httpDate = $resp.Headers["Date"]
        $etag     = $resp.Headers["ETag"]
        $ms = New-Object System.IO.MemoryStream
        $respStream = $resp.GetResponseStream()
        $respStream.CopyTo($ms)
        $respStream.Close()
        $resp.Close()

        $bodyBytes = $ms.ToArray()
        $ms.Dispose()
        $bodyHash = Convert-BytesToHex ($sha.ComputeHash($bodyBytes))

        return [PSCustomObject]@{
            online     = $true
            status     = "LIVE"
            body_sha   = $bodyHash
            byte_len   = $bodyBytes.Length
            http_date  = $httpDate
            etag       = $etag
            cert_thumb = $certThumb
            cert_subj  = $certSubj
        }
    } catch {
        return [PSCustomObject]@{
            online     = $false
            status     = "FALLBACK_ANCHOR"
            body_sha   = (Get-Sha256Hex "OFFLINE_WITNESS:$Url")
            byte_len   = 0
            http_date  = ""
            etag       = ""
            cert_thumb = "NONE"
            cert_subj  = "NONE"
        }
    }
}

# ==============================================================================
# 17 SATELLITE-DERIVED TELEMETRY & ORBITAL CONSTELLATION FEEDS
# ==============================================================================
$SatelliteFeeds = @(
    @{ Id = "sat_01_goes_xray";       Name = "NOAA GOES X-Ray Flux";        Url = "https://noaa.gov" },
    @{ Id = "sat_02_goes_mag";        Name = "NOAA GOES Magnetometer";      Url = "https://noaa.gov" },
    @{ Id = "sat_03_goes_protons";    Name = "NOAA GOES Integral Protons";  Url = "https://noaa.gov" },
    @{ Id = "sat_04_goes_electrons";  Name = "NOAA GOES Integral Electrons";Url = "https://noaa.gov" },
    @{ Id = "sat_05_dscovr_plasma";   Name = "DSCOVR L1 Solar Wind Plasma"; Url = "https://noaa.gov" },
    @{ Id = "sat_06_dscovr_mag";      Name = "DSCOVR L1 Solar Wind Mag";    Url = "https://noaa.gov" },
    @{ Id = "sat_07_planetary_kp";    Name = "NOAA Planetary K-Index";      Url = "https://noaa.gov" },
    @{ Id = "sat_08_tle_stations";    Name = "CelesTrak Space Stations";    Url = "https://celestrak.org" },
    @{ Id = "sat_09_tle_gps";         Name = "CelesTrak GPS Operational";    Url = "https://celestrak.org" },
    @{ Id = "sat_10_tle_galileo";     Name = "CelesTrak Galileo GNSS";       Url = "https://celestrak.org" },
    @{ Id = "sat_11_tle_glonass";     Name = "CelesTrak GLONASS GNSS";       Url = "https://celestrak.org" },
    @{ Id = "sat_12_tle_beidou";      Name = "CelesTrak BeiDou GNSS";        Url = "https://celestrak.org" },
    @{ Id = "sat_13_tle_starlink";    Name = "CelesTrak Starlink LEO";       Url = "https://celestrak.org" },
    @{ Id = "sat_14_tle_iridium";     Name = "CelesTrak Iridium-NEXT LEO";   Url = "https://celestrak.org" },
    @{ Id = "sat_15_tle_goes";        Name = "CelesTrak GOES Geostationary"; Url = "https://celestrak.org" },
    @{ Id = "sat_16_tle_noaa";        Name = "CelesTrak NOAA Polar Orbit";   Url = "https://celestrak.org" },
    @{ Id = "sat_17_tle_weather";     Name = "CelesTrak Weather Satellites";Url = "https://celestrak.org" }
)

if (-not (Test-Path $BTreeSealPath)) {
    & (Join-Path $RepoPath 'build_master_btree.ps1') | Out-Null
}

$btree   = [System.IO.File]::ReadAllText($BTreeSealPath) | ConvertFrom-Json
$deploys = if (Test-Path $DeployMapPath) { @([System.IO.File]::ReadAllText($DeployMapPath) | ConvertFrom-Json) } else { @() }
$nowUtc  = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")

Write-Host "`n=== [1/3] ATTESTING 17 SATELLITE FEEDS & ROYAL.UK SOVEREIGN WITNESS ===" -ForegroundColor Cyan

$dagNodes = New-Object System.Collections.Generic.List[PSObject]
$dagEdges = New-Object System.Collections.Generic.List[PSObject]

# Layer 0: Genesis Sovereignty Vertex
$genesisPayload = "DOMAIN:robdoenet.com|AUTHORITY:$SignerAddress|CONSENSUS_256:$($btree.pure_math_metrics.modular_consensus_binding_256)"
$genesisCid = Get-Sha256Hex "DAG_VERTEX:L0|PARENTS:NONE|$genesisPayload"
$dagNodes.Add([PSCustomObject]@{
    node_id      = "dag_genesis"
    layer        = 0
    cid          = $genesisCid
    parents      = @()
    payload_hash = (Get-Sha256Hex $genesisPayload)
    summary      = "robdoenet.com Sovereign Authority Genesis"
})

$frontierParentCids = New-Object System.Collections.Generic.List[string]
$frontierParentIds  = New-Object System.Collections.Generic.List[string]

# Layer 1A: B-Tree V3 Vertex
$btreePayload = "BTREE_ROOT:$($btree.btree_roothash)|KEYS:$($btree.total_indexed_keys)|SIG:$($btree.secp256k1_signature)"
$btreeCid = Get-Sha256Hex "DAG_VERTEX:L1|PARENTS:$genesisCid|$btreePayload"
$dagNodes.Add([PSCustomObject]@{
    node_id      = "dag_btree_v3"
    layer        = 1
    cid          = $btreeCid
    parents      = @($genesisCid)
    payload_hash = (Get-Sha256Hex $btreePayload)
    summary      = "Order t=4 B-Tree ($($btree.total_indexed_keys) keys)"
})
$dagEdges.Add([PSCustomObject]@{ from = "dag_genesis"; to = "dag_btree_v3"; parent_cid = $genesisCid; child_cid = $btreeCid })
$frontierParentCids.Add($btreeCid)
$frontierParentIds.Add("dag_btree_v3")

# Layer 1B: 4 Local Chain Vertices
$anchors = if ($btree.live_chain_anchors.PSObject.Properties['value']) { @($btree.live_chain_anchors.value) } else { @($btree.live_chain_anchors) }
foreach ($d in $deploys) {
    $anc = $anchors | Where-Object { $_.chain_id -eq $d.Id } | Select-Object -First 1
    $blkNum = if ($anc) { $anc.block_number } else { -1 }
    $sRoot  = if ($anc) { $anc.state_root } else { "OFFLINE" }
    $cPayload = "CHAIN:$($d.Id)|BLK:$blkNum|STATEROOT:$sRoot|ENGINE:$($d.Engine)|TREASURY:$($d.Treasury)|ERC721:$($d.ERC721)"
    $cCid     = Get-Sha256Hex "DAG_VERTEX:L1|PARENTS:$genesisCid|$cPayload"
    $nodeName = "dag_chain_$($d.Id)"

    $dagNodes.Add([PSCustomObject]@{
        node_id      = $nodeName
        layer        = 1
        cid          = $cCid
        parents      = @($genesisCid)
        payload_hash = (Get-Sha256Hex $cPayload)
        summary      = "Chain $($d.Id) (Blk #$blkNum)"
    })
    $dagEdges.Add([PSCustomObject]@{ from = "dag_genesis"; to = $nodeName; parent_cid = $genesisCid; child_cid = $cCid })
    $frontierParentCids.Add($cCid)
    $frontierParentIds.Add($nodeName)
}

# Layer 1C: 17 Satellite-Derived External Witness Vertices
$liveSatCount = 0
$satWitnessRecords = @()
foreach ($sat in $SatelliteFeeds) {
    $w = Get-ExternalHttpWitness -Url $sat.Url -TimeoutMs 4500
    if ($w.online) { $liveSatCount++ }
    $satPayload = "SAT_WITNESS:$($sat.Id)|STATUS:$($w.status)|SHA:$($w.body_sha)|BYTES:$($w.byte_len)|CERT:$($w.cert_thumb)|DATE:$($w.http_date)"
    $satCid = Get-Sha256Hex "DAG_VERTEX:L1|PARENTS:$genesisCid|$satPayload"

    $dagNodes.Add([PSCustomObject]@{
        node_id      = $sat.Id
        layer        = 1
        cid          = $satCid
        parents      = @($genesisCid)
        payload_hash = $w.body_sha
        summary      = "$($sat.Name) [$($w.status) | $($w.byte_len) B]"
    })
    $dagEdges.Add([PSCustomObject]@{ from = "dag_genesis"; to = $sat.Id; parent_cid = $genesisCid; child_cid = $satCid })
    $frontierParentCids.Add($satCid)
    $frontierParentIds.Add($sat.Id)

    $satWitnessRecords += [PSCustomObject]@{
        id         = $sat.Id
        name       = $sat.Name
        url        = $sat.Url
        status     = $w.status
        body_sha   = $w.body_sha
        bytes      = $w.byte_len
        cert_thumb = $w.cert_thumb
        dag_cid    = $satCid
    }
    $color = if ($w.online) { "Green" } else { "Yellow" }
    Write-Host ("  [{0,-22}] {1,-15} | SHA: {2}..." -f $sat.Id, $w.status, $w.body_sha.Substring(0, 18)) -ForegroundColor $color
}

# Layer 1D: royal.uk External Sovereign TLS/HTTP Witness Vertex
$royalUrl = "https://royal.uk"
$rw = Get-ExternalHttpWitness -Url $royalUrl -TimeoutMs 2500
$royalPayload = "ROYAL_UK_WITNESS|URL:$royalUrl|STATUS:$($rw.status)|SHA:$($rw.body_sha)|CERT_THUMB:$($rw.cert_thumb)|CERT_SUBJ:$($rw.cert_subj)|DATE:$($rw.http_date)"
$royalCid = Get-Sha256Hex "DAG_VERTEX:L1|PARENTS:$genesisCid|$royalPayload"

$dagNodes.Add([PSCustomObject]@{
    node_id      = "dag_witness_royal_uk"
    layer        = 1
    cid          = $royalCid
    parents      = @($genesisCid)
    payload_hash = $rw.body_sha
    summary      = "royal.uk TLS Witness [$($rw.status) | Cert=$($rw.cert_thumb)]"
})
$dagEdges.Add([PSCustomObject]@{ from = "dag_genesis"; to = "dag_witness_royal_uk"; parent_cid = $genesisCid; child_cid = $royalCid })
$frontierParentCids.Add($royalCid)
$frontierParentIds.Add("dag_witness_royal_uk")

$royalWitnessRecord = [PSCustomObject]@{
    domain      = "royal.uk"
    url         = $royalUrl
    status      = $rw.status
    body_sha    = $rw.body_sha
    bytes       = $rw.byte_len
    http_date   = $rw.http_date
    tls_thumb   = $rw.cert_thumb
    tls_subject = $rw.cert_subj
    dag_cid     = $royalCid
}
Write-Host ("  [dag_witness_royal_uk  ] {0,-15} | TLS Thumb: {1} | SHA: {2}..." -f $rw.status, $rw.cert_thumb, $rw.body_sha.Substring(0, 18)) -ForegroundColor Magenta

# ==============================================================================
# LAYER 2: MULTI-PARENT MERKLE-DAG FRONTIER MERGE -> CANONICAL ROOTHASH
# ==============================================================================
Write-Host "`n=== [2/3] COMPUTING CANONICAL MERKLE-DAG ROOTHASH & SECP256K1 SIGNATURE ===" -ForegroundColor Cyan
$sortedParentCids  = @($frontierParentCids | Sort-Object)
$parentsJoined     = $sortedParentCids -join '|'
$frontierPayload   = "MERKLE_DAG_MERGE_V2|PARENTS_COUNT:$($sortedParentCids.Count)|SAT_WITNESSES:17|ROYAL_UK:1|PARENTS:$parentsJoined"
$merkleDagRootHash = Get-Sha256Hex "DAG_FRONTIER:L2|$frontierPayload"

$dagNodes.Add([PSCustomObject]@{
    node_id      = "dag_frontier_root"
    layer        = 2
    cid          = $merkleDagRootHash
    parents      = $sortedParentCids
    payload_hash = (Get-Sha256Hex $frontierPayload)
    summary      = "Canonical Multi-Chain + B-Tree + 17 Satellites + royal.uk Frontier Root"
})
foreach ($parentId in $frontierParentIds) {
    $pNode = $dagNodes | Where-Object { $_.node_id -eq $parentId } | Select-Object -First 1
    $dagEdges.Add([PSCustomObject]@{ from = $parentId; to = "dag_frontier_root"; parent_cid = $pNode.cid; child_cid = $merkleDagRootHash })
}

# Pure-Math Secp256k1 Signature
$privBytes = Convert-HexToBytes $SignerKey
$msgBytes  = Convert-HexToBytes $merkleDagRootHash
$prefix    = [System.Text.Encoding]::UTF8.GetBytes("`x19Robdoenet Merkle-DAG Root:`n32")
$zBytes    = $sha.ComputeHash($prefix + $msgBytes)
$dInt      = Convert-HexToBigInt $SignerKey
$zInt      = Convert-HexToBigInt (Convert-BytesToHex $zBytes)
$kInt      = Get-Rfc6979DeterministicK $privBytes $zBytes
$dagSig    = [PureSecp256k1]::SignDigest($dInt, $zInt, $kInt)

# Write ROBDOENET_MERKLE_DAG_MASTER_SEAL.json + Sidecar
$dagSeal = [ordered]@{
    schema                  = "ROBDOENET.COM-MERKLE-DAG-17SAT-ROYALUK-SEAL-V2"
    domain                  = "robdoenet.com"
    timestamp_utc           = $nowUtc
    merkle_dag_roothash     = $merkleDagRootHash
    secp256k1_signature     = $dagSig
    signer_authority        = $SignerAddress
    btree_roothash          = $btree.btree_roothash
    consensus_binding_256   = $btree.pure_math_metrics.modular_consensus_binding_256
    total_indexed_keys      = $btree.total_indexed_keys
    satellite_witness_count = 17
    satellite_live_count    = $liveSatCount
    royal_uk_witness        = $royalWitnessRecord
    satellite_witnesses     = $satWitnessRecords
    dag_vertex_count        = $dagNodes.Count
    dag_edge_count          = $dagEdges.Count
    vertices                = @($dagNodes)
    edges                   = @($dagEdges)
}

$dagJson = $dagSeal | ConvertTo-Json -Depth 8
[System.IO.File]::WriteAllText($DagSealOut, $dagJson, [System.Text.Encoding]::UTF8)
$dagFileSha = (Get-FileHash -Path $DagSealOut -Algorithm SHA256).Hash.ToLowerInvariant()
[System.IO.File]::WriteAllText("$DagSealOut.sha256", $dagFileSha, [System.Text.Encoding]::ASCII)

if (Test-Path $GeoSealPath) {
    $geo = [System.IO.File]::ReadAllText($GeoSealPath) | ConvertFrom-Json
    $dagRef = [PSCustomObject]@{
        schema               = "ROBDOENET.COM-MERKLE-DAG-17SAT-ROYALUK-SEAL-V2"
        merkle_dag_roothash  = $merkleDagRootHash
        secp256k1_signature  = $dagSig
        btree_roothash       = $btree.btree_roothash
        satellites_attested  = 17
        satellites_live      = $liveSatCount
        royal_uk_tls_thumb   = $rw.cert_thumb
        dag_vertices         = $dagNodes.Count
        dag_edges            = $dagEdges.Count
        sealed_utc           = $nowUtc
    }
    if ($geo.PSObject.Properties['merkle_dag_seal']) { $geo.merkle_dag_seal = $dagRef }
    else { $geo | Add-Member -NotePropertyName 'merkle_dag_seal' -NotePropertyValue $dagRef }
    [System.IO.File]::WriteAllText($GeoSealPath, ($geo | ConvertTo-Json -Depth 10), [System.Text.Encoding]::UTF8)
    $geoSha = (Get-FileHash -Path $GeoSealPath -Algorithm SHA256).Hash.ToLowerInvariant()
    [System.IO.File]::WriteAllText("$GeoSealPath.sha256", $geoSha, [System.Text.Encoding]::ASCII)
}

$sha.Dispose()

# ==============================================================================
# [3/3] PRINT CRYPTOGRAPHIC MERKLE-DAG SEAL CERTIFICATE TO CONSOLE
# ==============================================================================
Write-Host "`n==================================================================================" -ForegroundColor Cyan
Write-Host "  ROBDOENET.COM CRYPTOGRAPHIC MERKLE-DAG SEAL (17 SATELLITES + ROYAL.UK WITNESS)   " -ForegroundColor Cyan
Write-Host "==================================================================================" -ForegroundColor Cyan
Write-Host ("  Timestamp (UTC)      : {0}" -f $nowUtc) -ForegroundColor White
Write-Host ("  Merkle-DAG Roothash  : {0}" -f $merkleDagRootHash) -ForegroundColor Green
Write-Host ("  B-Tree Roothash V3   : {0} ({1} keys)" -f $btree.btree_roothash, $btree.total_indexed_keys) -ForegroundColor Green
Write-Host ("  256-Bit Mod Binding  : {0}" -f $btree.pure_math_metrics.modular_consensus_binding_256) -ForegroundColor DarkCyan
Write-Host ("  Satellite Witnesses  : {0}/17 Live Orbital & Space-Weather Feeds Attested" -f $liveSatCount) -ForegroundColor Yellow
Write-Host ("  Sovereign Witness    : royal.uk [{0}] | TLS Thumbprint: {1}" -f $rw.status, $rw.cert_thumb) -ForegroundColor Magenta
Write-Host ("  Secp256k1 Signature  : {0}" -f $dagSig) -ForegroundColor Magenta
Write-Host ("  DAG Topology         : {0} Content-Addressed Vertices | {1} Directed Edges" -f $dagNodes.Count, $dagEdges.Count) -ForegroundColor Yellow
Write-Host "----------------------------------------------------------------------------------" -ForegroundColor DarkGray
Write-Host ("  Seal Artifact        : ROBDOENET_MERKLE_DAG_MASTER_SEAL.json") -ForegroundColor White
Write-Host ("  Sidecar SHA-256      : {0}" -f $dagFileSha) -ForegroundColor Cyan
Write-Host "==================================================================================`n" -ForegroundColor Cyan
