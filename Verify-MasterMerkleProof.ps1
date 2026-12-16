param([string]$ManifestPath = "C:\bitcoin-erc721\MASTER_ALIGNMENT_MANIFEST.json")

$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
function Get-BytesSha256([byte[]]$Data) {
    $Sha = [System.Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($Sha.ComputeHash($Data)) -replace '-', '').ToLowerInvariant() }
    finally { $Sha.Dispose() }
}

$Manifest = (Get-Content $ManifestPath -Raw) | ConvertFrom-Json
$Drifted  = 0
$Leaves   = New-Object System.Collections.Generic.List[string]

foreach ($Item in ($Manifest.artifacts | Sort-Object Workspace, Artifact)) {
    $FullPath = Join-Path $Item.Workspace $Item.Artifact
    if (-not (Test-Path $FullPath)) { $Drifted++; continue }
    $DiskHash = "0x" + (Get-BytesSha256 ([System.IO.File]::ReadAllBytes($FullPath)))
    if ($DiskHash -ne $Item.Sha256) { $Drifted++ }
    $Leaves.Add(($DiskHash -replace '^0x', ''))
}

$Level = $Leaves
while ($Level.Count -gt 1) {
    $Next = New-Object System.Collections.Generic.List[string]
    for ($i = 0; $i -lt $Level.Count; $i += 2) {
        $L = $Level[$i]
        $R = if (($i + 1) -lt $Level.Count) { $Level[$i + 1] } else { $L }
        $Next.Add((Get-BytesSha256 ($Utf8NoBom.GetBytes("$L$R"))))
    }
    $Level = $Next
}

$Root = "0x" + $Level[0]
$Valid = ($Drifted -eq 0 -and $Root -eq $Manifest.master_merkle_root)
Write-Host ("[MERKLE GATE] Leaves: {0} | Drifted: {1} | ProofValid: {2}" -f $Leaves.Count, $Drifted, $Valid) -ForegroundColor $(if ($Valid) { "Green" } else { "Red" })