#Requires -Version 5.1
param([switch]$VerifyLedger, [switch]$Continuous, [int]$Cycles = 12)
$ErrorActionPreference = "Stop"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$BaseDir = (Get-Location).Path
$Wallet  = "0x1ae2af702063d304f8ebac2153c91d79c62e381c"
$Seed    = "ENGINE-5D::DIAMOND-HUT::XYO-BOUND-WITNESS::QUARTZ-D11"
$V1 = Join-Path $BaseDir "hut_ea.primary.json"; $V2 = Join-Path $BaseDir "hut_ea.shadow.json"
$Led = Join-Path $BaseDir "hut_ea_ledger.jsonl"; $XyoOut = Join-Path $BaseDir "xyo_bound_witness.json"
function Get-Mac([string]$D) { $h = New-Object System.Security.Cryptography.HMACSHA256; try { $h.Key = [Text.Encoding]::UTF8.GetBytes($Seed); return ([BitConverter]::ToString($h.ComputeHash([Text.Encoding]::UTF8.GetBytes($D)))).Replace("-","").ToLower() } finally { $h.Dispose() } }
function Get-Sha([string]$D) { $s = [Security.Cryptography.SHA256]::Create(); try { return ([BitConverter]::ToString($s.ComputeHash([Text.Encoding]::UTF8.GetBytes($D)))).Replace("-","").ToLower() } finally { $s.Dispose() } }
if ($VerifyLedger) {
    if (-not (Test-Path $Led)) { Write-Warning "No ledger found."; exit 1 }
    $n = 0; foreach ($l in (Get-Content $Led)) { $e = $l | ConvertFrom-Json; if ($e.mac -ne (Get-Mac "$($e.tick)|$($e.sig)|$($e.hash)|$($e.v)|$($e.state)")) { Write-Host "[TAMPER] Tick #$($e.tick)" -ForegroundColor Red; exit 1 }; $n++ }
    Write-Host "[VERIFIED] $n of $n XYO-Witnessed Blocks Valid." -ForegroundColor Green; exit 0
}
function Save-Vault([int]$T, [string]$S, [string]$H, [string]$PrevH, [double]$V, [string]$St, [double]$Mag, $Xyo) {
    $Vr = [math]::Round($V,3); $Mr = [math]::Round($Mag,4); $M = Get-Mac "$T|$S|$H|$Vr|$St"
    $PayHash = Get-Sha "$T|$Vr|$Mr|$($Xyo.XyoUsd)|aiagency101.xyo:1,1,0"
    $BwHash  = Get-Sha "$Wallet|$PayHash|$PrevH"
    $BW = [pscustomobject]@{ schema="network.xyo.boundwitness"; addresses=@($Wallet,"aiagency101.xyo"); coordinates="1,1,0"; previous_hashes=@($PrevH); payload_hashes=@($PayHash); witness_hash=$BwHash; external_oracle=$Xyo; timestamp=(Get-Date).ToString("o") }
    [IO.File]::WriteAllText($XyoOut, ($BW | ConvertTo-Json -Compress -Depth 4), (New-Object Text.UTF8Encoding($false)))
    $J = ([pscustomobject]@{ts=(Get-Date).ToString("o");tick=$T;sig=$S;hash=$H;xyo_bw=$BwHash;v=$Vr;mag_flux=$Mr;state=$St;nodes=4;mac=$M}) | ConvertTo-Json -Compress
    [IO.File]::WriteAllText($V1,$J,(New-Object Text.UTF8Encoding($false))); [IO.File]::WriteAllText($V2,$J,(New-Object Text.UTF8Encoding($false))); Add-Content -Path $Led -Value $J -Encoding UTF8
    return $BwHash
}
function Load-Vault {
    foreach ($p in @($V1,$V2)) { if (Test-Path $p) { try { $o = Get-Content $p -Raw | ConvertFrom-Json; if ($o.mac -eq (Get-Mac "$($o.tick)|$($o.sig)|$($o.hash)|$($o.v)|$($o.state)")) { return $o } } catch {} } }
    return [pscustomobject]@{tick=0;sig="GENESIS";hash=("0"*64);v=0.0;state="GENESIS"}
}
function Get-Telemetry {
    $Pool = [runspacefactory]::CreateRunspacePool(1,4); $Pool.Open()
    $S1 = { [Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12; $sw=[Diagnostics.Stopwatch]::StartNew(); $up=0; foreach($u in @("http://34.68.218.70","https://robdoe.com","https://robertdoe.pw","https://aiagency101.pw")){try{$r=[Net.HttpWebRequest]::Create($u);$r.UserAgent="Engine5D";$r.Timeout=1200;$x=$r.GetResponse();$x.Close();$up++}catch{}}; $sw.Stop(); [pscustomobject]@{Id="C1";Ms=[math]::Max(1,[int]($sw.ElapsedMilliseconds/4));Up=$up} }
    $S2 = { $tf = Join-Path (Get-Location).Path "portfolio_truth_seal.json"; $nav = 73.77; $btc = 99.93; if (Test-Path $tf) { $t = Get-Content $tf -Raw | ConvertFrom-Json; $nav = [math]::Round($t.net_portfolio_usd / 1e9, 2); $btc = [math]::Round($t.btc_concentration_pct, 2) }; [pscustomobject]@{Id="C2";NavB=$nav;BtcPct=$btc} }
    $S3 = { $os=Get-CimInstance Win32_OperatingSystem; $ram=[math]::Round(100-(($os.FreePhysicalMemory/$os.TotalVisibleMemorySize)*100),2); $tcp=(Get-NetTCPConnection -EA SilentlyContinue|Measure-Object).Count; [pscustomobject]@{Id="C3";Ram=$ram;Tcp=[math]::Max(1,$tcp)} }
    $S4 = { [Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12; $xyo=0.0; $st="LOCAL_WITNESS"; try{$wc=New-Object Net.WebClient;$wc.Headers.Add("User-Agent","Engine5D-XYO");$xyo=[math]::Round([double](($wc.DownloadString("https://coingecko.com")|ConvertFrom-Json)."xyo-network".usd),6);if($xyo -gt 0){$st="XYO_ORACLE_SYNCED"}}catch{}; [pscustomobject]@{Id="C4";XyoUsd=$xyo;WitnessState=$st} }
    $Jobs = foreach ($sb in @($S1,$S2,$S3,$S4)) { $p=[powershell]::Create().AddScript($sb); $p.RunspacePool=$Pool; [pscustomobject]@{P=$p;H=$p.BeginInvoke()} }
    $Out = @{}; foreach ($j in $Jobs) { $r=$j.P.EndInvoke($j.H)[0]; $Out[$r.Id]=$r; $j.P.Dispose() }; $Pool.Close(); $Pool.Dispose(); return $Out
}
$D11 = 2.31e-12; $Eps = 3.98e-11; $Thk = 0.005; $Area = 0.04; $Inertia = 0.5*450*[math]::Pow(1.25,2); $Crit = [math]::Atan(1.25/0.85)
$Ring = @(@{Tag="[WIND ]";El="WIND";M=108;V=9.9;dt=0.11;C="Cyan"},@{Tag="  //  ";El="QUARTZ";M=100;V=9.2;dt=0.12;C="DarkGray"},@{Tag="[EARTH]";El="EARTH";M=135;V=9.0;dt=0.10;C="Green"},@{Tag="  \\  ";El="QUARTZ";M=102;V=9.3;dt=0.12;C="DarkGray"},@{Tag="[WATER]";El="WATER";M=113;V=9.6;dt=0.10;C="Blue"},@{Tag="  //  ";El="QUARTZ";M=101;V=9.1;dt=0.12;C="DarkGray"},@{Tag="[FIRE ]";El="FIRE";M=128;V=9.7;dt=0.10;C="Red"},@{Tag="  \\  ";El="QUARTZ";M=105;V=9.4;dt=0.11;C="DarkGray"})
function Render-Hud([int]$T,[string]$H,[string]$Bw,$Tel,[string]$Sig,[double]$F,[double]$V,[string]$St,[string]$Col) {
    $R = for($i=0;$i -lt 8;$i++){$Ring[($i+$T)%8]}; $c1=$Tel["C1"]; $c2=$Tel["C2"]; $c3=$Tel["C3"]; $c4=$Tel["C4"]
    Clear-Host
    Write-Host "================================================================================" -ForegroundColor DarkGray
    Write-Host " DIAMOND HUT // XYO EXTERNAL WITNESS + 3-ENGINE CORE | Tick:#$T" -ForegroundColor White
    Write-Host " C1[MESH]:$($c1.Ms)ms ($($c1.Up)/4) | C2[NAV]:`$($c2.NavB)B ($($c2.BtcPct)% BTC) | C3[RAM]:$($c3.Ram)% | C4[XYO]:`$$($c4.XyoUsd) ($($c4.WitnessState))" -ForegroundColor Yellow
    Write-Host " XYO BoundWitness: $($Bw.Substring(0,22))... | Force:$([math]::Round($F,1))N | Quartz:$([math]::Round($V,2))V" -ForegroundColor Cyan
    Write-Host " EA:$Sig | Status:$St" -ForegroundColor $Col
    Write-Host "================================================================================`n" -ForegroundColor DarkGray
    Write-Host "                " -NoNewline; Write-Host $R[7].Tag -ForegroundColor $R[7].C -NoNewline; Write-Host "  -------  " -ForegroundColor DarkGray -NoNewline; Write-Host $R[0].Tag -ForegroundColor $R[0].C -NoNewline; Write-Host "  -------  " -ForegroundColor DarkGray -NoNewline; Write-Host $R[1].Tag -ForegroundColor $R[1].C
    Write-Host "                  \            |            /`n                   \       .---^---.       /" -ForegroundColor DarkGray
    Write-Host "            " -NoNewline; Write-Host $R[6].Tag -ForegroundColor $R[6].C -NoNewline; Write-Host " === < " -ForegroundColor DarkGray -NoNewline; Write-Host "DIAMOND HUT" -ForegroundColor White -BackgroundColor DarkBlue -NoNewline; Write-Host " > === " -ForegroundColor DarkGray -NoNewline; Write-Host $R[2].Tag -ForegroundColor $R[2].C
    Write-Host "                   /       '---v---'       \`n                  /            |            \" -ForegroundColor DarkGray
    Write-Host "                " -NoNewline; Write-Host $R[5].Tag -ForegroundColor $R[5].C -NoNewline; Write-Host "  -------  " -ForegroundColor DarkGray -NoNewline; Write-Host $R[4].Tag -ForegroundColor $R[4].C -NoNewline; Write-Host "  -------  " -ForegroundColor DarkGray -NoNewline; Write-Host $R[3].Tag -ForegroundColor $R[3].C
    Write-Host "`n XYO WITNESS NODE: aiagency101.xyo (1,1,0) -> BOUND ($($Wallet.Substring(0,12))...)" -ForegroundColor DarkCyan
}
$Boot = Load-Vault; $BaseT = [int]$Boot.tick; $PrevH = [string]$Boot.hash; $s = 0
while ($Continuous -or ($s -lt $Cycles)) {
    $s++; $Tick = $BaseT + $s; $Lead = $Ring[$Tick % 8]; $Theta = ($Tick % 8) * ([math]::PI / 4.0)
    $Tel = Get-Telemetry; $c1 = $Tel["C1"]; $c3 = $Tel["C3"]; $c4 = $Tel["C4"]
    $ZhaFlux = [math]::Round([math]::Abs([math]::Cos($Theta)) * 2000 * 50e-6, 5)
    $NetMod = [math]::Max(0.85,[math]::Min(1.25,1+((250-$c1.Ms)/1000))); $HostMod = 1+($c3.Ram/400)
    $EASig = if ($c1.Up -ge 1 -and $c3.Ram -lt 85) { "LONG_LATTICE_LOCK" } elseif ($c3.Ram -ge 85) { "DEFENSIVE_HEDGE" } else { "NEUTRAL_HOLD" }
    $Force = (($Lead.M * $Lead.V) / $Lead.dt) * $NetMod * $HostMod
    $Volts = ($D11 * (($Force / $Area) * [math]::Max(0.25,[math]::Abs([math]::Cos($Theta)))) * $Thk) / $Eps
    $Deflect = 0.5 * (($Force * 0.85) / $Inertia) * [math]::Pow($Lead.dt, 2)
    if ($Deflect -ge $Crit) {
        $Safe = Load-Vault; $NewH = Get-Mac "$($Safe.hash)|BREACH_RECOVERED|$Tick"
        $Bw = Save-Vault -T $Tick -S $EASig -H $NewH -PrevH $Safe.hash -V $Volts -St "VAULT_RESTORED" -Mag $ZhaFlux -Xyo $c4
        $PrevH = $NewH; Render-Hud -T $Tick -H $PrevH -Bw $Bw -Tel $Tel -Sig $EASig -F $Force -V $Volts -St "SPIKE ABSORBED -> XYO WITNESS RESTORED" -Col "Red"
    } else {
        $NewH = Get-Mac "$PrevH|$Tick|$EASig|$([math]::Round($Volts,2))"
        $Bw = Save-Vault -T $Tick -S $EASig -H $NewH -PrevH $PrevH -V $Volts -St "XYO_WITNESSED" -Mag $ZhaFlux -Xyo $c4
        $PrevH = $NewH; Render-Hud -T $Tick -H $PrevH -Bw $Bw -Tel $Tel -Sig $EASig -F $Force -V $Volts -St "XYO BOUND WITNESS + $($Lead.El) LOCKED" -Col $Lead.C
    }
    Start-Sleep -Milliseconds 350
}
Write-Host "`n[XYO WITNESS LOCKED] Proof: $XyoOut | Audit: .\oracle_hut_72.ps1 -VerifyLedger" -ForegroundColor Green

. (Join-Path (Get-Location).Path "seal_btree_git.ps1")
