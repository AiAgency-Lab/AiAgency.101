#Requires -Version 5.1
$ErrorActionPreference = "Continue"
Write-Host "========================================================================================" -ForegroundColor DarkGray
Write-Host " GIT REFS (HEADS / TAGS / REMOTES) // C:\BITCOIN-ERC721" -ForegroundColor Cyan
Write-Host "========================================================================================" -ForegroundColor DarkGray
git show-ref
Write-Host "`n========================================================================================" -ForegroundColor DarkGray
Write-Host " COMMIT DAG TOPOLOGY (LAST 12 NODES)" -ForegroundColor Yellow
Write-Host "========================================================================================" -ForegroundColor DarkGray
git log --graph --oneline --decorate --all -n 12
Write-Host "`n========================================================================================" -ForegroundColor DarkGray
Write-Host " ORDER-4 B-TREE ROOT & WITNESS LEAVES" -ForegroundColor Green
Write-Host "========================================================================================" -ForegroundColor DarkGray
if (Test-Path .\btree_root_seal.json) { Get-Content .\btree_root_seal.json -Raw | Write-Host -ForegroundColor White }
if (Test-Path .\genesis_witness_cascade.json) {
    $c = Get-Content .\genesis_witness_cascade.json -Raw | ConvertFrom-Json
    $root = if ($c.PSObject.Properties["order4_btree_arcs_root"]) { $c.order4_btree_arcs_root } else { $c.order4_btree_root }
    Write-Host "  Active B-Tree Root : $root" -ForegroundColor Cyan
    Write-Host "  Leaf 1 [Sat/Atm]   : $($c.tier1_google_atm_arcs)" -ForegroundColor White
    Write-Host "  Leaf 2 [XYO Mesh]  : $($c.tier2_aiagency101_xyo_witness)" -ForegroundColor White
    Write-Host "  Leaf 3 [royal.uk]  : $($c.tier3_royal_uk_meta_witness.witness_hash)" -ForegroundColor White
    Write-Host "  COM5 Hardware Sig  : $($c.com5_hardware_sig)" -ForegroundColor Magenta
}
Write-Host "========================================================================================" -ForegroundColor DarkGray
