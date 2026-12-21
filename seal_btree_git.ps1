#Requires -Version 5.1
$ErrorActionPreference = "Stop"
$BaseDir = (Get-Location).Path
$Led = Join-Path $BaseDir "hut_ea_ledger.jsonl"; $Xyo = Join-Path $BaseDir "xyo_bound_witness.json"; $SealOut = Join-Path $BaseDir "btree_root_seal.json"
function Get-Sha([string]$D) { $s = [Security.Cryptography.SHA256]::Create(); try { return ([BitConverter]::ToString($s.ComputeHash([Text.Encoding]::UTF8.GetBytes($D)))).Replace("-","").ToLower() } finally { $s.Dispose() } }
$Leaves = @()
if (Test-Path $Led) { foreach ($l in (Get-Content $Led)) { $e = $l | ConvertFrom-Json; $bw = if ($e.PSObject.Properties["xyo_bw"]) { $e.xyo_bw } else { "GENESIS-XYO" }; $Leaves += (Get-Sha "$($e.tick)|$($e.hash)|$bw") } }
if ($Leaves.Count -eq 0) { $Leaves += (Get-Sha "GENESIS::DIAMOND-HUT::BTREE") }
$Order = 4; $Depth = 0; $Level = $Leaves
while ($Level.Count -gt 1) {
    $Depth++; $Next = @()
    for ($i = 0; $i -lt $Level.Count; $i += $Order) {
        $End = [math]::Min($i + $Order - 1, $Level.Count - 1)
        $Chunk = ($Level[$i..$End]) -join "|"
        $Next += (Get-Sha "BTREE-NODE-D$Depth::$Chunk")
    }
    $Level = $Next
}
$BTreeRoot = $Level[0]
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
Write-Host "================================================================================" -ForegroundColor DarkGray
Write-Host " B-TREE MERKLE ROOT + GIT CRYPTOGRAPHIC SEAL LOCKED" -ForegroundColor Green
Write-Host "  B-Tree Order : $Order (4-Way Balanced) | Depth: $Depth | Leaves: $($Leaves.Count)" -ForegroundColor White
Write-Host "  B-Tree Root  : $BTreeRoot" -ForegroundColor Cyan
Write-Host "  XYO Witness  : $XyoBw" -ForegroundColor Yellow
Write-Host "  Git Commit   : $GitCommit" -ForegroundColor Magenta
Write-Host "================================================================================" -ForegroundColor DarkGray
