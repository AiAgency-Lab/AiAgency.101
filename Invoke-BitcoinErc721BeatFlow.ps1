Set-StrictMode -Version Latest
Add-Type -AssemblyName System.Numerics

function Invoke-BitcoinErc721BeatFlow {
    [CmdletBinding()]
    param(
        [string]$Repo = "C:\bitcoin-erc721",
        [string]$UpstreamSeal = "0xa66c806e84a20af38951aeefbf7ce79627a1b0800f1edb37603d0e0baaafbffe",
        [string]$UpstreamTx = "0xe4ded2e2d4b2adbf3a3533783ef28d33488c967f4c248ee97ea9cff59456628f",
        [int]$BlockNum = 6742,
        [double]$Bpm = 128.0,
        [int]$Bars = 4,
        [string]$SignerKey = "$HOME\.ssh\id_robdoe_signer",
        [switch]$PushGitHub
    )

    $ErrorActionPreference = "Stop"
    $env:GIT_EDITOR = "true"
    $Utf8NoBom = [Text.UTF8Encoding]::new($false)

    if (-not (Test-Path -LiteralPath $Repo)) {
        throw "Repository not found: $Repo"
    }

    $Sw = [System.Diagnostics.Stopwatch]
    $T0 = $Sw::GetTimestamp()
    $BeatPeriodSec = 60.0 / $Bpm
    $Tau = 2.0 * [Math]::PI

    $BeatFrames = [System.Collections.Generic.List[PSCustomObject]]::new()
    $Sha = [System.Security.Cryptography.SHA256]::Create()

    Write-Host ""
    Write-Host "  +==================================================================+" -ForegroundColor Cyan
    Write-Host "  |   B I T C O I N - E R C 7 2 1  //  B E A T  &  F L O W   S Y N C |" -ForegroundColor Yellow
    Write-Host "  +------------------------------------------------------------------+" -ForegroundColor Cyan

    try {
        for ($bar = 1; $bar -le $Bars; $bar++) {
            $tickNow = $Sw::GetTimestamp()
            $elapsedSec = [double]($tickNow - $T0) / [double]$Sw::Frequency

            # 4/4 Primary Pulse + 7/8 Polyrhythmic Flow Carrier
            $phase4 = (($elapsedSec + ($bar * $BeatPeriodSec)) / $BeatPeriodSec) * ($Tau / 4.0)
            $phase7 = (($elapsedSec + ($bar * $BeatPeriodSec)) / $BeatPeriodSec) * ($Tau / 7.0)
            $groove = [Math]::Round(([Math]::Sin($phase4) + [Math]::Cos($phase7)) / 2.0, 6)
            $cadence = switch ($bar) {
                1 { "DOWNBEAT_KICK" }
                2 { "SYNCOPATED_SNARE" }
                3 { "POLYRHYTHM_HAT" }
                4 { "DROP_FLOW_LOCK" }
                default { "FLOW_PULSE_$bar" }
            }

            $raw = "$UpstreamSeal|$UpstreamTx|BLOCK=$BlockNum|BPM=$Bpm|BAR=$bar|CADENCE=$cadence|GROOVE=$groove|TICK=$tickNow"
            $barHash = ([BitConverter]::ToString($Sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($raw)))).Replace("-", "").ToLowerInvariant()

            $BeatFrames.Add([PSCustomObject]@{
                bar     = $bar
                cadence = $cadence
                bpm     = $Bpm
                groove  = $groove
                tick    = $tickNow
                hash    = $barHash
            })

            Write-Host ("  | BAR {0}/{1} | {2,-17} | Groove={3,9:F6} | {4}.. |" -f $bar, $Bars, $cadence, $groove, $barHash.Substring(0, 14)) -ForegroundColor White
        }

        # Roll all 4 Beat Bars into Final Flow Master Hash
        $concat = ($BeatFrames | ForEach-Object { $_.hash }) -join "|"
        $FlowMasterHash = ([BitConverter]::ToString($Sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($concat)))).Replace("-", "").ToLowerInvariant()
    }
    finally {
        $Sha.Dispose()
    }

    Write-Host "  +------------------------------------------------------------------+" -ForegroundColor Cyan
    Write-Host "  | FLOW MASTER HASH : 0x$FlowMasterHash |" -ForegroundColor Green
    Write-Host "  +==================================================================+" -ForegroundColor Cyan

    $Manifest = [ordered]@{
        protocol       = "BITCOIN-ERC721-BEAT-FLOW-4X7"
        upstreamSeal   = $UpstreamSeal
        upstreamTx     = $UpstreamTx
        anvilBlock     = $BlockNum
        bpm            = $Bpm
        flowMasterHash = "0x$FlowMasterHash"
        bars           = $BeatFrames
    }

    $Json = ($Manifest | ConvertTo-Json -Depth 5) -replace "`r`n", "`n"
    $JsonPath = Join-Path $Repo "BITCOIN_ERC721_BEAT_FLOW_SEAL.json"
    $ShaPath  = Join-Path $Repo "BITCOIN_ERC721_BEAT_FLOW_SEAL.json.sha256"
    [IO.File]::WriteAllText($JsonPath, "$Json`n", $Utf8NoBom)
    [IO.File]::WriteAllText($ShaPath, "$FlowMasterHash  BITCOIN_ERC721_BEAT_FLOW_SEAL.json`n", $Utf8NoBom)

    if ($PushGitHub -and (Get-Command git -ErrorAction SilentlyContinue)) {
        Push-Location $Repo
        $prevEap = $ErrorActionPreference
        $ErrorActionPreference = "Continue"
        try {
            git config core.autocrlf false 2>&1 | Out-Null
            git config core.safecrlf false 2>&1 | Out-Null
            if (Test-Path -LiteralPath $SignerKey) {
                $env:GIT_SSH_COMMAND = 'ssh -i "{0}" -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new' -f $SignerKey
            }

            $Tag = "beat-flow-$BlockNum-$($FlowMasterHash.Substring(0, 12))"
            git add "BITCOIN_ERC721_BEAT_FLOW_SEAL.json" "BITCOIN_ERC721_BEAT_FLOW_SEAL.json.sha256" 2>&1 | Out-Null
            git commit -m "flow(beat-4x7): Block #$BlockNum @ ${Bpm}BPM [flow:$($FlowMasterHash.Substring(0,16))]" --allow-empty 2>&1 | Out-Null
            git tag -f -a $Tag "--message=BeatFlow Block=#$BlockNum BPM=$Bpm FlowHash=0x$FlowMasterHash" 2>&1 | Out-Null

            $rawBr = git rev-parse --abbrev-ref HEAD 2>$null
            $br = if ($null -ne $rawBr) { "$rawBr".Trim() } else { "main" }
            $rems = @(git remote 2>$null | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
            if ($rems.Count -gt 0 -and $br) {
                foreach ($r in $rems) {
                    git push $r $br --tags 2>&1 | Out-Null
                    Write-Host "[BEAT & FLOW PUSHED] Remote=$r ($br) -> Tag=$Tag" -ForegroundColor Magenta
                }
            } else {
                Write-Host "[BEAT & FLOW SEALED] Local Repo=$Repo -> Tag=$Tag" -ForegroundColor Magenta
            }
        }
        finally {
            $ErrorActionPreference = $prevEap
            Pop-Location
        }
    }

    return $Manifest
}
