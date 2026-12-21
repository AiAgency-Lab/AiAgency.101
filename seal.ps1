param(
    [string]$EthAddress  = "",
    [string]$SolAddress  = "",
    [string]$HypeAddress = "",
    [switch]$PushGit
)

[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
Set-Location "C:\bitcoin-erc721"

function Get-Sha256String {
    param([string]$InputText)
    $sha = [System.Security.Cryptography.SHA256]::Create()
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($InputText)
    $hash = $sha.ComputeHash($bytes)
    return ([BitConverter]::ToString($hash) -replace '-', '').ToLower()
}

Write-Host "`n============================================================" -ForegroundColor DarkCyan
Write-Host "  ROBDOENET CRYPTOGRAPHIC BANK & ON-CHAIN PIPELINE (PS 5.1)" -ForegroundColor Cyan
Write-Host "============================================================" -ForegroundColor DarkCyan

# --- STEP 1: OPTIONAL DIRECT ON-CHAIN RPC QUERIES ---
$OnChainBalances = @{}
if ($EthAddress -ne "") {
    try {
        $EthBody = '{"jsonrpc":"2.0","method":"eth_getBalance","params":["' + $EthAddress + '","latest"],"id":1}'
        $EthRes  = Invoke-RestMethod -Uri "https://llamarpc.com" -Method Post -Body $EthBody -ContentType "application/json"
        $Wei     = [System.Numerics.BigInteger]::Parse($EthRes.result.Substring(2), [System.Globalization.NumberStyles]::HexNumber)
        $OnChainBalances["ETH_ONCHAIN"] = [double]$Wei / 1e18
        Write-Host ("[RPC] Ethereum ($EthAddress) : {0:N4} ETH" -f $OnChainBalances["ETH_ONCHAIN"]) -ForegroundColor Green
    } catch { Write-Host "[RPC] Ethereum query failed." -ForegroundColor Red }
}

if ($SolAddress -ne "") {
    try {
        $SolBody = '{"jsonrpc":"2.0","id":1,"method":"getBalance","params":["' + $SolAddress + '"]}'
        $SolRes  = Invoke-RestMethod -Uri "https://solana.com" -Method Post -Body $SolBody -ContentType "application/json"
        $OnChainBalances["SOL_ONCHAIN"] = [double]$SolRes.result.value / 1e9
        Write-Host ("[RPC] Solana   ($SolAddress) : {0:N4} SOL" -f $OnChainBalances["SOL_ONCHAIN"]) -ForegroundColor Green
    } catch { Write-Host "[RPC] Solana query failed." -ForegroundColor Red }
}

if ($HypeAddress -ne "") {
    try {
        $HlBody = '{"type":"spotClearinghouseState","user":"' + $HypeAddress + '"}'
        $HlRes  = Invoke-RestMethod -Uri ("https://api." + "hyperliquid.xyz/info") -Method Post -Body $HlBody -ContentType "application/json"
        $HypeBal = ($HlRes.balances | Where-Object { $_.coin -eq "HYPE" }).total
        $OnChainBalances["HYPE_ONCHAIN"] = [double]$HypeBal
        Write-Host ("[RPC] Hyperliquid ($HypeAddress) : {0:N4} HYPE" -f $OnChainBalances["HYPE_ONCHAIN"]) -ForegroundColor Green
    } catch { Write-Host "[RPC] Hyperliquid L1 query failed." -ForegroundColor Red }
}

# --- STEP 2: RUN B-TREE BANK LEDGER ---
& "C:\bitcoin-erc721\btree.ps1"

# --- STEP 3: SEAL MERKLE DAG & GIT TREE ---
$GitCommit = (git rev-parse HEAD).Trim()
$GitTree   = (git rev-parse "HEAD^{tree}").Trim()

$ArchiveFiles = Get-ChildItem -Path "C:\bitcoin-erc721\archive\*.json" | Sort-Object Name
$DagNodes = @()
$PrevCid  = "0000000000000000000000000000000000000000000000000000000000000000"

foreach ($File in $ArchiveFiles) {
    $PayloadHash = (Get-FileHash -Path $File.FullName -Algorithm SHA256).Hash.ToLower()
    $NodeCid = Get-Sha256String -InputText "$($File.Name)|$PayloadHash|$PrevCid"
    $DagNodes += [PSCustomObject]@{
        node_name    = $File.Name
        payload_hash = $PayloadHash
        parent_edge  = $PrevCid
        node_cid     = $NodeCid
        NodeName     = $File.Name
        PayloadHash  = $PayloadHash
        ParentEdge   = $PrevCid
        NodeCID      = $NodeCid
    }
    $PrevCid = $NodeCid
}

$DagRootHash = Get-Sha256String -InputText "$GitCommit|$GitTree|$PrevCid"
$Timestamp   = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
$FileStamp   = Get-Date -Format "yyyyMMdd_HHmmss"

$DagManifest = [PSCustomObject]@{
    dag_root        = $DagRootHash
    git_head        = $GitCommit
    git_tree        = $GitTree
    dag_tip_cid     = $PrevCid
    node_count      = $DagNodes.Count
    cycle_free      = $true
    TimestampAEDT   = $Timestamp
    GitHeadCommit   = $GitCommit
    GitTreeRoot     = $GitTree
    DagTipCID       = $PrevCid
    DagRootHash     = $DagRootHash
    NodeCount       = $DagNodes.Count
    CycleFree       = $true
    OnChainVerified = $OnChainBalances
    Nodes           = $DagNodes
}

$DagFile = "C:\bitcoin-erc721\archive\merkle_dag_$FileStamp.json"
$DagManifest | ConvertTo-Json -Depth 5 | Set-Content -Path $DagFile -Encoding UTF8
Copy-Item -Path $DagFile -Destination "C:\RobdoeNet\archive\" -Force

$JsonlLine = ($DagManifest | Select-Object dag_root, git_head, node_count, cycle_free, TimestampAEDT, DagRootHash | ConvertTo-Json -Compress)
Add-Content -Path "C:\RobdoeNet\merkle_dag_ledger.jsonl" -Value $JsonlLine -Encoding UTF8

Write-Host "=== MERKLE DAG SEALED ($Timestamp AEDT) ===" -ForegroundColor Yellow
Write-Host "dag_root  : $DagRootHash" -ForegroundColor Green
Write-Host "git_head  : $GitCommit" -ForegroundColor DarkGray
Write-Host "node_count: $($DagNodes.Count) (cycle_free: True)" -ForegroundColor DarkGray
Write-Host "DagFile   : $DagFile`n" -ForegroundColor DarkGray

# --- STEP 4: GIT COMMIT & OPTIONAL OFF-SITE PUSH ---
git add portfolio.ps1 btree.ps1 seal.ps1 archive/
git commit -m "Seal B-Tree & Merkle DAG Root [$($DagRootHash.Substring(0,12))] ($Timestamp AEDT)" | Out-Null

if ($PushGit) {
    Write-Host "[GIT] Pushing sealed commit to remote..." -ForegroundColor Cyan
    git push -u origin main
    if ($LASTEXITCODE -ne 0 -and (Get-Command gh -ErrorAction SilentlyContinue)) {
        Write-Host "[GIT] Remote missing—creating private repo via GitHub CLI..." -ForegroundColor Yellow
        gh repo create backupsonbackupsrobby-cyber/bitcoin-erc721 --private --source=. --remote=origin --push
    }
}
