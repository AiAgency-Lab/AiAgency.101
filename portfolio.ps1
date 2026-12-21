param(
    [switch]$Watch,
    [int]$IntervalSeconds = 10
)

[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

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

function Show-Portfolio {
    $Prices = @{ "USDC" = 1.0; "USDT" = 1.0; "OKB" = 78.05; "CHECK" = 0.004335; "XL1" = 0.0001006; "XYO" = 0.002197 }

    # Live Hyperliquid L1 Price
    $hl = Invoke-RestMethod -Uri ("https://api." + "hyperliquid.xyz/info") -Method Post -Body '{"type":"allMids"}' -ContentType "application/json"
    $Prices["HYPE"] = [double]$hl.HYPE

    # Live Binance Vision Spot Prices & AUD Rate
    $bn = Invoke-RestMethod -Uri ("https://data-api." + "binance.vision/api/v3/ticker/price") -Method Get
    $PairMap = @{
        "BTCUSDT"   = "BTC"
        "LINKUSDT"  = "LINK"
        "SOLUSDT"   = "SOL"
        "UNIUSDT"   = "UNI"
        "BNBUSDT"   = "BNB"
        "THETAUSDT" = "THETA"
        "TFUELUSDT" = "TFUEL"
    }
    $AudRate = 1.3789
    foreach ($e in $bn) {
        if ($PairMap.ContainsKey($e.symbol)) { $Prices[$PairMap[$e.symbol]] = [double]$e.price }
        if ($e.symbol -eq "AUDUSDT") { $AudRate = 1.0 / [double]$e.price }
    }
    $Prices["BTC.b"] = $Prices["BTC"]

    $TotVal = 0.0; $TotPnL = 0.0
    $Out = foreach ($k in $Map.Keys) {
        $p = [double]$Prices[$k]
        $val = $Map[$k].Amount * $p
        $pnl = $val - $Map[$k].Cost
        $TotVal += $val; $TotPnL += $pnl
        [PSCustomObject]@{
            Asset       = $k
            Amount      = "{0:N2}" -f $Map[$k].Amount
            PriceUSD    = "{0:N4}" -f $p
            HoldingsUSD = "{0:N2}" -f $val
            PnLUSD      = "{0:N2}" -f $pnl
        }
    }

    if ($Watch) { Clear-Host }
    $ModeTag = if ($Watch) { " | LIVE WATCH ($IntervalSeconds`s) - Ctrl+C to stop" } else { "" }
    Write-Host ("`n[AEDT Snapshot: {0}{1}]" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"), $ModeTag) -ForegroundColor DarkGray
    $Out | Sort-Object { [double]($_.HoldingsUSD -replace ',', '') } -Descending | Format-Table -AutoSize
    Write-Host ("Total USD: {0:N2} | PnL USD: {1:N2}" -f $TotVal, $TotPnL) -ForegroundColor Cyan
    Write-Host ("Total AUD: {0:N2} | PnL AUD: {1:N2} (FX: {2:N4})" -f ($TotVal * $AudRate), ($TotPnL * $AudRate), $AudRate) -ForegroundColor Green
}

if ($Watch) {
    while ($true) {
        Show-Portfolio
        Start-Sleep -Seconds $IntervalSeconds
    }
} else {
    Show-Portfolio
}
