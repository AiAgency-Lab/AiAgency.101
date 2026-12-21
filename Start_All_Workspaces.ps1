Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$PortHud   = 8888
$PortAnvil = 31337
$HudUrl    = "http://127.0.0.1:$PortHud/"

Write-Host "=======================================================================" -ForegroundColor Cyan
Write-Host " UNIFIED WORKSPACE BOOTSTRAP (POWERSHELL 5.1) | BAYSIDE-SYDNEY-AU" -ForegroundColor Cyan
Write-Host "=======================================================================" -ForegroundColor Cyan

# 1. Verify & install Python packages in C:\AiAgency101\venv
$AiRepo = "C:\AiAgency101"
if (Test-Path $AiRepo) {
    Set-Location $AiRepo
    if (-not (Test-Path ".\venv\Scripts\python.exe")) {
        Write-Host "[PYTHON] Creating virtual environment in C:\AiAgency101\venv..." -ForegroundColor Yellow
        & python -m venv venv
    }
    Write-Host "[PYTHON] Verifying numpy, sympy, requests, pytest in .\venv..." -ForegroundColor Yellow
    & .\venv\Scripts\pip.exe install numpy sympy requests pytest --quiet
    Write-Host "  └─ [OK] Python 3.12.10 environment ready in $AiRepo" -ForegroundColor Green
}

# 2. Repair Web HUD port 8888 & verify Anvil node (31337) in C:\bitcoin-erc721
$EthRepo = "C:\bitcoin-erc721"
if (Test-Path $EthRepo) {
    Set-Location $EthRepo
    if (-not (Get-NetTCPConnection -LocalPort $PortAnvil -State Listen -ErrorAction SilentlyContinue)) {
        if (Test-Path ".\AnvilBootLoader.ps1") { & ".\AnvilBootLoader.ps1" }
    }

    $HudScript = ".\SovereignWebHud.ps1"
    if (Test-Path $HudScript) {
        Stop-ScheduledTask -TaskName "SovereignWebHudServer" -ErrorAction SilentlyContinue
        $RawHud   = Get-Content $HudScript -Raw
        $FixedHud = $RawHud -replace '\$Prefix\s*=\s*"[^"]+"', "`$Prefix     = `"$HudUrl`""
        $FixedHud | Out-File $HudScript -Encoding utf8 -Force
        Start-ScheduledTask -TaskName "SovereignWebHudServer" -ErrorAction SilentlyContinue
        Start-Sleep -Seconds 2
    }
}

# 3. Display unified status & interactive menu
$AnvilLive = [bool](Get-NetTCPConnection -LocalPort $PortAnvil -State Listen -ErrorAction SilentlyContinue)
$HudLive   = [bool](Get-NetTCPConnection -LocalPort $PortHud -State Listen -ErrorAction SilentlyContinue)

Write-Host "`n=======================================================================" -ForegroundColor Cyan
Write-Host " WORKSPACE STATUS SUMMARY" -ForegroundColor Cyan
Write-Host "=======================================================================" -ForegroundColor Cyan
Write-Host ("  ├─ Foundry Anvil Node ($PortAnvil) : {0}" -f $(if ($AnvilLive) { "ONLINE" } else { "OFFLINE" })) -ForegroundColor $(if ($AnvilLive) { "Green" } else { "Red" })
Write-Host ("  ├─ Local Web HUD ($PortHud)       : {0} ($HudUrl)" -f $(if ($HudLive) { "ONLINE" } else { "OFFLINE" })) -ForegroundColor $(if ($HudLive) { "Green" } else { "Red" })
Write-Host "  ├─ Repo 1 (Foundry / PS 5.1)  : C:\bitcoin-erc721" -ForegroundColor Cyan
Write-Host "  └─ Repo 2 (Python / E14)      : C:\AiAgency101" -ForegroundColor Cyan
Write-Host "=======================================================================" -ForegroundColor Cyan

while ($true) {
    Write-Host "`n[SELECT WORKSPACE ACTION]" -ForegroundColor Magenta
    Write-Host "  [1] Launch C:\bitcoin-erc721 Master Console (MasterConsole.ps1)"
    Write-Host "  [2] Launch C:\AiAgency101 PowerShell Console (E14-Console.ps1)"
    Write-Host "  [3] Run C:\AiAgency101 Math Validator & SymPy Engine"
    Write-Host "  [4] Run C:\AiAgency101 XYO Witness & BOM Radar Verification"
    Write-Host "  [5] Open Local Web HUD in Browser ($HudUrl)"
    Write-Host "  [Q] Exit"
    $Sel = (Read-Host "Choice").Trim().ToUpper()

    switch ($Sel) {
        "1" { Set-Location "C:\bitcoin-erc721"; & ".\MasterConsole.ps1" }
        "2" { Set-Location "C:\AiAgency101"; & ".\E14-Console.ps1" }
        "3" {
            Set-Location "C:\AiAgency101"
            & ".\venv\Scripts\python.exe" e14_mathematical_validator.py
            if (Test-Path ".\kotahitanga_sympy.py") { & ".\venv\Scripts\python.exe" kotahitanga_sympy.py }
        }
        "4" {
            Set-Location "C:\AiAgency101"
            & ".\venv\Scripts\python.exe" xyo_witness.py
            if (Test-Path ".\bom_radar.py") { & ".\venv\Scripts\python.exe" bom_radar.py }
        }
        "5" { Start-Process $HudUrl }
        "Q" { return }
        default { Write-Host "Invalid option." -ForegroundColor DarkYellow }
    }
}
