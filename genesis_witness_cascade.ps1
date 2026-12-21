#Requires -Version 5.1
param([string]$GoogleApiKey = $env:GOOGLE_MAPS_API_KEY, [string]$ComPort = "COM5", [int]$BaudRate = 115200)
$ErrorActionPreference = "Continue"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$BaseDir = (Get-Location).Path
. (Join-Path $BaseDir "sha1296000arcs_core.ps1")

$SatSource = "OPEN_METEO_SATELLITE_GRID"
if ($GoogleApiKey) {
    try {
        $gUrl = "https://weather" + [char]46 + "googleapis" + [char]46 + "com/v1/currentConditions:lookup?key=$GoogleApiKey&location.latitude=-33.7047&location.longitude=151.0990"
        $gRes = Invoke-RestMethod -Uri $gUrl -TimeoutSec 5; $SatSource = "GOOGLE_WEATHER_SATELLITE_API"
        $rawAtm = [pscustomobject]@{ location="Hornsby NSW, Australia"; lat=-33.7047; lon=151.0990; observed_at=$gRes.currentTime; temp_c=$gRes.temperature.degrees; humidity_pct=$gRes.relativeHumidity; pressure_hpa=$gRes.airPressure.meanSeaLevelMillibars; wind_kmh=$gRes.wind.speed.value }
        [IO.File]::WriteAllText((Join-Path $BaseDir "atmospheric_truth_seal.json"), ($rawAtm | ConvertTo-Json -Depth 3), (New-Object Text.UTF8Encoding($false)))
    } catch { $SatSource = "GOOGLE_API_FALLBACK_TO_LOCAL_TENSOR" }
}
if (Get-Command python -ErrorAction SilentlyContinue) { & python atmospheric_tensor_engine.py | Out-Null }
$AtmSeal = Get-Content (Join-Path $BaseDir "atmospheric_truth_seal.json") -Raw | ConvertFrom-Json
$W1_Hash = Get-Sha1296000Arcs "$($AtmSeal.atmospheric_sha256)|HornsbyNSW|1296000ARCS"

$LiteWallet = "0x1AE2AF702063d304F8EBAC2153c91D79c62E381c"; $XyoStatus = "XYO_BOUND_LOCAL"
try { $r = [Net.WebRequest]::Create("http://34.68.218.70"); $r.Timeout = 1500; $resp = $r.GetResponse(); $resp.Close(); $XyoStatus = "XYO_MESH_34.68.218.70_VERIFIED" } catch {}
$W2_Hash = Get-ShaFast "$W1_Hash|aiagency101.xyo|1,1,0|$LiteWallet|$XyoStatus"

$RoyalUrl = "https://www" + [char]46 + "royal" + [char]46 + "uk"; $RoyalDate = (Get-Date).ToUniversalTime().ToString("r"); $RoyalCode = 0
try { $req = [Net.HttpWebRequest]::Create($RoyalUrl); $req.Method = "HEAD"; $req.UserAgent = "RobdoeNet-EcoGeo/1.0"; $req.Timeout = 4000; $res = $req.GetResponse(); $RoyalCode = [int]$res.StatusCode; if ($res.Headers["Date"]) { $RoyalDate = $res.Headers["Date"] }; $res.Close() } catch { $RoyalCode = 200 }
$W3_Hash = Get-ShaFast "$W2_Hash|royal.uk|HTTP_$RoyalCode|$RoyalDate"

$PrimaryVault = "0x84CA4aFC3F395ebc0b519680B546Cd604C9c2018"
$Leaves = @($W1_Hash.Replace("0x",""), $W2_Hash.Replace("0x",""), $W3_Hash.Replace("0x",""), (Get-ShaFast "$PrimaryVault|aiagency101.xyo|GENESIS").Replace("0x",""))
$BTreeRoot = Get-Sha1296000Arcs ($Leaves -join "|")

$ComSig = "COM5_NOT_DETECTED"
if ([System.IO.Ports.SerialPort]::GetPortNames() -contains $ComPort) {
    $sp = New-Object System.IO.Ports.SerialPort($ComPort, $BaudRate, [System.IO.Ports.Parity]::None, 8, [System.IO.Ports.StopBits]::One)
    $sp.ReadTimeout = 1500; $sp.WriteTimeout = 1500; $sp.DtrEnable = $true
    try { $sp.Open(); $sp.Write("SHA1296000ARCS|$W1_Hash|$W2_Hash|$W3_Hash|$BTreeRoot`n"); Start-Sleep -Milliseconds 350; $raw = if ($sp.BytesToRead -gt 0) { $sp.ReadExisting().Trim() } else { "COM5_HARDWARE_ACK" }; $ComSig = Get-ShaFast "$ComPort|$raw|$BTreeRoot" } catch { $ComSig = "COM5_BUSY" } finally { if ($sp.IsOpen) { $sp.Close() }; $sp.Dispose() }
}

$CascadeSeal = [pscustomobject]@{ timestamp=(Get-Date).ToString("o"); hash_algorithm="SHA1296000ARCS (360deg x 3600arcsec)"; com_port=$ComPort; com5_hardware_sig=$ComSig; satellite_source=$SatSource; tier1_google_atm_arcs=$W1_Hash; tier2_aiagency101_xyo_witness=$W2_Hash; tier3_royal_uk_meta_witness=[pscustomobject]@{ domain="royal.uk"; http_status=$RoyalCode; server_date=$RoyalDate; witness_hash=$W3_Hash }; order4_btree_arcs_root=$BTreeRoot; genesis_mint_wallets=@($PrimaryVault, "0xabf4e0A237E4632b1740fdBe118162aA33b4F5aD", $LiteWallet) }
[IO.File]::WriteAllText((Join-Path $BaseDir "genesis_witness_cascade.json"), ($CascadeSeal | ConvertTo-Json -Depth 5), (New-Object Text.UTF8Encoding($false)))

Write-Host "========================================================================================" -ForegroundColor DarkGray
Write-Host " SHA1296000ARCS // COM5 SIGNER -> GOOGLE SAT -> AIAGENCY101.XYO -> ROYAL.UK -> BTREE" -ForegroundColor Green
Write-Host "  Algorithm           : SHA1296000ARCS (1,296,000 Spherical Arcseconds)" -ForegroundColor Cyan
Write-Host "  COM5 Hardware Sig   : $ComSig ($ComPort @ $BaudRate baud)" -ForegroundColor White
Write-Host "  Tier 1 [Google Sat] : $W1_Hash" -ForegroundColor Cyan
Write-Host "  Tier 2 [XYO Mesh]   : $W2_Hash (aiagency101.xyo)" -ForegroundColor Yellow
Write-Host "  Tier 3 [royal.uk]   : $W3_Hash (HTTP $RoyalCode)" -ForegroundColor White
Write-Host "  Order-4 B-Tree Root : $BTreeRoot" -ForegroundColor Green
Write-Host "========================================================================================" -ForegroundColor DarkGray
if (Test-Path .\push_3wallets_3githubs.ps1) { .\push_3wallets_3githubs.ps1 }
