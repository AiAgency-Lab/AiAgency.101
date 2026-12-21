function Get-Sha256String {
    param([string]$InputText)
    $sha = [System.Security.Cryptography.SHA256]::Create()
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($InputText)
    $hash = $sha.ComputeHash($bytes)
    return ([BitConverter]::ToString($hash) -replace '-', '').ToLower()
}

Set-Location "C:\bitcoin-erc721"

# Capture current Git HEAD commit & tree root hash
$GitCommit = (git rev-parse HEAD).Trim()
$GitTree   = (git rev-parse "HEAD^{tree}").Trim()

# Index every archive JSON artifact as a content-addressed DAG node
$ArchiveFiles = Get-ChildItem -Path "C:\bitcoin-erc721\archive\*.json" | Sort-Object Name
$DagNodes = @()
$PrevCid  = "0000000000000000000000000000000000000000000000000000000000000000"

foreach ($File in $ArchiveFiles) {
    $PayloadHash = (Get-FileHash -Path $File.FullName -Algorithm SHA256).Hash.ToLower()
    # Content-Addressed Node CID links file payload + parent edge (Directed Acyclic Graph)
    $NodeCid = Get-Sha256String -InputText "$($File.Name)|$PayloadHash|$PrevCid"

    $DagNodes += [PSCustomObject]@{
        NodeName    = $File.Name
        PayloadHash = $PayloadHash
        ParentEdge  = $PrevCid
        NodeCID     = $NodeCid
    }
    $PrevCid = $NodeCid
}

# Compute final Merkle DAG Root combining Git Tree + Tip DAG Node CID
$DagRootHash = Get-Sha256String -InputText "$GitCommit|$GitTree|$PrevCid"
$Timestamp   = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
$FileStamp   = Get-Date -Format "yyyyMMdd_HHmmss"

$DagManifest = [PSCustomObject]@{
    TimestampAEDT = $Timestamp
    GitHeadCommit = $GitCommit
    GitTreeRoot   = $GitTree
    DagTipCID     = $PrevCid
    DagRootHash   = $DagRootHash
    NodeCount     = $DagNodes.Count
    Nodes         = $DagNodes
}

$DagFile = "C:\bitcoin-erc721\archive\merkle_dag_$FileStamp.json"
$DagManifest | ConvertTo-Json -Depth 5 | Set-Content -Path $DagFile -Encoding UTF8
Copy-Item -Path $DagFile -Destination "C:\RobdoeNet\archive\" -Force

Write-Host "`n=== MERKLE DAG & GIT ROOT ANCHOR ($Timestamp AEDT) ===" -ForegroundColor Cyan
Write-Host "Git HEAD Commit : $GitCommit" -ForegroundColor DarkGray
Write-Host "Git Tree Hash   : $GitTree" -ForegroundColor DarkGray
Write-Host "DAG Tip CID     : $PrevCid" -ForegroundColor Yellow
Write-Host "MERKLE DAG ROOT : $DagRootHash" -ForegroundColor Green
Write-Host "DAG Manifest    : $DagFile`n" -ForegroundColor DarkGray

foreach ($N in $DagNodes) {
    Write-Host (" ├── [{0,-42}] CID: {1}..." -f $N.NodeName, $N.NodeCID.Substring(0, 20))
}
Write-Host (" └── [DAG ROOT] {0}`n" -f $DagRootHash) -ForegroundColor Cyan

