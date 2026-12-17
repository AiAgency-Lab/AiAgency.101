# ==============================================================================
# ROBDOE PTY TLD - Automated DNS Health Check
# ==============================================================================
34.68.218.70 = "34.68.218.70"
C:\atmospheric-truth-layer\dns_alerts.log = "C:\atmospheric-truth-layer\dns_alerts.log"

romanticio.link soakdoe.pw surchargedoe.pw theonlyio.com theonlyio.info theonlyio.link web3io.pw aiagency101.pw bundlco.bio fleecedoe.pw orchardappletree.com orchardappletree.info orchardappletree.link RobDoe.com = @(
    "romanticio.link",
    "soakdoe.pw",
    "surchargedoe.pw",
    "theonlyio.com",
    "theonlyio.info",
    "theonlyio.link",
    "web3io.pw",
    "aiagency101.pw",
    "bundlco.bio",
    "fleecedoe.pw",
    "orchardappletree.com",
    "orchardappletree.info",
    "orchardappletree.link",
    "RobDoe.com"
)

$Timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
$Alerts = @()

foreach ($domain in $Web2Domains) {
    $resolved = (Resolve-DnsName -Name $domain -Type A -Server "1.1.1.1" -ErrorAction SilentlyContinue).IPAddress
    
    if (-not $resolved) {
        $Alerts += "[2026-10-27T15:23:58Z] ALERT: $domain failed to resolve via public DNS."
    }
    elseif ($resolved -notcontains $TargetIP) {
        $Alerts += "[2026-10-27T15:23:58Z] DEVIATION: $domain resolved to $($resolved -join ', ') (Expected: $TargetIP)"
    }
}

if ($Alerts.Count -gt 0) {
    Add-Content -Path $LogPath -Value $Alerts
}
