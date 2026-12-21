Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force

$MatrixDir   = Join-Path $HOME "Matrix-Ledger"
$ConfigFile  = Join-Path $MatrixDir "HARMONIC_MATRIX_72.json"
$LoaderFile  = Join-Path $MatrixDir "Load_HarmonicMatrix72.ps1"

if (-not (Test-Path $MatrixDir)) {
    New-Item -ItemType Directory -Path $MatrixDir -Force | Out-Null
}

@'
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$MatrixDir   = Join-Path $HOME "Matrix-Ledger"
$ConfigFile  = Join-Path $MatrixDir "HARMONIC_MATRIX_72.json"
$SydneyTime  = [System.TimeZoneInfo]::ConvertTimeBySystemTimeZoneId([DateTimeOffset]::UtcNow, "AUS Eastern Standard Time").ToString("yyyy-MM-dd HH:mm:ss zzz")
$IsoUtc      = [DateTimeOffset]::UtcNow.ToString("yyyy-MM-ddTHH:mm:ssZ")

if (Test-Path $ConfigFile) {
    Set-ItemProperty -Path $ConfigFile -Name IsReadOnly -Value $false
}

# Build 72 CHON Matrix (18 cycles x 4 elements: C, H, O, N)
$ChonBase   = @("Carbon", "Hydrogen", "Oxygen", "Nitrogen")
$Elements4  = @("Water", "Earth", "Wind", "Fire")
$Chon72List = @()

for ($i = 0; $i -lt 72; $i++) {
    $Chon72List += [ordered]@{
        node_index        = ($i + 1)
        chon_element      = $ChonBase[$i % 4]
        classical_element = $Elements4[$i % 4]
        arc_offset        = [Math]::Round(($i * (1296000.0 / 72.0)), 4)
        micro_arc         = 0.052
        macro_arc         = 50.2
    }
}

# Build 28-Node Periodic & Spectrum Alignment Array
$Periodic28 = @()
for ($p = 1; $p -le 28; $p++) {
    $Periodic28 += [ordered]@{
        slot          = $p
        atomic_ref    = $p
        classical_map = $Elements4[($p - 1) % 4]
        chon_map      = $ChonBase[($p - 1) % 4]
        arc_sector    = [Math]::Round(($p * (1296000.0 / 28.0)), 4)
    }
}

$MatrixPayload = [ordered]@{
    authority           = "Robdoe"
    domain              = "RobdoeNet.com"
    ecogeo_region       = "Bayside-Sydney-NSW-AU"
    sydney_local_time   = $SydneyTime
    timestamp_utc       = $IsoUtc
    constants           = [ordered]@{
        chon_nodes          = 72
        classical_elements  = $Elements4
        periodic_chakra_len = 28
        total_arcs          = 1296000
        arc_constant_alpha  = 0.052
        arc_constant_beta   = 50.2
    }
    periodic_28_matrix  = $Periodic28
    chon_72_matrix      = $Chon72List
}

# Compute SHA-256 Digest
$RawJson = $MatrixPayload | ConvertTo-Json -Depth 10 -Compress
$Sha     = [System.Security.Cryptography.SHA256]::Create()
try {
    $HashBytes  = $Sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($RawJson))
    $MatrixHash = ([System.BitConverter]::ToString($HashBytes) -replace '-', '').ToLower()
} finally {
    $Sha.Dispose()
}

$MatrixPayload["matrix_sha256"] = $MatrixHash
$MatrixPayload | ConvertTo-Json -Depth 10 | Out-File -FilePath $ConfigFile -Encoding utf8 -Force
Set-ItemProperty -Path $ConfigFile -Name IsReadOnly -Value $true

# Anchor onto Local Anvil ERC-721 (Chain 31337) if running
$MintTx = "offline"
$ContractFile = "C:\bitcoin-erc721\CONTRACT_ADDRESS.txt"
if ((Get-NetTCPConnection -LocalPort 31337 -State Listen -ErrorAction SilentlyContinue) -and (Test-Path $ContractFile)) {
    $NftContract  = (Get-Content $ContractFile -Raw).Trim()
    $PrimaryOwner = "0x84CA4aFC3F395ebc0b519680B546Cd604C9c2018"
    $PrivKey      = "0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80"
    $MetaUri      = "ipfs://sovereign/harmonic-72chon-28p-1296000arc/$MatrixHash"
    $MintOut      = & cast send $NftContract "mintAttestation(address,bytes32,string)(uint256)" $PrimaryOwner "0x$MatrixHash" $MetaUri --rpc-url "http://127.0.0.1:31337" --private-key $PrivKey --json 2>$null
    if ($MintOut) {
        $MintTx = ($MintOut | ConvertFrom-Json).transactionHash
    }
}

Write-Host "`n======================================================================" -ForegroundColor Cyan
Write-Host " HARMONIC 72-CHON / 28-PERIODIC / 1,296,000-ARC MATRIX LOADED (PS 5.1)" -ForegroundColor Cyan
Write-Host "======================================================================" -ForegroundColor Cyan
Write-Host " CONFIG FILE           : $ConfigFile [READ-ONLY LOCKED]" -ForegroundColor Green
Write-Host " CHON & ELEMENTS       : 72 CHON Nodes | Water, Earth, Wind, Fire" -ForegroundColor Yellow
Write-Host " PERIODIC / SPECTRUM   : 28-Slot Array" -ForegroundColor Yellow
Write-Host " ARC CONSTANTS         : 1,296,000 Arcs | 0.052 | 50.2" -ForegroundColor Yellow
Write-Host " MATRIX SHA-256 HASH   : $MatrixHash" -ForegroundColor Cyan
Write-Host " ANVIL CHAIN 31337 TX  : $MintTx" -ForegroundColor Green
Write-Host "======================================================================" -ForegroundColor Cyan
'@ | Out-File -FilePath $LoaderFile -Encoding utf8 -Force

# Execute immediately
& $LoaderFile
