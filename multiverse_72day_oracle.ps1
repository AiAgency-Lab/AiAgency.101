#Requires -Version 5.1
param([switch]$Continuous, [int]$Cycles = 4)
$ErrorActionPreference = "Stop"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$BaseDir = (Get-Location).Path
$Wallet  = "0x1ae2af702063d304f8ebac2153c91d79c62e381c"
$Seed    = "ENGINE-5D::MULTIVERSE-72DAY-EPOCH::EARTH-WIND-WATER-FIRE::XYO"
$V1 = Join-Path $BaseDir "hut_ea.primary.json"; $V2 = Join-Path $BaseDir "hut_ea.shadow.json"
$Led = Join-Path $BaseDir "hut_ea_ledger.jsonl"; $MvOut = Join-Path $BaseDir "multiverse_72day_state.json"
function Get-Mac([string]$D) { $h = New-Object System.Security.Cryptography.HMACSHA256; try { $h.Key = [Text.Encoding]::UTF8.GetBytes($Seed); return ([BitConverter]::ToString($h.ComputeHash([Text.Encoding]::UTF8.GetBytes($D)))).Replace("-","").ToLower() } finally { $h.Dispose() } }
function Get-Sha([string]$D) { $s = [Security.Cryptography.SHA256]::Create(); try { return ([BitConverter]::ToString($s.ComputeHash([Text.Encoding]::UTF8.GetBytes($D)))).Replace("-","").ToLower() } finally { $s.Dispose() } }
function Get-Epoch72 {
    $UnixSec   = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
    $EpochLen  = 72 * 86400
    $EpochNum  = [math]::Floor($UnixSec / $EpochLen)
    $Elapsed   = $UnixSec % $EpochLen
    $DayInEp   = [math]::Floor($Elapsed / 86400) + 1
    $SectorIdx = [math]::Floor(($DayInEp - 1) / 9)
    $Pct       = [math]::Round(($Elapsed / $EpochLen) * 100.0, 4)
    return [pscustomobject]@{ Epoch=$EpochNum; Day=$DayInEp; Sector=$SectorIdx; ProgressPct=$Pct; DaysLeft=(72 - $DayInEp) }
}
$Universes = @(
    @{ Id="U0_PRIME";     Node="robdoe.com";      Coord="0,0,0"; Bias="EQUILIBRIUM"; MassMod=1.00; VelMod=1.00; Color="White"   },
    @{ Id="U1_SOVEREIGN"; Node="robertdoe.pw";    Coord="0,1,0"; Bias="EARTH_SHIELD";MassMod=1.15; VelMod=0.95; Color="Green"   },
    @{ Id="U2_AGENCY";    Node="aiagency101.pw";  Coord="1,0,0"; Bias="WIND_BLITZ";  MassMod=0.95; VelMod=1.15; Color="Cyan"    },
    @{ Id="U3_XYO_MESH";  Node="aiagency101.xyo"; Coord="1,1,0"; Bias="WATER_DRIVE"; MassMod=1.08; VelMod=1.08; Color="Yellow"  }
)
$Ring = @(@{Tag="[WIND ]";El="WIND";M=108;V=9.9;dt=0.11;C="Cyan"},@{Tag="  //  ";El="QUARTZ";M=100;V=9.2;dt=0.12;C="DarkGray"},@{Tag="[EARTH]";El="EARTH";M=135;V=9.0;dt=0.10;C="Green"},@{Tag="  \\  ";El="QUARTZ";M=102;V=9.3;dt=0.12;C="DarkGray"},@{Tag="[WATER]";El="WATER";M=113;V=9.6;dt=0.10;C="Blue"},@{Tag="  //  ";El="QUARTZ";M=101;V=9.1;dt=0.12;C="DarkGray"},@{Tag="[FIRE ]";El="FIRE";M=128;V=9.7;dt=0.10;C="Red"},@{Tag="  \\  ";El="QUARTZ";M=105;V=9.4;dt=0.11;C="DarkGray"})
$D11 = 2.31e-12; $Eps = 3.98e-11; $Thk = 0.005; $Area = 0.04
$PrevH = if (Test-Path $V1) { (Get-Content $V1 -Raw | ConvertFrom-Json).hash } else { ("0" * 64) }
$BaseT = if (Test-Path $V1) { [int](Get-Content $V1 -Raw | ConvertFrom-Json).tick } else { 0 }
$s = 0
while ($Continuous -or ($s -lt $Cycles)) {
    $s++; $Tick = $BaseT + $s; $Ep = Get-Epoch72
    $Lead  = $Ring[($Ep.Sector + $Tick) % 8]
    $Theta = (($Ep.Sector + $Tick) % 8) * ([math]::PI / 4.0)
    $BranchStates = @(); $BranchHashes = @()
    foreach ($u in $Universes) {
        $F = (($Lead.M * $u.MassMod) * ($Lead.V * $u.VelMod)) / $Lead.dt
        $V = [math]::Round(($D11 * (($F / $Area) * [math]::Max(0.25, [math]::Abs([math]::Cos($Theta)))) * $Thk) / $Eps, 3)
        $Bh = Get-Mac "$PrevH|$($Ep.Epoch)|$($Ep.Day)|$($u.Id)|$V"
        $BranchHashes += $Bh
        $BranchStates += [pscustomobject]@{ universe=$u.Id; node=$u.Node; coord=$u.Coord; bias=$u.Bias; force_N=[math]::Round($F,1); piezo_V=$V; branch_hash=$Bh }
    }
    $MvRoot = Get-Sha ($BranchHashes -join "|")
    $PrevH  = $MvRoot
    $R = for($i=0;$i -lt 8;$i++){$Ring[($i + $Ep.Sector + $Tick) % 8]}
    Clear-Host
    Write-Host "================================================================================" -ForegroundColor DarkGray
    Write-Host " DIAMOND HUT // 72-DAY EPOCH MULTIVERSE ORACLE | Epoch:#$($Ep.Epoch) Day:$($Ep.Day)/72 ($($Ep.ProgressPct)%)" -ForegroundColor White
    Write-Host " Active 9-Day Sector: #$($Ep.Sector) ($($Lead.El)) | Days Remaining: $($Ep.DaysLeft) | Tick: #$Tick" -ForegroundColor Yellow
    Write-Host " Multiverse Root    : $MvRoot" -ForegroundColor Cyan
    Write-Host "================================================================================`n" -ForegroundColor DarkGray
    Write-Host "                " -NoNewline; Write-Host $R[7].Tag -ForegroundColor $R[7].C -NoNewline; Write-Host "  -------  " -ForegroundColor DarkGray -NoNewline; Write-Host $R[0].Tag -ForegroundColor $R[0].C -NoNewline; Write-Host "  -------  " -ForegroundColor DarkGray -NoNewline; Write-Host $R[1].Tag -ForegroundColor $R[1].C
    Write-Host "                  \            |            /`n                   \       .---^---.       /" -ForegroundColor DarkGray
    Write-Host "            " -NoNewline; Write-Host $R[6].Tag -ForegroundColor $R[6].C -NoNewline; Write-Host " === < " -ForegroundColor DarkGray -NoNewline; Write-Host "DIAMOND HUT" -ForegroundColor White -BackgroundColor DarkBlue -NoNewline; Write-Host " > === " -ForegroundColor DarkGray -NoNewline; Write-Host $R[2].Tag -ForegroundColor $R[2].C
    Write-Host "                   /       '---v---'       \`n                  /            |            \" -ForegroundColor DarkGray
    Write-Host "                " -NoNewline; Write-Host $R[5].Tag -ForegroundColor $R[5].C -NoNewline; Write-Host "  -------  " -ForegroundColor DarkGray -NoNewline; Write-Host $R[4].Tag -ForegroundColor $R[4].C -NoNewline; Write-Host "  -------  " -ForegroundColor DarkGray -NoNewline; Write-Host $R[3].Tag -ForegroundColor $R[3].C
    Write-Host "`n  PARALLEL MULTIVERSE BRANCHES (4-WAY SUPERPOSITION):" -ForegroundColor White
    for ($idx = 0; $idx -lt 4; $idx++) {
        $bs = $BranchStates[$idx]; $col = $Universes[$idx].Color
        Write-Host ("   [{0,-12}] {1,-16} ({2}) | F:{3,7} N | EMF:{4,6} V | {5}..." -f $bs.universe, $bs.node, $bs.coord, $bs.force_N, $bs.piezo_V, $bs.branch_hash.Substring(0,14)) -ForegroundColor $col
    }
    $Snapshot = [pscustomobject]@{ ts=(Get-Date).ToString("o"); tick=$Tick; epoch_72=$Ep; multiverse_root=$MvRoot; branches=$BranchStates }
    [IO.File]::WriteAllText($MvOut, ($Snapshot | ConvertTo-Json -Depth 5), (New-Object Text.UTF8Encoding($false)))
    $LedEntry = ([pscustomobject]@{ ts=(Get-Date).ToString("o"); tick=$Tick; sig="MV72_E$($Ep.Epoch)_D$($Ep.Day)"; hash=$MvRoot; xyo_bw=$MvRoot; v=$BranchStates[0].piezo_V; state="MULTIVERSE_LOCKED"; mac=(Get-Mac "$Tick|MV72_E$($Ep.Epoch)_D$($Ep.Day)|$MvRoot|$($BranchStates[0].piezo_V)|MULTIVERSE_LOCKED") }) | ConvertTo-Json -Compress
    [IO.File]::WriteAllText($V1, $LedEntry, (New-Object Text.UTF8Encoding($false)))
    [IO.File]::WriteAllText($V2, $LedEntry, (New-Object Text.UTF8Encoding($false)))
    Add-Content -Path $Led -Value $LedEntry -Encoding UTF8
    Start-Sleep -Milliseconds 450
}
if (Test-Path .\seal_btree_git.ps1) { .\seal_btree_git.ps1 }
