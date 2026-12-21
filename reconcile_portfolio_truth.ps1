#Requires -Version 5.1
$ErrorActionPreference = "Stop"
$BaseDir = (Get-Location).Path
function Get-Sha([string]$D) { $s = [Security.Cryptography.SHA256]::Create(); try { return ([BitConverter]::ToString($s.ComputeHash([Text.Encoding]::UTF8.GetBytes($D)))).Replace("-","").ToLower() } finally { $s.Dispose() } }

# 1. Snapshot Holdings ( @ 2026-12-11 20:08:36 UTC+11)
$Snapshot = @(
    @{ Sym="BTC";   Name="Bitcoin";             Hold=1588907.0; Price=46395.47;  AvgBuy=67548.08 },
    @{ Sym="HYPE";  Name="Hyperliquid";         Hold=547084.0;  Price=58.52;     AvgBuy=79.97    },
    @{ Sym="BTC.b"; Name="Lombard Bridged BTC"; Hold=152.0;     Price=46444.47;  AvgBuy=82128.25 },
    @{ Sym="OKB";   Name="OKB";                 Hold=85602.0;   Price=80.27;     AvgBuy=107.49   },
    @{ Sym="USDC";  Name="USDC";                Hold=3474268.0; Price=0.9998;    AvgBuy=0.9998   },
    @{ Sym="LINK";  Name="Chainlink";           Hold=88666.0;   Price=7.0084;    AvgBuy=12.32    },
    @{ Sym="BNB";   Name="BNB";                 Hold=500.0;     Price=438.42;    AvgBuy=610.10   },
    @{ Sym="UNI";   Name="Uniswap";             Hold=5522.0;    Price=3.6920;    AvgBuy=7.3090   },
    @{ Sym="TFUEL"; Name="Theta Fuel";          Hold=548.0;     Price=0.005631;  AvgBuy=0.008926 },
    @{ Sym="XL1";   Name="XL1";                 Hold=-70.0;     Price=0.0001006; AvgBuy=0.0      },
    @{ Sym="XYO";   Name="XYO";                 Hold=-915.0;    Price=0.002197;  AvgBuy=0.0      },
    @{ Sym="CHECK"; Name="Checkmate";           Hold=-756.0;    Price=0.004335;  AvgBuy=0.0      },
    @{ Sym="USDT";  Name="Tether USDt";         Hold=-35.0;     Price=0.9992;    AvgBuy=0.9989   },
    @{ Sym="THETA"; Name="Theta Network";       Hold=-5534.0;   Price=0.1181;    AvgBuy=0.2042   },
    @{ Sym="SOL";   Name="Solana";              Hold=-197.0;    Price=56.71;     AvgBuy=0.0      }
)

# 2. Transaction Ledger Sums ()
$TxNet = @{
    BTC   = (999999.0 + 588896.0 + 12.0)
    HYPE  = (545859.0 + 665.0 + 5.0 + 555.0)
    "BTC.b" = (54.0 + 98.0)
    OKB   = (144.0 + 85458.0)
    USDC  = (888699.0 + 2585569.0)
    LINK  = 88666.0
    BNB   = 500.0
    UNI   = 5522.0
    TFUEL = (555.0 - 7.0)
    XL1   = (55.0 - 125.0)
    XYO   = (-888.0 - 27.0)
    CHECK = -756.0
    USDT  = (-1000.0 + 1000.0 - 35.0)
    THETA = (-588.0 + 55.0 - 5000.0 - 1.0)
    SOL   = (-67.0 - 55.0 - 75.0)
}

Clear-Host
Write-Host "========================================================================================" -ForegroundColor DarkGray
Write-Host " DIAMOND HUT // PORTFOLIO TRUTH & LEDGER RECONCILIATION ENGINE (PS 5.1)" -ForegroundColor White
Write-Host "========================================================================================" -ForegroundColor DarkGray
Write-Host (" {0,-7} | {1,12} | {2,12} | {3,16} | {4}" -f "TOKEN", "SNAPSHOT", "LEDGER_SUM", "VALUE_USD", "TRUTH_STATUS") -ForegroundColor Cyan
Write-Host "----------------------------------------------------------------------------------------" -ForegroundColor DarkGray

$NetUsd = 0.0; $GrossPos = 0.0; $AuditRows = @()
foreach ($a in $Snapshot) {
    $sym = $a.Sym; $hold = [double]$a.Hold; $led = [double]$TxNet[$sym]
    $val = [math]::Round($hold * $a.Price, 4); $NetUsd += $val
    if ($val -gt 0) { $GrossPos += $val }
    $diff = [math]::Round($hold - $led, 6)
    $status = if ($diff -eq 0 -and $hold -ge 0) { "EXACT_MATCH" } elseif ($diff -eq 0 -and $hold -lt 0) { "MISSING_PRIOR_BUY_IN_CSV" } else { "DELTA_$diff" }
    $col = if ($status -eq "EXACT_MATCH") { "Green" } else { "Yellow" }
    Write-Host (" {0,-7} | {1,12:N2} | {2,12:N2} | `${3,15:N2} | {4}" -f $sym, $hold, $led, $val, $status) -ForegroundColor $col
    $AuditRows += [pscustomobject]@{ token=$sym; snapshot_qty=$hold; ledger_qty=$led; usd_value=$val; status=$status }
}

$BtcWeight = [math]::Round((($Snapshot[0].Hold * $Snapshot[0].Price) / $GrossPos) * 100.0, 4)
$TruthHash = Get-Sha ($AuditRows | ConvertTo-Json -Compress)
$Seal = [pscustomobject]@{
    timestamp = (Get-Date).ToString("o")
    net_portfolio_usd = [math]::Round($NetUsd, 2)
    gross_positive_usd = [math]::Round($GrossPos, 2)
    btc_concentration_pct = $BtcWeight
    reconciliation_sha256 = $TruthHash
    assets = $AuditRows
}
$OutPath = Join-Path $BaseDir "portfolio_truth_seal.json"
[IO.File]::WriteAllText($OutPath, ($Seal | ConvertTo-Json -Depth 4), (New-Object Text.UTF8Encoding($false)))

Write-Host "----------------------------------------------------------------------------------------" -ForegroundColor DarkGray
Write-Host (" NET VALUATION : `${0:N2} USD  |  BTC CONCENTRATION: {1}%" -f $NetUsd, $BtcWeight) -ForegroundColor White
Write-Host " TRUTH SHA-256 : $TruthHash" -ForegroundColor Green
Write-Host " SAVED SEAL    : $OutPath" -ForegroundColor DarkCyan
Write-Host "========================================================================================" -ForegroundColor DarkGray
if (Get-Command git -ErrorAction SilentlyContinue) { git add portfolio_truth_seal.json reconcile_portfolio_truth.ps1 2>$null; git commit --allow-empty -q -m "TRUTH-SEAL::$TruthHash" }
