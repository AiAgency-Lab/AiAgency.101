# ==============================================================================
# DEEP EVM STATE, OPCODE DISASSEMBLY & POOL AGGREGATE PROOF (PowerShell 5.1)
# ==============================================================================
$ErrorActionPreference = "SilentlyContinue"

$Nodes = @(
    @{ Id = "31337"; Rpc = "http://127.0.0.1:31337" },
    @{ Id = "31334"; Rpc = "http://127.0.0.1:31334" }
)

$AllContracts = @(
    @{ Chain = "31337"; Name = "RobDoe-1of1-Root";     Addr = "0x68cAd734a0ff70C35bEB2B6D76aB329B82BE8A30" },
    @{ Chain = "31337"; Name = "RobDoe-COM-1of1";      Addr = "0x848DEfD2C16C90562D0BDFc0b41492455b9a178c" },
    @{ Chain = "31337"; Name = "SovereignToken20";     Addr = "0xCf7Ed3AccA5a467e9e704C703E8D87F634fB0Fc9" },
    @{ Chain = "31337"; Name = "SovereignDomainRegV2"; Addr = "0xDc64a140Aa3E981100a9becA4E685f962f0cF6C9" },
    @{ Chain = "31337"; Name = "RobDoeNFT";            Addr = "0x5FC8d32690cc91D4c39d9d3abcBD16989F875707" },
    @{ Chain = "31337"; Name = "SovereignLattice1155"; Addr = "0x0165878A594ca255338adfa4d48449f69242Eb8F" },
    @{ Chain = "31337"; Name = "SovereignFullArchive"; Addr = "0xa513E6E4b8f2a923D98304ec87F64353C4D5C853" },
    @{ Chain = "31337"; Name = "SovereignEquilibrium"; Addr = "0x2279B7A0a67DB372996a5FaB50D91eAA73d2eBe6" },
    @{ Chain = "31334"; Name = "SovereignToken20";     Addr = "0xB7f8BC63BbcaD18155201308C8f3540b07f84F5e" },
    @{ Chain = "31334"; Name = "SovereignDomainRegV2"; Addr = "0xA51c1fc2f0D1a1b8494Ed1FE312d7C3a78Ed91C0" },
    @{ Chain = "31334"; Name = "RobDoeNFT";            Addr = "0x0DCd1Bf9A1b36cE34237eEaFef220932846BCD82" },
    @{ Chain = "31334"; Name = "SovereignLattice1155"; Addr = "0x9A676e781A523b5d0C0e43731313A708CB607508" },
    @{ Chain = "31334"; Name = "SovereignFullArchive"; Addr = "0x0B306BF915C4d645ff596e518fAf3F9669b97016" },
    @{ Chain = "31334"; Name = "SovereignEquilibrium"; Addr = "0x959922bE3CAee4b8Cd9a407cc3ac1C251C2007B1" }
)

Write-Host "`n=== [1/4] CHAIN CONSENSUS, BLOCK HASHES & STATE ROOTS ===" -ForegroundColor Cyan
$ChainFacts = @()
foreach ($n in $Nodes) {
    $cid      = cast chain-id --rpc-url $n.Rpc
    $blkNum   = cast block-number --rpc-url $n.Rpc
    $gasPrice = cast gas-price --rpc-url $n.Rpc
    $blkJson  = cast block latest --json --rpc-url $n.Rpc | ConvertFrom-Json

    Write-Host "`nChain ID $cid ($($n.Rpc))" -ForegroundColor Yellow
    Write-Host "  Latest Block : #$blkNum" -ForegroundColor White
    Write-Host "  Block Hash   : $($blkJson.hash)" -ForegroundColor Green
    Write-Host "  State Root   : $($blkJson.stateRoot)" -ForegroundColor Green
    Write-Host "  Gas Price    : $gasPrice wei" -ForegroundColor Gray

    $ChainFacts += [PSCustomObject]@{
        chain_id     = $cid
        rpc_url      = $n.Rpc
        block_number = $blkNum
        block_hash   = $blkJson.hash
        state_root   = $blkJson.stateRoot
        gas_price    = $gasPrice
    }
}

Write-Host "`n=== [2/4] EVM BYTECODE OPCODE DISASSEMBLY & FINGERPRINT ===" -ForegroundColor Cyan
$SampleCode = cast code "0x2279B7A0a67DB372996a5FaB50D91eAA73d2eBe6" --rpc-url "http://127.0.0.1:31337"
$Opcodes    = cast disassemble $SampleCode
$OpCount    = ($Opcodes | Measure-Object).Count
$ByteSize   = ($SampleCode.Length - 2) / 2
$CodeKeccak = cast keccak $SampleCode

Write-Host "  Runtime Bytecode Size : $ByteSize bytes" -ForegroundColor White
Write-Host "  Total EVM Opcodes     : $OpCount instructions" -ForegroundColor Green
Write-Host "  Keccak-256 Digest     : $CodeKeccak" -ForegroundColor Yellow
Write-Host "  Entry Opcodes (First 8 lines):" -ForegroundColor Gray
$Opcodes | Select-Object -First 8 | ForEach-Object { Write-Host "    $_" -ForegroundColor DarkGray }

Write-Host "`n=== [3/4] AGGREGATE POOL & TREASURY LIQUIDITY TOTALS ===" -ForegroundColor Cyan
[decimal]$TotalPoolEth = 0
[decimal]$TotalDeployerEth = 0

foreach ($n in $Nodes) {
    $dBal = [decimal](cast balance "0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266" --ether --rpc-url $n.Rpc)
    $tBal = [decimal](cast balance "0x84CA4aFC3F395ebc0b519680B546Cd604C9c2018" --ether --rpc-url $n.Rpc)
    $TotalDeployerEth += ($dBal + $tBal)
    Write-Host ("  Chain {0} -> Deployer: {1:N4} ETH | Treasury (0x84CA...): {2:N4} ETH" -f $n.Id, $dBal, $tBal) -ForegroundColor White
}

foreach ($c in $AllContracts) {
    $rpc = if ($c.Chain -eq "31337") { "http://127.0.0.1:31337" } else { "http://127.0.0.1:31334" }
    $bal = [decimal](cast balance $c.Addr --ether --rpc-url $rpc)
    $TotalPoolEth += $bal
}

Write-Host ("  Total Contract Pool Reserves (14 Contracts) : {0:N4} ETH" -f $TotalPoolEth) -ForegroundColor Green
Write-Host ("  Total Wallet Reserves (Deployer + Treasury) : {0:N4} ETH" -f $TotalDeployerEth) -ForegroundColor Green
Write-Host ("  Combined Ecosystem Native Liquidity         : {0:N4} ETH" -f ($TotalPoolEth + $TotalDeployerEth)) -ForegroundColor Yellow

Write-Host "`n=== [4/4] EXPORTING DEEP EVM FACT SHEET ===" -ForegroundColor Cyan
$DeepReport = [PSCustomObject]@{
    timestamp_utc         = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")
    chains                = $ChainFacts
    bytecode_fingerprint  = @{
        size_bytes        = $ByteSize
        opcode_count      = $OpCount
        keccak256         = $CodeKeccak
    }
    liquidity_summary_eth = @{
        contract_pools_total = $TotalPoolEth
        wallets_total        = $TotalDeployerEth
        combined_total       = ($TotalPoolEth + $TotalDeployerEth)
    }
}

$OutFile = ".\deep_evm_proof.json"
$DeepReport | ConvertTo-Json -Depth 6 | Set-Content -Path $OutFile -Encoding UTF8
$Sha256 = (Get-FileHash -Path $OutFile -Algorithm SHA256).Hash

Write-Host "  Saved -> $OutFile" -ForegroundColor Green
Write-Host "  SHA-256 -> $Sha256`n" -ForegroundColor Yellow
