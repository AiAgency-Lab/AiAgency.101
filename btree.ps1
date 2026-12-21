[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

function Get-Sha256String {
    param([string]$InputText)
    $sha = [System.Security.Cryptography.SHA256]::Create()
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($InputText)
    $hash = $sha.ComputeHash($bytes)
    return ([BitConverter]::ToString($hash) -replace '-', '').ToLower()
}

$CsvData = @"
Date,Token,Type,Price,Amount,Total
"2026-12-02 17:30:00","BTC","buy","59,823.77","999,999.00","59,823,713,056.64"
"2026-10-24 19:20:00","BTC","buy","52,692.55","588,896.00","31,030,431,432.13"
"2026-10-17 14:55:00","LINK","buy","12.32","88,666.00","1,092,365.12"
"2026-10-17 14:55:00","USDC","buy","0.9998","888,699.00","888,521.26"
"2026-10-17 14:55:00","USDC","buy","0.9998","2,585,569.00","2,585,051.89"
"2026-10-17 14:55:00","HYPE","buy","79.99","545,859.00","43,663,261.41"
"2026-10-17 10:05:00","BTC.b","buy","81,653.51","54.00","4,409,289.54"
"2026-10-17 10:00:00","TFUEL","buy","0.008926","555.00","4.9539"
"2026-10-17 10:00:00","OKB","buy","117.95","144.00","16,984.80"
"2026-10-17 09:55:00","UNI","buy","7.3090","5,522.00","40,360.30"
"2026-10-17 08:25:00","HYPE","buy","80.26","4,449,989.00","357,156,117.14"
"2026-10-17 08:25:00","HYPE","buy","80.26","588.00","47,192.88"
"2026-10-17 02:40:00","THETA","sell","0.1976","588.00","116.19"
"2026-10-14 23:25:00","HYPE","buy","81.71","665.00","54,337.15"
"2026-10-14 01:05:00","XYO","sell","0.002287","888.00","2.0311"
"2026-10-14 01:00:00","THETA","buy","0.1334","55.00","7.3373"
"2026-10-14 01:00:00","XL1","transferIn","--","55.00","--"
"2026-10-10 09:10:00","BTC.b","buy","53,819.43","98.00","5,274,303.92"
"2026-08-15 14:25:00","OKB","buy","70.20","85,458.00","5,999,329.13"
"2026-08-15 14:20:00","HYPE","buy","36.86","5.0000","184.32"
"2026-08-15 14:20:00","CHECK","sell","0.009016","756.00","6.8163"
"2026-08-15 14:20:00","BNB","buy","398.53","500.00","199,267.01"
"2026-08-15 14:15:00","THETA","sell","0.09546","5,000.00","477.31"
"2026-08-15 13:55:00","SOL","sell","49.25","67.00","3,299.70"
"2026-08-15 13:50:00","USDT","sell","0.6525","1,000.00","652.54"
"2026-08-15 13:50:00","USDT","buy","0.6525","1,000.00","652.54"
"2026-08-15 13:50:00","SOL","sell","49.26","55.00","2,709.44"
"2026-08-15 13:50:00","USDT","sell","0.6525","35.00","22.84"
"2026-08-15 13:50:00","SOL","sell","49.26","75.00","3,694.69"
"2026-08-15 13:50:00","XYO","sell","0.001937","27.00","0.05230"
"2026-08-15 13:45:00","BTC","buy","41,155.31","12.00","493,863.73"
"2026-08-15 13:45:00","XL1","sell","0.0001407","125.00","0.01758"
"2026-08-15 13:45:00","TFUEL","sell","0.004746","7.0000","0.03322"
"2026-08-15 13:45:00","HYPE","buy","56.55","555.00","31,385.25"
"2026-08-15 13:45:00","THETA","sell","0.09516","1.0000","0.09516"
"@

$Trades = $CsvData | ConvertFrom-Csv
$Map = @{}
foreach ($r in $Trades) {
    $s = $r.Token.Trim()
    $t = $r.Type.Trim().ToLower()
    $q = [double]($r.Amount -replace ',', '')
    $v = if ($r.Total -ne '--' -and $r.Total -ne '') { [double]($r.Total -replace ',', '') } else { 0.0 }
    if (-not $Map.ContainsKey($s)) { $Map[$s] = [PSCustomObject]@{ Amount = 0.0; Cost = 0.0 } }
    if ($t -eq 'buy' -or $t -eq 'transferin') { $Map[$s].Amount += $q; $Map[$s].Cost += $v }
    else { $Map[$s].Amount -= $q; $Map[$s].Cost -= $v }
}

$Prices = @{ "USDC" = 1.0; "USDT" = 1.0; "OKB" = 78.05; "CHECK" = 0.004335; "XL1" = 0.0001006; "XYO" = 0.002197 }
$hl = Invoke-RestMethod -Uri ("https://api." + "hyperliquid.xyz/info") -Method Post -Body '{"type":"allMids"}' -ContentType "application/json"
$Prices["HYPE"] = [double]$hl.HYPE

$bn = Invoke-RestMethod -Uri ("https://data-api." + "binance.vision/api/v3/ticker/price") -Method Get
$PairMap = @{ "BTCUSDT"="BTC"; "LINKUSDT"="LINK"; "SOLUSDT"="SOL"; "UNIUSDT"="UNI"; "BNBUSDT"="BNB"; "THETAUSDT"="THETA"; "TFUELUSDT"="TFUEL" }
$AudRate = 1.3789
foreach ($e in $bn) {
    if ($PairMap.ContainsKey($e.symbol)) { $Prices[$PairMap[$e.symbol]] = [double]$e.price }
    if ($e.symbol -eq "AUDUSDT") { $AudRate = 1.0 / [double]$e.price }
}
$Prices["BTC.b"] = $Prices["BTC"]

$SortedKeys = $Map.Keys | Sort-Object
$Leaves = @()
$TotUSD = 0.0

foreach ($k in $SortedKeys) {
    $amt = [math]::Round($Map[$k].Amount, 8)
    $prc = [math]::Round([double]$Prices[$k], 6)
    $val = [math]::Round($amt * $prc, 2)
    $TotUSD += $val

    $LeafPayload = "$k|$amt|$prc|$val"
    $LeafHash = Get-Sha256String -InputText $LeafPayload
    $Leaves += [PSCustomObject]@{
        Key      = $k
        Amount   = $amt
        PriceUSD = $prc
        ValueUSD = $val
        LeafHash = $LeafHash
    }
}

$LevelHashes = $Leaves.LeafHash
$TreeDepth = 0
while ($LevelHashes.Count -gt 1) {
    $NextLevel = @()
    for ($i = 0; $i -lt $LevelHashes.Count; $i += 2) {
        $Left = $LevelHashes[$i]
        $Right = if ($i + 1 -lt $LevelHashes.Count) { $LevelHashes[$i + 1] } else { $Left }
        $NextLevel += Get-Sha256String -InputText ($Left + $Right)
    }
    $LevelHashes = $NextLevel
    $TreeDepth++
}
$MerkleRoot = $LevelHashes[0]

$ParentAnchor = "1c639d6f7458615ac0f6c609cda7b71a64b509509c46f8d73c4c5dedf22534bf"
$Timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
$FileStamp = Get-Date -Format "yyyyMMdd_HHmmss"

$LedgerObj = [PSCustomObject]@{
    TimestampAEDT = $Timestamp
    ParentAnchor  = $ParentAnchor
    MerkleRoot    = $MerkleRoot
    TreeDepth     = $TreeDepth
    LeafCount     = $Leaves.Count
    TotalUSD      = [math]::Round($TotUSD, 2)
    TotalAUD      = [math]::Round($TotUSD * $AudRate, 2)
    FX_USDAUD     = [math]::Round($AudRate, 4)
    Leaves        = $Leaves
}

foreach ($Dir in @("C:\RobdoeNet\archive", "C:\bitcoin-erc721\archive")) {
    if (-not (Test-Path $Dir)) { New-Item -ItemType Directory -Path $Dir -Force | Out-Null }
    $OutFile = "$Dir\btree_ledger_$FileStamp.json"
    $LedgerObj | ConvertTo-Json -Depth 5 | Set-Content -Path $OutFile -Encoding UTF8
}

$FileHash = (Get-FileHash -Path "C:\bitcoin-erc721\archive\btree_ledger_$FileStamp.json" -Algorithm SHA256).Hash.ToLower()

Write-Host "`n=== MERKLE B-TREE BANK LEDGER ($Timestamp AEDT) ===" -ForegroundColor Cyan
Write-Host "Parent Anchor : $ParentAnchor" -ForegroundColor DarkGray
Write-Host "Merkle Root   : $MerkleRoot (Depth: $TreeDepth | Leaves: $($Leaves.Count))" -ForegroundColor Yellow
Write-Host "File SHA256   : $FileHash`n" -ForegroundColor Green

foreach ($L in $Leaves) {
    $ShortHash = $L.LeafHash.Substring(0, 16) + "..."
    Write-Host (" ├── [{0,-5}] Amt: {1,14:N2} | Val: `${2,17:N2} USD | Leaf: {3}" -f $L.Key, $L.Amount, $L.ValueUSD, $ShortHash)
}

Write-Host (" └── [ROOT ] Total USD: `${0:N2} | Total AUD: `${1:N2}`n" -f $TotUSD, ($TotUSD * $AudRate)) -ForegroundColor Cyan
