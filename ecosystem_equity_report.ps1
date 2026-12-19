# ==============================================================================
# SOVEREIGN ECOSYSTEM: EQUITY, LIQUIDITY & WEALTH LEDGER (PowerShell 5.1)
# ==============================================================================
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$ErrorActionPreference = "SilentlyContinue"

$Nodes = @(
    @{ Id = "31337"; Rpc = "http://127.0.0.1:31337" },
    @{ Id = "31334"; Rpc = "http://127.0.0.1:31334" }
)

$PoolContracts = @(
    @{ Chain = "31337"; Role = "1of1-Root";            Name = "RobDoe-1of1-Root";     Addr = "0x68cAd734a0ff70C35bEB2B6D76aB329B82BE8A30" },
    @{ Chain = "31337"; Role = "1of1-COM";             Name = "RobDoe-COM-1of1";      Addr = "0x848DEfD2C16C90562D0BDFc0b41492455b9a178c" },
    @{ Chain = "31337"; Role = "Protocol-Liquidity";   Name = "SovereignToken20";     Addr = "0xCf7Ed3AccA5a467e9e704C703E8D87F634fB0Fc9" },
    @{ Chain = "31337"; Role = "Registry-Reserve";     Name = "SovereignDomainRegV2"; Addr = "0xDc64a140Aa3E981100a9becA4E685f962f0cF6C9" },
    @{ Chain = "31337"; Role = "NFT-Vault";            Name = "RobDoeNFT";            Addr = "0x5FC8d32690cc91D4c39d9d3abcBD16989F875707" },
    @{ Chain = "31337"; Role = "Lattice-Pool";         Name = "SovereignLattice1155"; Addr = "0x0165878A594ca255338adfa4d48449f69242Eb8F" },
    @{ Chain = "31337"; Role = "Archive-Vault";        Name = "SovereignFullArchive"; Addr = "0xa513E6E4b8f2a923D98304ec87F64353C4D5C853" },
    @{ Chain = "31337"; Role = "Equilibrium-Engine";   Name = "SovereignEquilibrium"; Addr = "0x2279B7A0a67DB372996a5FaB50D91eAA73d2eBe6" },
    @{ Chain = "31334"; Role = "Protocol-Liquidity";   Name = "SovereignToken20";     Addr = "0xB7f8BC63BbcaD18155201308C8f3540b07f84F5e" },
    @{ Chain = "31334"; Role = "Registry-Reserve";     Name = "SovereignDomainRegV2"; Addr = "0xA51c1fc2f0D1a1b8494Ed1FE312d7C3a78Ed91C0" },
    @{ Chain = "31334"; Role = "NFT-Vault";            Name = "RobDoeNFT";            Addr = "0x0DCd1Bf9A1b36cE34237eEaFef220932846BCD82" },
    @{ Chain = "31334"; Role = "Lattice-Pool";         Name = "SovereignLattice1155"; Addr = "0x9A676e781A523b5d0C0e43731313A708CB607508" },
    @{ Chain = "31334"; Role = "Archive-Vault";        Name = "SovereignFullArchive"; Addr = "0x0B306BF915C4d645ff596e518fAf3F9669b97016" },
    @{ Chain = "31334"; Role = "Equilibrium-Engine";   Name = "SovereignEquilibrium"; Addr = "0x959922bE3CAee4b8Cd9a407cc3ac1C251C2007B1" }
)

$Wallets = @(
    @{ Label = "Treasury-Custody"; Addr = "0x84CA4aFC3F395ebc0b519680B546Cd604C9c2018" },
    @{ Label = "Deployer-Reserve"; Addr = "0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266" }
)

# 1. Fetch Live AUD & USD Reference Spot Price
$EthAud = [decimal]2419.11
$EthUsd = [decimal]1562.05
try {
    $spot = Invoke-RestMethod -Uri "https://coingecko.com" -TimeoutSec 5
    if ($spot.ethereum.aud) { $EthAud = [decimal]$spot.ethereum.aud }
    if ($spot.ethereum.usd) { $EthUsd = [decimal]$spot.ethereum.usd }
} catch {}

Write-Host "`n==========================================================================" -ForegroundColor Cyan
Write-Host " ROBDOENET SOVEREIGN ECOSYSTEM: EQUITY, LIQUIDITY & WEALTH LEDGER" -ForegroundColor Cyan
Write-Host (" Reference Spot Rate: `${0:N2} AUD / ETH | `${1:N2} USD / ETH" -f $EthAud, $EthUsd) -ForegroundColor Gray
Write-Host "==========================================================================" -ForegroundColor Cyan

# 2. Calculate Pool & Contract Liquidity
Write-Host "`n--- [1/3] ON-CHAIN POOL & CONTRACT LIQUIDITY (14 SOVEREIGN POOLS) ---" -ForegroundColor Yellow
[decimal]$PoolEthTotal = 0
$PoolLedger = @()

foreach ($p in $PoolContracts) {
    $rpc = if ($p.Chain -eq "31337") { "http://127.0.0.1:31337" } else { "http://127.0.0.1:31334" }
    $bal = [decimal](cast balance $p.Addr --ether --rpc-url $rpc)
    $PoolEthTotal += $bal
    $audVal = $bal * $EthAud

    $PoolLedger += [PSCustomObject]@{
        ChainId      = $p.Chain
        Role         = $p.Role
        Contract     = $p.Name
        Address      = $p.Addr
        NativeUnits  = $bal
        NotionalAUD  = [Math]::Round($audVal, 2)
    }
    Write-Host ("  Chain {0} | {1,-21} | {2:N4} units | `${3:N2} AUD" -f $p.Chain, $p.Name, $bal, $audVal) -ForegroundColor Green
}

# 3. Calculate Treasury & Deployer Equity
Write-Host "`n--- [2/3] TREASURY & CUSTODY WALLET EQUITY ACROSS CHAINS ---" -ForegroundColor Yellow
[decimal]$WalletEthTotal = 0
$WalletLedger = @()

foreach ($n in $Nodes) {
    foreach ($w in $Wallets) {
        $bal = [decimal](cast balance $w.Addr --ether --rpc-url $n.Rpc)
        $WalletEthTotal += $bal
        $audVal = $bal * $EthAud

        $WalletLedger += [PSCustomObject]@{
            ChainId     = $n.Id
            WalletRole  = $w.Label
            Address     = $w.Addr
            NativeUnits = $bal
            NotionalAUD = [Math]::Round($audVal, 2)
        }
        Write-Host ("  Chain {0} | {1,-21} | {2:N4} units | `${3:N2} AUD" -f $n.Id, $w.Label, $bal, $audVal) -ForegroundColor White
    }
}

# 4. Aggregate Balance Sheet & Export
$CombinedUnits = $PoolEthTotal + $WalletEthTotal
$PoolRatioPct  = if ($CombinedUnits -gt 0) { ($PoolEthTotal / $CombinedUnits) * 100 } else { 0 }
$WalletRatioPct = if ($CombinedUnits -gt 0) { ($WalletEthTotal / $CombinedUnits) * 100 } else { 0 }

$PoolNotionalAud     = $PoolEthTotal * $EthAud
$WalletNotionalAud   = $WalletEthTotal * $EthAud
$CombinedNotionalAud = $CombinedUnits * $EthAud
$CombinedNotionalUsd = $CombinedUnits * $EthUsd

Write-Host "`n--- [3/3] CONSOLIDATED ECOSYSTEM BALANCE SHEET ---" -ForegroundColor Cyan
Write-Host ("  Locked Pool Liquidity (14 Contracts) : {0:N4} ETH ({1:N2}%) -> `${2:N2} AUD" -f $PoolEthTotal, $PoolRatioPct, $PoolNotionalAud) -ForegroundColor Green
Write-Host ("  Treasury & Deployer Equity           : {0:N4} ETH ({1:N2}%) -> `${2:N2} AUD" -f $WalletEthTotal, $WalletRatioPct, $WalletNotionalAud) -ForegroundColor Green
Write-Host ("  Total On-Chain Ecosystem Units       : {0:N4} ETH (100.00%)" -f $CombinedUnits) -ForegroundColor Yellow
Write-Host ("  Notional Parity Valuation (AUD)      : `${0:N2} AUD" -f $CombinedNotionalAud) -ForegroundColor Yellow
Write-Host ("  Notional Parity Valuation (USD)      : `${0:N2} USD" -f $CombinedNotionalUsd) -ForegroundColor Yellow
Write-Host "  External Mainnet Market Liquidity    : `$0.00 AUD (Private Local Chain State - Requires Bridge/DEX Pair for Fiat Exit)" -ForegroundColor DarkGray

$BalanceSheet = [PSCustomObject]@{
    timestamp_utc            = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")
    jurisdiction_currency    = "AUD"
    reference_spot_eth_aud   = $EthAud
    reference_spot_eth_usd   = $EthUsd
    summary                  = @{
        pool_liquidity_units     = $PoolEthTotal
        pool_share_percent       = [Math]::Round($PoolRatioPct, 2)
        treasury_equity_units    = $WalletEthTotal
        treasury_share_percent   = [Math]::Round($WalletRatioPct, 2)
        total_ecosystem_units    = $CombinedUnits
        notional_parity_aud      = [Math]::Round($CombinedNotionalAud, 2)
        notional_parity_usd      = [Math]::Round($CombinedNotionalUsd, 2)
        external_fiat_liquid_aud = 0.00
    }
    pools                    = $PoolLedger
    wallets                  = $WalletLedger
}

$OutPath = ".\ROBDOENET_EQUITY_LIQUIDITY_REPORT.json"
$BalanceSheet | ConvertTo-Json -Depth 6 | Set-Content -Path $OutPath -Encoding UTF8
$Seal = (Get-FileHash -Path $OutPath -Algorithm SHA256).Hash

Write-Host "`n[SEALED] $OutPath" -ForegroundColor Green
Write-Host "[SHA256] $Seal`n" -ForegroundColor Yellow
