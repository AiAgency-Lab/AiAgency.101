#Requires -Version 5.1
param([int]$ProveTick = 0)
$ErrorActionPreference = "Stop"
$BaseDir = (Get-Location).Path
$PrimarySelfCustody = "0x84CA4aFC3F395ebc0b519680B546Cd604C9c2018"
$SecondSelfCustody  = "0xabf4e0A237E4632b1740fdBe118162aA33b4F5aD"
$CustodyLiteWallet  = "0x1AE2AF702063d304F8EBAC2153c91D79c62E381c"
$Led = Join-Path $BaseDir "hut_ea_ledger.jsonl"; $Xyo = Join-Path $BaseDir "xyo_bound_witness.json"
$SealOut = Join-Path $BaseDir "btree_root_seal.json"; $NftOut = Join-Path $BaseDir "erc721_metadata.json"; $MintOut = Join-Path $BaseDir "erc721_onchain_mint_payload.json"
function Get-Sha([string]$D) { $s = [Security.Cryptography.SHA256]::Create(); try { return ([BitConverter]::ToString($s.ComputeHash([Text.Encoding]::UTF8.GetBytes($D)))).Replace("-","").ToLower() } finally { $s.Dispose() } }
$Leaves = @(); $TickMap = @{}
if (Test-Path $Led) { foreach ($l in (Get-Content $Led)) { $e = $l | ConvertFrom-Json; $bw = if ($e.PSObject.Properties["xyo_bw"]) { $e.xyo_bw } else { "GENESIS-XYO" }; $lh = Get-Sha "$($e.tick)|$($e.hash)|$bw"; $TickMap[[int]$e.tick] = $Leaves.Count; $Leaves += $lh } }
if ($Leaves.Count -eq 0) { $Leaves += (Get-Sha "GENESIS::DIAMOND-HUT::BTREE") }
$Order = 4; $Depth = 0; $Levels = @(); $Levels += ,$Leaves; $Cur = $Leaves
while ($Cur.Count -gt 1) {
    $Depth++; $Next = @()
    for ($i = 0; $i -lt $Cur.Count; $i += $Order) { $End = [math]::Min($i + $Order - 1, $Cur.Count - 1); $Next += (Get-Sha "BTREE-NODE-D$Depth::$($Cur[$i..$End] -join '|')") }
    $Levels += ,$Next; $Cur = $Next
}
$BTreeRoot = $Cur[0]
if ($ProveTick -gt 0) {
    if (-not $TickMap.ContainsKey($ProveTick)) { Write-Host "[ERROR] Tick #$ProveTick not found." -ForegroundColor Red; exit 1 }
    $Idx = $TickMap[$ProveTick]; $LeafHash = $Leaves[$Idx]; $Recomp = $LeafHash; $Path = @()
    for ($d = 0; $d -lt $Depth; $d++) {
        $Lvl = $Levels[$d]; $GrpStart = [math]::Floor($Idx / $Order) * $Order; $GrpEnd = [math]::Min($GrpStart + $Order - 1, $Lvl.Count - 1)
        $Branch = $Lvl[$GrpStart..$GrpEnd]; $NextD = $d + 1; $Recomp = Get-Sha "BTREE-NODE-D$NextD::$($Branch -join '|')"
        $Path += [pscustomobject]@{ depth=$NextD; group_index=[math]::Floor($Idx / $Order); siblings=$Branch; node_hash=$Recomp }; $Idx = [math]::Floor($Idx / $Order)
    }
    ([pscustomobject]@{ tick=$ProveTick; leaf_hash=$LeafHash; computed_root=$Recomp; expected_root=$BTreeRoot; verified=($Recomp -eq $BTreeRoot); proof_path=$Path }) | ConvertTo-Json -Depth 5; exit 0
}
$XyoBw = if (Test-Path $Xyo) { (Get-Content $Xyo -Raw | ConvertFrom-Json).witness_hash } else { ("0" * 64) }
$GitCommit = "LOCAL_ONLY"
if (Get-Command git -ErrorAction SilentlyContinue) {
    if (-not (Test-Path (Join-Path $BaseDir ".git"))) { git init -q; git config user.name "DiamondHutOracle"; git config user.email "oracle@aiagency101.xyo" }
    $SealObj = [pscustomobject]@{ timestamp=(Get-Date).ToString("o"); resolves_to="aiagency101.xyo"; auto_mint_dns=$true; primary_vault=$PrimarySelfCustody; secondary_vault=$SecondSelfCustody; custody_lite=$CustodyLiteWallet; btree_root_hash=$BTreeRoot; xyo_witness_hash=$XyoBw }
    [IO.File]::WriteAllText($SealOut, ($SealObj | ConvertTo-Json -Depth 3), (New-Object Text.UTF8Encoding($false)))
    git add domain_minting_registry.json hut_ea.primary.json hut_ea.shadow.json hut_ea_ledger.jsonl xyo_bound_witness.json btree_root_seal.json DiamondHutOracleNFT.sol oracle_hut_72.ps1 multiverse_72day_oracle.ps1 seal_btree_git.ps1 2>$null
    git commit --allow-empty -q -m "SEAL::AIAGENCY101.XYO::$BTreeRoot"
    $GitCommit = (git rev-parse HEAD).Trim()
}
$NftMeta = [pscustomobject]@{
    name = "aiagency101.xyo // Diamond Hut Sovereign Seal #$($Leaves.Count)";
    description = "Web3 & Auto-Minted DNS Domain Registry resolving to aiagency101.xyo, anchored via Order-4 B-Tree Root and XYO Bound Witness.";
    external_url = "https://aiagency101.xyo";
    attributes = @(
        @{ trait_type = "Resolves To"; value = "aiagency101.xyo" },
        @{ trait_type = "DNS Auto-Mint"; value = "ENABLED (robdoe.com, robertdoe.pw, aiagency101.pw)" },
        @{ trait_type = "Self-Custody Vault 1"; value = $PrimarySelfCustody },
        @{ trait_type = "Self-Custody Vault 2"; value = $SecondSelfCustody },
        @{ trait_type = "Custody Lite Signer"; value = $CustodyLiteWallet },
        @{ trait_type = "B-Tree Root Hash"; value = "0x$BTreeRoot" },
        @{ trait_type = "XYO Bound Witness"; value = "0x$XyoBw" },
        @{ trait_type = "Git Commit Seal"; value = $GitCommit }
    )
}
$MetaCompact = $NftMeta | ConvertTo-Json -Compress -Depth 4
[IO.File]::WriteAllText($NftOut, ($NftMeta | ConvertTo-Json -Depth 4), (New-Object Text.UTF8Encoding($false)))
$B64Uri = "data:application/json;base64," + [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($MetaCompact))
$MintPayload = [pscustomobject]@{
    contract_file = "DiamondHutOracleNFT.sol";
    resolves_to = "aiagency101.xyo";
    auto_mint_dns = $true;
    method = "mintSeal(address,bytes32,bytes32,string,string)";
    args = [pscustomobject]@{ to = $PrimarySelfCustody; btreeRoot = "0x$BTreeRoot"; xyoWitnessHash = "0x$XyoBw"; gitCommit = $GitCommit; dataUri = $B64Uri }
}
[IO.File]::WriteAllText($MintOut, ($MintPayload | ConvertTo-Json -Depth 4), (New-Object Text.UTF8Encoding($false)))
if (Get-Command git -ErrorAction SilentlyContinue) { git add erc721_metadata.json erc721_onchain_mint_payload.json 2>$null; git commit --allow-empty -q -m "MINT-READY::AIAGENCY101.XYO::$BTreeRoot" }
Write-Host "================================================================================" -ForegroundColor DarkGray
Write-Host " DOMAIN MINTING + 3-WALLET CUSTODY + B-TREE GIT SEAL LOCKED" -ForegroundColor Green
Write-Host "  Resolves To       : aiagency101.xyo (Web3 Always Minted | DNS Auto-Mint: ON)" -ForegroundColor Cyan
Write-Host "  Self-Custody #1   : $PrimarySelfCustody" -ForegroundColor White
Write-Host "  Self-Custody #2   : $SecondSelfCustody" -ForegroundColor White
Write-Host "  Custody Lite      : $CustodyLiteWallet" -ForegroundColor Yellow
Write-Host "  B-Tree Root       : 0x$BTreeRoot" -ForegroundColor Green
Write-Host "  Git Commit        : $GitCommit" -ForegroundColor Magenta
Write-Host "================================================================================" -ForegroundColor DarkGray
