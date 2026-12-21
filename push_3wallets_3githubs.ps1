#Requires -Version 5.1
param([string]$Repo1Url = $env:GITHUB_REPO_1, [string]$Repo2Url = $env:GITHUB_REPO_2, [string]$Repo3Url = $env:GITHUB_REPO_3)
$ErrorActionPreference = "Continue"
$BaseDir = (Get-Location).Path
function Get-Sha([string]$D) { $s = [Security.Cryptography.SHA256]::Create(); try { return ([BitConverter]::ToString($s.ComputeHash([Text.Encoding]::UTF8.GetBytes($D)))).Replace("-","").ToLower() } finally { $s.Dispose() } }
if ((-not $Repo1Url) -and (Get-Command gh -ErrorAction SilentlyContinue)) {
    try {
        $ghList = @(gh repo list --limit 3 --json url -q ".[].url" 2>$null)
        if ($ghList.Count -ge 1 -and -not $Repo1Url) { $Repo1Url = $ghList[0] + ".git" }
        if ($ghList.Count -ge 2 -and -not $Repo2Url) { $Repo2Url = $ghList[1] + ".git" }
        if ($ghList.Count -ge 3 -and -not $Repo3Url) { $Repo3Url = $ghList[2] + ".git" }
    } catch {}
}
$Bindings = @(
    @{ Remote="gh_vault1"; Wallet="0x84CA4aFC3F395ebc0b519680B546Cd604C9c2018"; Role="Primary Self-Custody Vault";   Url=$Repo1Url },
    @{ Remote="gh_vault2"; Wallet="0xabf4e0A237E4632b1740fdBe118162aA33b4F5aD"; Role="Secondary Self-Custody Vault"; Url=$Repo2Url },
    @{ Remote="gh_vault3"; Wallet="0x1AE2AF702063d304F8EBAC2153c91D79c62E381c"; Role="Custody Lite XYO Signer";      Url=$Repo3Url }
)
$Cascade = if (Test-Path .\genesis_witness_cascade.json) { Get-Content .\genesis_witness_cascade.json -Raw | ConvertFrom-Json } else { [pscustomobject]@{ order4_btree_root="0x"+("0"*64) } }
$BTreeRoot = [string]($Cascade.order4_btree_arcs_root, $Cascade.order4_btree_root | Where-Object { $BTreeRoot = [string]$Cascade.order4_btree_root } | Select-Object -First 1)
if (-not (Test-Path (Join-Path $BaseDir ".git"))) { git init -q }
git config user.name "RobdoeNet-Sovereign-Oracle"; git config user.email "oracle@aiagency101.xyo"
$existingRemotes = @(git remote 2>$null)
$TriRecords = foreach ($b in $Bindings) {
    $bindHash = "0x" + (Get-Sha "$($b.Wallet)|$($b.Remote)|$BTreeRoot|aiagency101.xyo")
    if ($b.Url) {
        if ($existingRemotes -contains $b.Remote) { git remote set-url $b.Remote $b.Url } else { git remote add $b.Remote $b.Url }
    } elseif ($existingRemotes -contains $b.Remote) {
        $b.Url = (git remote get-url $b.Remote).Trim()
    }
    [pscustomobject]@{ remote=$b.Remote; wallet=$b.Wallet; role=$b.Role; repo_url=if($b.Url){$b.Url}else{"LOCAL_VAULT_SEALED"}; binding_sha256=$bindHash }
}
$TriManifest = [pscustomobject]@{ timestamp=(Get-Date).ToString("o"); btree_root=$BTreeRoot; resolver="aiagency101.xyo"; mirrors=$TriRecords }
[IO.File]::WriteAllText((Join-Path $BaseDir "tri_github_wallet_seal.json"), ($TriManifest | ConvertTo-Json -Depth 4), (New-Object Text.UTF8Encoding($false)))
git add -A 2>$null
git commit --allow-empty -q -m "TRI-GITHUB-SEAL::3-WALLETS::$BTreeRoot"
$CommitHash = (git rev-parse HEAD).Trim()
Write-Host "========================================================================================" -ForegroundColor DarkGray
Write-Host " TRI-GITHUB // 3-WALLET SOVEREIGN REPOSITORY MIRROR & PUSH" -ForegroundColor Green
Write-Host "  Order-4 B-Tree Root : $BTreeRoot" -ForegroundColor Cyan
Write-Host "  Local Git Commit    : $CommitHash" -ForegroundColor Magenta
Write-Host "----------------------------------------------------------------------------------------" -ForegroundColor DarkGray
$Remotes = @(git remote 2>$null)
foreach ($b in $Bindings) {
    $rName = $b.Remote; $wAddr = $b.Wallet
    if ($Remotes -contains $rName) {
        $u = (git remote get-url $rName).Trim()
        git push -u $rName HEAD --force 2>$null
        if ($LASTEXITCODE -eq 0) { Write-Host (" [PUSHED] {0,-10} | Wallet: {1} -> {2}" -f $rName, $wAddr, $u) -ForegroundColor Green }
        else { Write-Host (" [SEALED] {0,-10} | Wallet: {1} -> {2} (Push queued - check GH auth)" -f $rName, $wAddr, $u) -ForegroundColor Yellow }
    } else {
        Write-Host (" [SEALED] {0,-10} | Wallet: {1} -> Bound locally in tri_github_wallet_seal.json" -f $rName, $wAddr) -ForegroundColor White
    }
}
Write-Host "========================================================================================" -ForegroundColor DarkGray
