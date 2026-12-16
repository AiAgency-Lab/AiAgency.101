#Requires -Version 5.1
$Seal = "ROBDOE_E14_PURE_PS51_v3"
Clear-Host
$global:UnifiedFieldState = [System.Collections.Concurrent.ConcurrentDictionary[string, object]]::new()

$Config = @{
    WorkspaceRoot     = "C:\RobclawD"
    RepoTarget        = "C:\bitcoin-erc721"
    DeploymentDomain  = "aiagency101.pty"
    WalletAnchor      = "0x1ae2af702063d304f8ebac2153c91d79c62e381c"
    SignerKey         = Join-Path $HOME ".ssh\id_robdoe_signer"
    TagPrefix         = "regina-law-bft"
    FoundationalSeeds = @(0.034, 0.052, 0.75, 0.15)
    ClockMHz          = 40
    BaudRate          = 115200
    OllamaPrimary     = "http://127.0.0.1:11434"
    OllamaSecondary   = "http://127.0.0.1:11435"
}

$UserDocs    = [Environment]::GetFolderPath([Environment+SpecialFolder]::MyDocuments)
$LedgerPath  = Join-Path $Config.WorkspaceRoot "Ledger"
$WitnessPath = Join-Path $UserDocs "RobDoe\Witness"
foreach ($Dir in @($Config.WorkspaceRoot, $Config.RepoTarget, $LedgerPath, $WitnessPath)) {
    if (-not (Test-Path $Dir)) { New-Item -ItemType Directory -Path $Dir -Force | Out-Null }
}

$LedgerFile  = Join-Path $LedgerPath "Execution_Ledger.csv"
$WitnessFile = Join-Path $WitnessPath "Execution_Ledger_Witness.csv"
$Header = "Timestamp,NodeID,WalletID,AHS_Fingerprint,Prev_SHA256,PulseClass,Circadian,BioMagMv,Seal,BftRoot,RawPayload"
if (-not (Test-Path $LedgerFile))  { Set-Content -Path $LedgerFile  -Value $Header -Encoding Unicode }
if (-not (Test-Path $WitnessFile)) { Set-Content -Path $WitnessFile -Value $Header -Encoding Unicode }

function Get-CircadianBioelectricVector {
    param([DateTime]$RefTime = (Get-Date))
    $Hrs = $RefTime.TimeOfDay.TotalHours
    $Offset = ($Hrs - 6.0 + 24.0) % 24.0
    $Rad = (2.0 * [Math]::PI * $Offset) / 24.0
    $Wave = [Math]::Round([Math]::Sin($Rad), 6)
    $MemMv = [Math]::Round(-70.0 + (($Wave + 1.0) * 7.5), 4)
    $MagMv = [Math]::Round([Math]::Abs($MemMv), 4)
    $Phase = if ($Hrs -ge 6 -and $Hrs -lt 12) { "DIURNAL_ASCENT" }
             elseif ($Hrs -ge 12 -and $Hrs -lt 18) { "SOLAR_PLATEAU" }
             elseif ($Hrs -ge 18 -and $Hrs -lt 22) { "DUSK_TRANSITION" }
             else { "NOCTURNAL_REST" }
    [PSCustomObject]@{ Wave = $Wave; MagMv = $MagMv; Phase = $Phase }
}

$BftPool = [System.Management.Automation.Runspaces.RunspaceFactory]::CreateRunspacePool(1, 14)
$BftPool.Open()
$BftWorker = {
    param([int]$Idx, [double]$Seed, [int]$Clk, [int]$Baud, [string]$Anchor)
    $Harm = (($Idx + 1) * $Seed * $Clk) / ($Baud / 1000.0)
    $Pay = "E14_N{0:D2}|S{1:F4}|H{2:F8}|A{3}" -f ($Idx + 1), $Seed, $Harm, $Anchor
    $Sha = [System.Security.Cryptography.SHA256]::Create()
    $Bytes = $Sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($Pay))
    $Sha.Dispose()
    return ([BitConverter]::ToString($Bytes) -replace "-", "").ToLowerInvariant()
}

function Invoke-PurePs14NodeBft {
    param([string]$AnchorHash)
    $Jobs = New-Object Collections.Generic.List[object]
    for ($i = 0; $i -lt 14; $i++) {
        $Seed = $Config.FoundationalSeeds[$i % $Config.FoundationalSeeds.Count]
        $PS = [PowerShell]::Create()
        $PS.RunspacePool = $BftPool
        [void]$PS.AddScript($BftWorker).AddArgument($i).AddArgument($Seed).AddArgument($Config.ClockMHz).AddArgument($Config.BaudRate).AddArgument($AnchorHash)
        $Jobs.Add([PSCustomObject]@{ Pipe = $PS; Handle = $PS.BeginInvoke() })
    }
    $Hashes = New-Object string[] 14
    for ($i = 0; $i -lt 14; $i++) {
        $Hashes[$i] = $Jobs[$i].Pipe.EndInvoke($Jobs[$i].Handle)
        $Jobs[$i].Pipe.Dispose()
    }
    $RootSha = [Security.Cryptography.SHA256]::Create()
    $RootBytes = $RootSha.ComputeHash([Text.Encoding]::UTF8.GetBytes(($Hashes -join "|")))
    $RootSha.Dispose()
    return ([BitConverter]::ToString($RootBytes) -replace "-", "").ToLowerInvariant()
}

function Get-SHA1028x8201AHS {
    param([string]$InputString)
    $enc = [Text.Encoding]::Unicode
    $sha = [Security.Cryptography.SHA256]::Create()
    $init = $enc.GetBytes("AHS-INIT-ATMOS-E14")
    $msg = $enc.GetBytes($InputString)
    $buf = New-Object byte[] ($init.Length + $msg.Length)
    [Buffer]::BlockCopy($init, 0, $buf, 0, $init.Length)
    [Buffer]::BlockCopy($msg, 0, $buf, $init.Length, $msg.Length)
    $state = $sha.ComputeHash($buf)
    $lbl = $enc.GetBytes("COMP-E14-8201")
    $loopBuf = New-Object byte[] ($state.Length + 4 + $lbl.Length)
    [Buffer]::BlockCopy($lbl, 0, $loopBuf, ($state.Length + 4), $lbl.Length)
    for ($i = 1; $i -le 8201; $i++) {
        [Buffer]::BlockCopy($state, 0, $loopBuf, 0, $state.Length)
        [Buffer]::BlockCopy([BitConverter]::GetBytes([uint32]$i), 0, $loopBuf, $state.Length, 4)
        $state = $sha.ComputeHash($loopBuf)
    }
    $sb = New-Object Text.StringBuilder 320
    $blkBuf = New-Object byte[] ($state.Length + 4)
    for ($j = 0; $j -lt 5; $j++) {
        [Buffer]::BlockCopy($state, 0, $blkBuf, 0, $state.Length)
        [Buffer]::BlockCopy([BitConverter]::GetBytes([uint32]$j), 0, $blkBuf, $state.Length, 4)
        [void]$sb.Append(([BitConverter]::ToString($sha.ComputeHash($blkBuf)) -replace "-", ""))
    }
    $sha.Dispose()
    return $sb.ToString().Substring(0, 257)
}

function Attach-LatticeIdentity {
    param($Decoded, [double]$GlobalOmega, [string]$OperatorSeal)
    $Sw = [Diagnostics.Stopwatch]::StartNew()
    $NodeId = "E14_" + $env:COMPUTERNAME
    $Ts = $Decoded.WitnessTime
    $Co2 = [Math]::Round((420.0 + (Get-Random -Min -50 -Max 50) / 10), 2)
    $Bio = Get-CircadianBioelectricVector
    $Pay = "E14|Dom:$($Config.DeploymentDomain)|Node:$NodeId|Time:$Ts|CO2:$Co2|Circ:$($Bio.Phase)($($Bio.Wave))|BioMv:$($Bio.MagMv)|Seal:$OperatorSeal"
    $Fp = Get-SHA1028x8201AHS -InputString $Pay
    $Bft = Invoke-PurePs14NodeBft -AnchorHash $Fp
    $Prev = "INITIAL_GENESIS_BLOCK"
    if (Test-Path $LedgerFile) {
        $Last = Get-Content $LedgerFile -Encoding Unicode | Select-Object -Last 1
        if ($Last -and $Last -notmatch "^Timestamp") { $Prev = ($Last.Split(","))[3].Trim('"') }
    }
    $Pulse = if ($Co2 -gt 423.0) { "E14_ELEV_CARBON" } elseif ($Co2 -lt 417.0) { "E14_LOW_CARBON" } else { "E14_COMP_STABLE" }
    $Sw.Stop()
    [PSCustomObject]@{
        Timestamp = $Ts; NodeID = $NodeId; WalletID = $Config.WalletAnchor
        Fingerprint = $Fp; PrevHash = $Prev; PulseClass = $Pulse
        Circadian = "$($Bio.Phase) ($($Bio.Wave))"; BioMagMv = $Bio.MagMv
        Seal = $OperatorSeal; BftRoot = $Bft; RawPayload = $Pay
        LatencyMs = [Math]::Round($Sw.Elapsed.TotalMilliseconds, 3)
    }
}

$Sock = New-Object Net.Sockets.TcpListener([Net.IPAddress]::Any, 0)
$Sock.Start(); $Port = ($Sock.LocalEndpoint).Port; $Sock.Stop()
$Listener = New-Object Net.HttpListener
$Url = "http://localhost:$Port/telemetry/"
$Listener.Prefixes.Add($Url)
$Listener.Start()
Write-Host "[ROBDOE E14 CIRCADIAN + BIOELECTRIC ENGINE ONLINE] -> $Url" -ForegroundColor Green

try {
    while ($Listener.IsListening) {
        $Ctx = $Listener.GetContext()
        $Req = $Ctx.Request; $Resp = $Ctx.Response
        if ($Req.HasEntityBody) {
            $Rdr = New-Object IO.StreamReader($Req.InputStream, $Req.ContentEncoding)
            $Json = $Rdr.ReadToEnd(); $Rdr.Close()
            $Items = @(ConvertFrom-Json -InputObject $Json)
            foreach ($F in $Items) {
                $Dec = [PSCustomObject]@{ WitnessTime = [string]$F."1"; CoherenceK = [string]$F."2"."2" }
                $Rec = Attach-LatticeIdentity -Decoded $Dec -GlobalOmega 0.0 -OperatorSeal $Seal
                $Row = '"{0}","{1}","{2}","{3}","{4}","{5}","{6}","{7}","{8}","{9}","{10}"' -f $Rec.Timestamp, $Rec.NodeID, $Rec.WalletID, $Rec.Fingerprint, $Rec.PrevHash, $Rec.PulseClass, $Rec.Circadian, $Rec.BioMagMv, $Rec.Seal, $Rec.BftRoot, $Rec.RawPayload
                Add-Content -Path $LedgerFile -Value $Row -Encoding Unicode
                Add-Content -Path $WitnessFile -Value $Row -Encoding Unicode
                Write-Host "[LOCKED] $($Rec.Timestamp) | Circadian: $($Rec.Circadian) | BioMag: $($Rec.BioMagMv) mV | BFT: $($Rec.BftRoot)" -ForegroundColor Cyan
            }
            $Resp.StatusCode = 200
            $Buf = [Text.Encoding]::UTF8.GetBytes("{`"status`":`"OK`"}`n")
            $Resp.ContentLength64 = $Buf.Length
            $Resp.OutputStream.Write($Buf, 0, $Buf.Length)
        }
        $Resp.Close()
    }
} finally {
    $Listener.Stop(); $Listener.Close(); $BftPool.Close(); $BftPool.Dispose()
}
