# ==============================================================================
# ROBDOENET.COM UNIFIED AUTONOMOUS PIPELINE (B-TREE + DAG + COM5 + ERC721)
# ==============================================================================
param(
    [int]$IntervalSeconds = 60,
    [switch]$RunOnce
)

$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Numerics

$RepoPath      = 'C:\bitcoin-erc721'
$BTreeBuilder  = Join-Path $RepoPath 'build_master_btree.ps1'
$DagBuilder    = Join-Path $RepoPath 'seal_merkle_dag.ps1'
$Com5Builder   = Join-Path $RepoPath 'com5_instant_seal.ps1'
$Com5SealPath  = Join-Path $RepoPath 'ROBDOENET_COM5_HARDWARE_SEAL.json'
$DagSealPath   = Join-Path $RepoPath 'ROBDOENET_MERKLE_DAG_MASTER_SEAL.json'
$BTreeSealPath = Join-Path $RepoPath 'ROBDOENET_MASTER_BTREE_ROOTHASH_SEAL.json'
$DeployMapPath = Join-Path $RepoPath 'ROBDOENET_TREASURY_DEPLOYMENTS.json'
$HeartbeatOut  = Join-Path $RepoPath 'ROBDOENET_AUTONOMOUS_HEARTBEAT.json'
$SignerAddress = '0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266'
$SignerKey     = '0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80'

$MinWeiThreshold = [bigint]::Parse("1000000000000000000") # 1 ETH
$TargetWeiHex    = "0x56bc75e2d63100000"                 # 100 ETH

$DefaultChains = @(
    @{ Id = "31337"; Rpc = "http://127.0.0.1:31337"; Engine = "0x2279B7A0a67DB372996a5FaB50D91eAA73d2eBe6"; Treasury = ""; ERC721 = "" },
    @{ Id = "31334"; Rpc = "http://127.0.0.1:31334"; Engine = "0x959922bE3CAee4b8Cd9a407cc3ac1C251C2007B1"; Treasury = ""; ERC721 = "" },
    @{ Id = "8545";  Rpc = "http://127.0.0.1:8545";  Engine = "0x84CA4aFC3F395ebc0b519680B546Cd604C9c2018"; Treasury = ""; ERC721 = "" },
    @{ Id = "8485";  Rpc = "http://127.0.0.1:8485";  Engine = "0xeab510b0203cf21ae6029e95d7a4475b604a5783"; Treasury = ""; ERC721 = "" }
)

function Invoke-FastRpc([string]$Url, [string]$Method, [string]$ParamsJson = "[]", [int]$TimeoutMs = 250) {
    try {
        $req = [System.Net.HttpWebRequest]::Create($Url)
        $req.Method = "POST"; $req.ContentType = "application/json"
        $req.Timeout = $TimeoutMs; $req.ReadWriteTimeout = $TimeoutMs; $req.Proxy = $null
        $payloadBytes = [System.Text.Encoding]::UTF8.GetBytes("{`"jsonrpc`":`"2.0`",`"method`":`"$Method`",`"params`":$ParamsJson,`"id`":1}")
        $req.ContentLength = $payloadBytes.Length
        $s = $req.GetRequestStream(); $s.Write($payloadBytes, 0, $payloadBytes.Length); $s.Close()
        $resp = $req.GetResponse()
        $r = New-Object System.IO.StreamReader($resp.GetResponseStream())
        $txt = $r.ReadToEnd(); $r.Close(); $resp.Close()
        return ($txt | ConvertFrom-Json).result
    } catch { return $null }
}

function Convert-HexToBigInt([string]$Hex) {
    if ([string]::IsNullOrWhiteSpace($Hex) -or $Hex -eq "0x") { return [bigint]::Zero }
    [bigint]::Parse("00" + ($Hex -replace '^0x', ''), [System.Globalization.NumberStyles]::HexNumber)
}

$Chains = if (Test-Path $DeployMapPath) {
    @([System.IO.File]::ReadAllText($DeployMapPath) | ConvertFrom-Json)
} else {
    $DefaultChains
}
$hasCast = $null -ne (Get-Command "cast" -ErrorAction SilentlyContinue)

$cycle = 0
while ($true) {
    $cycle++
    $nowUtc = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")
    Write-Host "`n================ [CYCLE #$cycle | $nowUtc] ROBDOENET.COM UNIFIED LOOP ================" -ForegroundColor Cyan

    $chainStatuses = @()

    foreach ($c in $Chains) {
        $balHex = Invoke-FastRpc -Url $c.Rpc -Method "eth_getBalance" -Params "[`"$SignerAddress`",`"latest`"]"
        if ($null -eq $balHex) {
            Write-Host ("  [CHAIN {0,-5}] Offline" -f $c.Id) -ForegroundColor Yellow
            $chainStatuses += [PSCustomObject]@{ chain_id = $c.Id; status = "OFFLINE"; signer_eth = 0; treasury = $c.Treasury; erc721 = $c.ERC721; refueled = $false }
            continue
        }

        $wei = Convert-HexToBigInt $balHex
        $eth = [Math]::Round([double]($wei / [bigint]1000000000000000) / 1000.0, 4)
        $refueled = $false

        if ($wei -lt $MinWeiThreshold) {
            if ($hasCast -and -not [string]::IsNullOrWhiteSpace($c.Treasury)) {
                try {
                    cast send $c.Treasury "sustainRelayer(address)" $SignerAddress --rpc-url $c.Rpc --private-key $SignerKey 2>$null | Out-Null
                    $refueled = $true
                } catch {}
            }
            if (-not $refueled) {
                Invoke-FastRpc -Url $c.Rpc -Method "anvil_setBalance" -Params "[`"$SignerAddress`",`"$TargetWeiHex`"]" | Out-Null
                $refueled = $true
            }
            $eth = 100.0
            Write-Host ("  [CHAIN {0,-5}] Auto-Refueled Signer -> 100.0000 ETH" -f $c.Id) -ForegroundColor Magenta
        } else {
            Write-Host ("  [CHAIN {0,-5}] Online | Gas: {1} ETH" -f $c.Id, $eth) -ForegroundColor Green
        }

        $chainStatuses += [PSCustomObject]@{
            chain_id   = $c.Id
            status     = "ONLINE"
            signer_eth = $eth
            treasury   = $c.Treasury
            erc721     = $c.ERC721
            refueled   = $refueled
        }
    }

    # 1. Build B-Tree V3 + 4-Chain State Rollup
    & $BTreeBuilder | Out-Null
    $btreeSeal = [System.IO.File]::ReadAllText($BTreeSealPath) | ConvertFrom-Json

    # 2. Attest 17 Satellites + royal.uk into Merkle-DAG
    & $DagBuilder | Out-Null
    $dagSeal = [System.IO.File]::ReadAllText($DagSealPath) | ConvertFrom-Json

    # 3. Capture Instant COM5 Hardware Seal
    & $Com5Builder | Out-Null
    $com5Seal = [System.IO.File]::ReadAllText($Com5SealPath) | ConvertFrom-Json

    # 4. Anchor COM5 Hardware Root + Merkle-DAG on-chain if contracts are deployed
    $anchoredCount = 0
    $mintedCount   = 0
    if ($hasCast) {
        foreach ($c in $Chains) {
            if (-not [string]::IsNullOrWhiteSpace($c.Treasury)) {
                try {
                    cast send $c.Treasury "anchorBTreeRoot(bytes32,bytes32,uint256)" `
                        $com5Seal.com5_hardware_root `
                        $dagSeal.merkle_dag_roothash `
                        $btreeSeal.total_indexed_keys `
                        --rpc-url $c.Rpc --private-key $SignerKey 2>$null | Out-Null
                    $anchoredCount++
                } catch {}
            }
            if (-not [string]::IsNullOrWhiteSpace($c.ERC721)) {
                try {
                    cast send $c.ERC721 "mintSealedRoot(address,bytes32,bytes32,uint256)" `
                        $c.Engine `
                        $com5Seal.com5_hardware_root `
                        $dagSeal.merkle_dag_roothash `
                        $btreeSeal.total_indexed_keys `
                        --rpc-url $c.Rpc --private-key $SignerKey 2>$null | Out-Null
                    $mintedCount++
                } catch {}
            }
        }
    }

    $heartbeat = [ordered]@{
        schema               = "ROBDOENET.COM-UNIFIED-AUTONOMOUS-HEARTBEAT-V4"
        domain               = "robdoenet.com"
        cycle                = $cycle
        timestamp_utc        = $nowUtc
        com5_hardware_root   = $com5Seal.com5_hardware_root
        merkle_dag_roothash  = $dagSeal.merkle_dag_roothash
        btree_roothash       = $btreeSeal.btree_roothash
        consensus_bind_256   = $btreeSeal.pure_math_metrics.modular_consensus_binding_256
        total_indexed_keys   = $btreeSeal.total_indexed_keys
        satellites_live      = $dagSeal.satellite_live_count
        royal_uk_tls_thumb   = $dagSeal.royal_uk_witness.tls_thumb
        treasuries_anchored  = $anchoredCount
        erc721_seals_minted  = $mintedCount
        chains               = $chainStatuses
    }
    [System.IO.File]::WriteAllText($HeartbeatOut, ($heartbeat | ConvertTo-Json -Depth 6), [System.Text.Encoding]::UTF8)

    Write-Host ("  [UNIFIED SEAL] COM5 Root : {0}" -f $com5Seal.com5_hardware_root) -ForegroundColor Green
    Write-Host ("  [UNIFIED SEAL] DAG Root  : {0} | B-Tree: {1} ({2} keys)" -f $dagSeal.merkle_dag_roothash, $btreeSeal.btree_roothash, $btreeSeal.total_indexed_keys) -ForegroundColor Cyan

    if ($RunOnce) { break }
    Start-Sleep -Seconds $IntervalSeconds
}
