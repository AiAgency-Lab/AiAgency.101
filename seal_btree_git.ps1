#Requires -Version 5.1
param([int]$ProveTick = 0)
$ErrorActionPreference = "Stop"
$BaseDir = (Get-Location).Path
$Wallet = "0x1ae2af702063d304f8ebac2153c91d79c62e381c"
$Led = Join-Path $BaseDir "hut_ea_ledger.jsonl"; $Xyo = Join-Path $BaseDir "xyo_bound_witness.json"
$SealOut = Join-Path $BaseDir "btree_root_seal.json"; $NftOut = Join-Path $BaseDir "erc721_metadata.json"
function Get-Sha([string]$D) { $s = [Security.Cryptography.SHA256]::Create(); try { return ([BitConverter]::ToString($s.ComputeHash([Text.Encoding]::UTF8.GetBytes($D)))).Replace("-","").ToLower() } finally { $s.Dispose() } }
$Leaves = @(); $TickMap = @{}
if (Test-Path $Led) { foreach ($l in (Get-Content $Led)) { $e = $l | ConvertFrom-Json; $bw = if ($e.PSObject.Properties["xyo_bw"]) { $e.xyo_bw } else { "GENESIS-XYO" }; $lh = Get-Sha "$($e.tick)|$($e.hash)|$bw"; $TickMap[[int]$e.tick] = $Leaves.Count; $Leaves += $lh } }
if ($Leaves.Count -eq 0) { $Leaves += (Get-Sha "GENESIS::DIAMOND-HUT::BTREE") }
$Order = 4; $Depth = 0; $Levels = @(); $Levels += ,$Leaves; $Cur = $Leaves
while ($Cur.Count -gt 1) {
    $Depth++; $Next = @()
    for ($i = 0; $i -lt $Cur.Count; $i += $Order) {
        $End = [math]::Min($i + $Order - 1, $Cur.Count - 1)
        $Next += (Get-Sha "BTREE-NODE-D$Depth::$($Cur[$i..$End] -join '|')")
    }
    $Levels += ,$Next; $Cur = $Next
}
$BTreeRoot = $Cur[0]
if ($ProveTick -gt 0) {
    if (-not $TickMap.ContainsKey($ProveTick)) { Write-Host "[ERROR] Tick #$ProveTick not found in ledger." -ForegroundColor Red; exit 1 }
    $Idx = $TickMap[$ProveTick]; $LeafHash = $Leaves[$Idx]; $Recomp = $LeafHash; $Path = @()
    for ($d = 0; $d -lt $Depth; $d++) {
        $Lvl = $Levels[$d]; $GrpStart = [math]::Floor($Idx / $Order) * $Order; $GrpEnd = [math]::Min($GrpStart + $Order - 1, $Lvl.Count - 1)
        $Branch = $Lvl[$GrpStart..$GrpEnd]; $NextD = $d + 1
        $Recomp = Get-Sha "BTREE-NODE-D$NextD::$($Branch -join '|')"
        $Path += [pscustomobject]@{ depth=$NextD; group_index=[math]::Floor($Idx / $Order); siblings=$Branch; node_hash=$Recomp }
        $Idx = [math]::Floor($Idx / $Order)
    }
    $Valid = ($Recomp -eq $BTreeRoot)
    ([pscustomobject]@{ tick=$ProveTick; leaf_hash=$LeafHash; computed_root=$Recomp; expected_root=$BTreeRoot; verified=$Valid; proof_path=$Path }) | ConvertTo-Json -Depth 5
    exit 0
}
$XyoBw = if (Test-Path $Xyo) { (Get-Content $Xyo -Raw | ConvertFrom-Json).witness_hash } else { "NONE" }
$GitCommit = "GIT_NOT_FOUND"
if (Get-Command git -ErrorAction SilentlyContinue) {
    if (-not (Test-Path (Join-Path $BaseDir ".git"))) { git init -q; git config user.name "DiamondHutOracle"; git config user.email "oracle@aiagency101.xyo" }
    $SealObj = [pscustomobject]@{ timestamp=(Get-Date).ToString("o"); btree_order=$Order; btree_depth=$Depth; leaf_count=$Leaves.Count; btree_root_hash=$BTreeRoot; xyo_witness_hash=$XyoBw }
    [IO.File]::WriteAllText($SealOut, ($SealObj | ConvertTo-Json -Depth 3), (New-Object Text.UTF8Encoding($false)))
    git add hut_ea.primary.json hut_ea.shadow.json hut_ea_ledger.jsonl xyo_bound_witness.json btree_root_seal.json oracle_hut_72.ps1 seal_btree_git.ps1 2>$null
    git commit --allow-empty -q -m "SEAL::BTREE-ROOT::$BTreeRoot"
    $GitCommit = (git rev-parse HEAD).Trim()
}
$NftMeta = [pscustomobject]@{
    name = "Diamond Hut Sovereign Oracle Seal #$($Leaves.Count)";
    description = "ENGINE-5D Elemental Quartz Lattice anchored via Order-4 B-Tree Merkle Root, XYO Bound Witness, and Git Commit Seal.";
    external_url = "https://aiagency101.pw";
    attributes = @(
        @{ trait_type = "Sovereign Wallet"; value = $Wallet },
        @{ trait_type = "B-Tree Root Hash"; value = $BTreeRoot },
        @{ trait_type = "XYO Bound Witness"; value = $XyoBw },
        @{ trait_type = "Git Commit Seal"; value = $GitCommit },
        @{ trait_type = "B-Tree Depth / Leaves"; value = "Depth $Depth / $($Leaves.Count) Leaves" },
        @{ trait_type = "Mesh Coordinates"; value = "robdoe.com(0,0,0) -> aiagency101.xyo(1,1,0)" }
    )
}
[IO.File]::WriteAllText($NftOut, ($NftMeta | ConvertTo-Json -Depth 4), (New-Object Text.UTF8Encoding($false)))
if (Get-Command git -ErrorAction SilentlyContinue) { git add erc721_metadata.json 2>$null; git commit --allow-empty -q -m "ERC721-META::$BTreeRoot" }
Write-Host "================================================================================" -ForegroundColor DarkGray
Write-Host " B-TREE MERKLE ROOT + GIT SEAL + ERC-721 METADATA LOCKED" -ForegroundColor Green
Write-Host "  B-Tree Root  : $BTreeRoot (Leaves: $($Leaves.Count) | Depth: $Depth)" -ForegroundColor Cyan
Write-Host "  XYO Witness  : $XyoBw" -ForegroundColor Yellow
Write-Host "  Git Commit   : $GitCommit" -ForegroundColor Magenta
Write-Host "  ERC-721 JSON : $NftOut" -ForegroundColor White
Write-Host "================================================================================" -ForegroundColor DarkGray
