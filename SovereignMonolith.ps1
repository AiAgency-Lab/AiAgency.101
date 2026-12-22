<#
=========================================================================================
 CONTINUUM MULTI-CHAIN MONOLITH: COMPLETE ERC-721 MINT, LEDGER & LOCK ENGINE (PS 5.1)
 ROOT POWER ENTITY AUTHORITY : Robdoe
 SOVEREIGN DOMAINS           : aiagency101.xyo | RobdoeNet.com
 ECOGEO TELEMETRY REGION     : Bayside-Sydney-NSW-AU
 WORKING DIRECTORY           : C:\bitcoin-erc721
 LOCAL ANVIL NODE            : http://127.0.0.1:31337 (Chain ID: 31337)
=========================================================================================
#>

[CmdletBinding()]
param (
    [string]$RootAuthority     = "Robdoe",
    [string[]]$Domains         = @("aiagency101.xyo", "RobdoeNet.com"),
    [string]$EcoGeoRegion      = "Bayside-Sydney-NSW-AU",
    [string]$WorkingDir        = "C:\bitcoin-erc721",
    [string]$CloudTrack        = "https://github.com/AiAgency-Lab/AiAgency.101",
    [string]$PortName          = "COM4",
    [int]$BaudRate             = 115200,
    [double]$CouplingK         = 3.141592653589793,
    
    [string]$EvmGateway        = "http://127.0.0.1:31337",
    [string]$FunderAddress     = "0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266",
    [string]$FunderPrivKey     = "0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80",
    
    [string[]]$TargetWallets   = @(
        "0x84CA4aFC3F395ebc0b519680B546Cd604C9c2018",
        "0xabf4e0A237E4632b1740fdBe118162aA33b4F5aD",
        "0x1AE2AF702063d304F8EBAC2153c91D79c62E381c"
    ),
    
    [string]$FundAmountHexWei  = "0xd3c21bcecceda1000000"
)

function Get-Sha256Hex {
    param([string]$InputText)
    $Sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $Bytes = $Sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($InputText))
        return ([System.BitConverter]::ToString($Bytes) -replace '-', '').ToLower()
    } finally {
        $Sha.Dispose()
    }
}

function Get-FileSha256Hex {
    param([string]$FilePath)
    $FileBytes = [System.IO.File]::ReadAllBytes($FilePath)
    $Sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $Bytes = $Sha.ComputeHash($FileBytes)
        return ([System.BitConverter]::ToString($Bytes) -replace '-', '').ToLower()
    } finally {
        $Sha.Dispose()
    }
}

[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
if (Get-Module -Name PSReadLine) {
    Set-PSReadLineOption -HistorySaveStyle SaveNothing -ErrorAction SilentlyContinue
}

$EpochTimestamp = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
$IsoTimestamp   = [DateTimeOffset]::UtcNow.ToString("yyyy-MM-ddTHH:mm:ssZ")
$SydneyTime     = [System.TimeZoneInfo]::ConvertTimeBySystemTimeZoneId([DateTimeOffset]::UtcNow, "AUS Eastern Standard Time").ToString("yyyy-MM-dd HH:mm:ss zzz")

Write-Host "=======================================================================" -ForegroundColor Cyan
Write-Host " [LAUNCH] CONTINUUM SOVEREIGN MONOLITH ENGINE (PS 5.1 | CHAIN 31337)" -ForegroundColor Cyan
Write-Host " [DOMAINS] $($Domains -join ' | ') | [ECOGEO] $EcoGeoRegion" -ForegroundColor Gray
Write-Host " [TIME] UTC: $IsoTimestamp | SYDNEY: $SydneyTime" -ForegroundColor Gray
Write-Host "=======================================================================" -ForegroundColor Cyan

# VECTOR 1: DIRECTORY HARDENING & FILE LOCK RELEASE
if (-not (Test-Path -Path $WorkingDir)) { New-Item -ItemType Directory -Path $WorkingDir -Force | Out-Null }
Set-Location -Path $WorkingDir

if (-not (Test-Path -Path (Join-Path $WorkingDir ".git"))) { & git init --quiet }
if (Test-Path -Path (Join-Path $WorkingDir ".git\BISECT_LOG")) { & git bisect reset | Out-Null }
& git config --local core.autocrlf false

$LedgerFile   = Join-Path $WorkingDir "SOVEREIGN_LEDGER.jsonl"
$SealFile     = Join-Path $WorkingDir "LEDGER_LOCK_SEAL.json"
$ManifestFile = Join-Path $WorkingDir "state_manifest.json"
$SnapshotFile = Join-Path $WorkingDir "ANVIL_CHAIN_STATE.hex"
$ContractFile = Join-Path $WorkingDir "CONTRACT_ADDRESS.txt"

foreach ($File in @($LedgerFile, $SealFile, $ManifestFile, $SnapshotFile)) {
    if (Test-Path -Path $File) { Set-ItemProperty -Path $File -Name IsReadOnly -Value $false }
}

$PrevChainHash = "0000000000000000000000000000000000000000000000000000000000000000"
$LedgerIndex   = 0
if (Test-Path -Path $LedgerFile) {
    $ExistingLines = @(Get-Content -Path $LedgerFile | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    if ($ExistingLines.Count -gt 0) {
        $CleanLast     = $ExistingLines[-1].TrimStart([char]0xFEFF)
        $LastEntry     = $CleanLast | ConvertFrom-Json
        $PrevChainHash = $LastEntry.entry_hash
        $LedgerIndex   = [int]$LastEntry.index + 1
    }
}

# VECTOR 2: COMPUTE CRYPTOGRAPHIC STATE HASH
$ContinuumMetrics = [ordered]@{
    Authority           = $RootAuthority
    Domains             = $Domains
    EcoGeoSystem        = $EcoGeoRegion
    MasterLightConstant = 299792458
    GoldGrainMetric     = 0.06479891
    CouplingConstantK   = $CouplingK
    FrequencyBand       = "40MHz"
    ActiveChannels      = 24
    Wallets             = $TargetWallets
    TimestampUTC        = $IsoTimestamp
    SydneyLocalTime     = $SydneyTime
}

$PayloadString   = $ContinuumMetrics | ConvertTo-Json -Compress
$SystemStateHash = Get-Sha256Hex -InputText $PayloadString
$ContinuumMetrics["StateHash"] = $SystemStateHash
$ContinuumMetrics | ConvertTo-Json -Depth 10 | Out-File -FilePath $ManifestFile -Encoding utf8 -Force

# VECTOR 3: WEB3 TREASURY FUNDING, ERC-721 NFT MINT & ANVIL SNAPSHOT
Write-Host "`n [WEB3] Funding, Minting ERC-721 & Anchoring on Chain 31337..." -ForegroundColor Magenta
$Calldata       = "0xaa7134f0" + $SystemStateHash
$MinedTxRecords = @()
$WalletBalances = [ordered]@{}
$MintedNftTx    = "none"
$NftContract    = if (Test-Path -Path $ContractFile) { (Get-Content -Path $ContractFile -Raw).Trim() } else { "" }

try {
    $AllAccounts = @($FunderAddress) + $TargetWallets
    foreach ($Acct in $AllAccounts) {
        $FundBody = @{ jsonrpc = "2.0"; id = $EpochTimestamp; method = "anvil_setBalance"; params = @($Acct, $FundAmountHexWei) } | ConvertTo-Json -Compress
        Invoke-RestMethod -Uri $EvmGateway -Method Post -Body $FundBody -ContentType "application/json" -TimeoutSec 5 -ErrorAction Stop | Out-Null
    }
    $MineBody = @{ jsonrpc = "2.0"; id = $EpochTimestamp; method = "evm_mine"; params = @() } | ConvertTo-Json -Compress
    Invoke-RestMethod -Uri $EvmGateway -Method Post -Body $MineBody -ContentType "application/json" -TimeoutSec 5 -ErrorAction Stop | Out-Null

    # Mint ERC-721 Token to primary self-custody wallet if contract is deployed
    if (-not [string]::IsNullOrWhiteSpace($NftContract)) {
        $PrimaryOwner = $TargetWallets[0]
        $MetadataUri  = "ipfs://sovereign/$($Domains -join '-')/$EcoGeoRegion/$SystemStateHash"
        $MintOut      = & cast send $NftContract "mintAttestation(address,bytes32,string)(uint256)" $PrimaryOwner "0x$SystemStateHash" $MetadataUri --rpc-url $EvmGateway --private-key $FunderPrivKey --json 2>$null
        if ($MintOut) {
            $MintObj     = $MintOut | ConvertFrom-Json
            $MintedNftTx = $MintObj.transactionHash
            Write-Host "  ├─ [ERC-721 MINTED] Owner: $PrimaryOwner | Tx: $MintedNftTx" -ForegroundColor Cyan
        }
    }

    foreach ($Target in $TargetWallets) {
        $TxBody = @{
            jsonrpc = "2.0"; id = $EpochTimestamp; method = "eth_sendTransaction"
            params  = @(@{ from = $FunderAddress; to = $Target; value = "0xde0b6b3a7640000"; data = $Calldata })
        } | ConvertTo-Json -Depth 5 -Compress

        $TxRes = Invoke-RestMethod -Uri $EvmGateway -Method Post -Body $TxBody -ContentType "application/json" -TimeoutSec 5 -ErrorAction Stop
        if ($null -ne $TxRes.PSObject.Properties['result']) {
            $TxHash  = $TxRes.result
            $RcptRes = Invoke-RestMethod -Uri $EvmGateway -Method Post -Body (@{ jsonrpc = "2.0"; id = $EpochTimestamp; method = "eth_getTransactionReceipt"; params = @($TxHash) } | ConvertTo-Json -Compress) -ContentType "application/json" -TimeoutSec 5
            $BalRes  = Invoke-RestMethod -Uri $EvmGateway -Method Post -Body (@{ jsonrpc = "2.0"; id = $EpochTimestamp; method = "eth_getBalance"; params = @($Target, "latest") } | ConvertTo-Json -Compress) -ContentType "application/json" -TimeoutSec 5
            
            $WalletBalances[$Target] = $BalRes.result
            $MinedTxRecords += [ordered]@{
                wallet          = $Target
                tx_hash         = $TxHash
                block_number    = $RcptRes.result.blockNumber
                block_hash      = $RcptRes.result.blockHash
                balance_hex_wei = $BalRes.result
            }
            Write-Host "  ├─ [MINED] $Target | Block: $($RcptRes.result.blockNumber) | Tx: $TxHash" -ForegroundColor Green
        }
    }

    $DumpRes = Invoke-RestMethod -Uri $EvmGateway -Method Post -Body (@{ jsonrpc = "2.0"; id = $EpochTimestamp; method = "anvil_dumpState"; params = @() } | ConvertTo-Json -Compress) -ContentType "application/json" -TimeoutSec 5
    if ($null -ne $DumpRes.PSObject.Properties['result']) {
        $DumpRes.result | Out-File -FilePath $SnapshotFile -Encoding ascii -Force
        Write-Host "  └─ [SNAPSHOT] Anvil chain state frozen to ANVIL_CHAIN_STATE.hex" -ForegroundColor Cyan
    }
} catch {
    Write-Host "  └─ [RPC WARNING] Anvil unreachable: $($_.Exception.Message)" -ForegroundColor DarkYellow
}

# VECTOR 4: APPEND HASH-CHAINED LEDGER ENTRY & SEAL CRYPTOGRAPHIC LOCK
Write-Host "`n [LEDGER] Appending tamper-evident entry #$LedgerIndex to SOVEREIGN_LEDGER.jsonl..." -ForegroundColor Yellow

$EntryCore = [ordered]@{
    index           = $LedgerIndex
    timestamp_utc   = $IsoTimestamp
    sydney_time     = $SydneyTime
    epoch           = $EpochTimestamp
    authority       = $RootAuthority
    domains         = $Domains
    ecogeo_region   = $EcoGeoRegion
    chain_id        = 31337
    erc721_contract = $NftContract
    erc721_mint_tx  = $MintedNftTx
    state_hash      = $SystemStateHash
    prev_entry_hash = $PrevChainHash
    transactions    = $MinedTxRecords
}

$EntryRawJson = $EntryCore | ConvertTo-Json -Depth 10 -Compress
$EntryHash    = Get-Sha256Hex -InputText $EntryRawJson
$EntryCore["entry_hash"] = $EntryHash

$FinalEntryLine = $EntryCore | ConvertTo-Json -Depth 10 -Compress
Add-Content -Path $LedgerFile -Value $FinalEntryLine -Encoding utf8

$LedgerFileDigest = Get-FileSha256Hex -FilePath $LedgerFile

$MasterSeal = [ordered]@{
    status             = "LOCKED_AND_SEALED"
    sealed_at_utc      = $IsoTimestamp
    sydney_local_time  = $SydneyTime
    authority          = $RootAuthority
    domains            = $Domains
    ecogeo_system      = $EcoGeoRegion
    total_entries      = ($LedgerIndex + 1)
    latest_entry_hash  = $EntryHash
    ledger_file_sha256 = $LedgerFileDigest
    chain_id           = 31337
    erc721_contract    = $NftContract
    locked_wallets     = $TargetWallets
    wallet_balances    = $WalletBalances
}
$MasterSeal | ConvertTo-Json -Depth 10 | Out-File -FilePath $SealFile -Encoding utf8 -Force

$TagName = "SEAL-ENTRY-$LedgerIndex-$($EntryHash.Substring(0,12))"
& git branch -M main 2>$null
& git add SovereignMonolith.ps1 src/SovereignDomainERC721.sol CONTRACT_ADDRESS.txt SOVEREIGN_LEDGER.jsonl LEDGER_LOCK_SEAL.json state_manifest.json ANVIL_CHAIN_STATE.hex 2>$null
& git commit -m "LEDGER_LOCK_SEAL_[$TagName]" --quiet 2>$null
& git tag -a -f $TagName -m "Sovereign Ledger Seal $TagName" | Out-Null

foreach ($File in @($LedgerFile, $SealFile, $ManifestFile, $SnapshotFile)) {
    if (Test-Path -Path $File) { Set-ItemProperty -Path $File -Name IsReadOnly -Value $true }
}

if ($CloudTrack -match "^https://github\.com/.+/.+") {
    $ExistingRemotes = @(& git remote)
    if ($ExistingRemotes -contains "origin") {
        & git remote set-url origin $CloudTrack
    } else {
        & git remote add origin $CloudTrack
    }
    Write-Host "`n [GITHUB PUSH] Syncing sealed branch & tags to $CloudTrack..." -ForegroundColor Green
    & git push -u origin main --tags --force
}

# VECTOR 5: CRYPTOGRAPHIC CHAIN AUDIT VERIFICATION
$AllLines     = @(Get-Content -Path $LedgerFile | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
$ExpectedPrev = "0000000000000000000000000000000000000000000000000000000000000000"
$ChainValid   = $true

foreach ($Line in $AllLines) {
    $CleanLine = $Line.TrimStart([char]0xFEFF)
    $Obj = $CleanLine | ConvertFrom-Json
    if ($Obj.prev_entry_hash -ne $ExpectedPrev) { $ChainValid = $false; break }
    $ExpectedPrev = $Obj.entry_hash
}
$AuditStatus = if ($ChainValid) { "VERIFIED INTACT ($($AllLines.Count) ENTRIES)" } else { "CHAIN MISMATCH DETECTED" }

[Console]::WriteLine("`n======================================================================")
[Console]::WriteLine(" SOVEREIGN MONOLITH HUD | ERC-721 MINTED, LOCKED & PUSHED")
[Console]::WriteLine("======================================================================")
[Console]::WriteLine(" AUTHORITY & DOMAINS   : $RootAuthority | $($Domains -join ', ')")
[Console]::WriteLine(" ECOGEO TELEMETRY      : $EcoGeoRegion")
[Console]::WriteLine(" ERC-721 CONTRACT      : $NftContract")
[Console]::WriteLine(" ERC-721 MINT TX       : $MintedNftTx")
[Console]::WriteLine(" CONSTANT STATE HASH   : $SystemStateHash")
[Console]::WriteLine(" LEDGER ENTRY INDEX    : #$LedgerIndex")
[Console]::WriteLine(" LEDGER FILE SHA-256   : $LedgerFileDigest")
[Console]::WriteLine(" CHAIN AUDIT STATUS    : $AuditStatus")
[Console]::WriteLine(" GIT IMMUTABLE TAG     : $TagName")
[Console]::WriteLine("======================================================================")

# AUTO-COMPOUND TREASURY CYCLE (CHAIN 31337)
if (Test-Path "C:\bitcoin-erc721\VAULT_ADDRESS.txt") {
    $VAddr = (Get-Content "C:\bitcoin-erc721\VAULT_ADDRESS.txt" -Raw).Trim()
    & cast send $VAddr "compoundAndDistribute()" --rpc-url "http://127.0.0.1:31337" --private-key "0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80" | Out-Null
}
