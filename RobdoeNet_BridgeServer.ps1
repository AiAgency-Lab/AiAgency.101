$WorkingDir = "C:\bitcoin-erc721"
$BridgePort = "http://+:8889/"
$LedgerFile = Join-Path $WorkingDir "CROSS_PLATFORM_LEDGER.jsonl"
$RepoUrl    = "https://github.com/AiAgency-Lab/AiAgency.101"

# Ensure Windows Firewall allows local LAN traffic from Termux on port 8889
if (-not (Get-NetFirewallRule -DisplayName "RobdoeNet-Termux-Bridge" -ErrorAction SilentlyContinue)) {
    New-NetFirewallRule -DisplayName "RobdoeNet-Termux-Bridge" -Direction Inbound -LocalPort 8889 -Protocol TCP -Action Allow | Out-Null
}

$Listener = New-Object System.Net.HttpListener
$Listener.Prefixes.Add($BridgePort)
try {
    $Listener.Start()
} catch {
    # Fallback to localhost if not running with full network binding permissions
    $Listener = New-Object System.Net.HttpListener
    $Listener.Prefixes.Add("http://127.0.0")
    $Listener.Start()
}

Write-Host "[BRIDGE LIVE] Listening for Termux & Web requests on port 8889..." -ForegroundColor Cyan

while ($Listener.IsListening) {
    $Context  = $Listener.GetContext()
    $Request  = $Context.Request
    $Response = $Context.Response

    try {
        if ($Request.Url.AbsolutePath -eq "/api/termux-checkin" -and $Request.HttpMethod -eq "POST") {
            $Reader   = New-Object System.IO.StreamReader($Request.InputStream)
            $BodyJson = $Reader.ReadToEnd()
            
            # Log incoming Termux telemetry
            Add-Content -Path $LedgerFile -Value $BodyJson -Encoding utf8
            Write-Host "[TERMUX CHECK-IN] $BodyJson" -ForegroundColor Green

            # Commit & push state update to GitHub
            Set-Location $WorkingDir
            & git add CROSS_PLATFORM_LEDGER.jsonl 2>$null
            & git commit -m "TERMUX_ROBDOENET_SYNC_$(Get-Date -Format 'yyyyMMdd-HHmmss')" --quiet 2>$null
            & git push origin main --quiet 2>$null

            $Reply = [System.Text.Encoding]::UTF8.GetBytes('{"status":"synced","hub":"RobdoeNet-Win5.1"}')
            $Response.ContentType = "application/json"
            $Response.OutputStream.Write($Reply, 0, $Reply.Length)
        }
        elseif ($Request.Url.AbsolutePath -eq "/api/status") {
            $Count = if (Test-Path $LedgerFile) { @(Get-Content $LedgerFile).Count } else { 0 }
            $StatusJson = @{ hub = "RobdoeNet-Win5.1"; termux_events = $Count; timestamp = (Get-Date).ToString("o") } | ConvertTo-Json -Compress
            $Reply = [System.Text.Encoding]::UTF8.GetBytes($StatusJson)
            $Response.ContentType = "application/json"
            $Response.OutputStream.Write($Reply, 0, $Reply.Length)
        }
        else {
            $Response.StatusCode = 404
        }
    } catch {
        $Response.StatusCode = 500
    } finally {
        $Response.Close()
    }
}
