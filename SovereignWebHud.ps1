$WorkingDir = "C:\bitcoin-erc721"
$Prefix     = "http://127.0.0.1:8888/"
$AnvilRpc   = "http://127.0.0.1:31337"
$PrivKey    = "0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80"

[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$Listener = New-Object System.Net.HttpListener
$Listener.Prefixes.Add($Prefix)
$Listener.Start()

Write-Host "[WEB HUD LIVE] Listening on $Prefix (Press Ctrl+C to stop)" -ForegroundColor Cyan

while ($Listener.IsListening) {
    $Context  = $Listener.GetContext()
    $Request  = $Context.Request
    $Response = $Context.Response
    $Path     = $Request.Url.AbsolutePath

    try {
        if ($Path -eq "/" -or $Path -eq "/index.html") {
            $HtmlBytes = [System.IO.File]::ReadAllBytes((Join-Path $WorkingDir "index.html"))
            $Response.ContentType = "text/html; charset=utf-8"
            $Response.OutputStream.Write($HtmlBytes, 0, $HtmlBytes.Length)
        }
        elseif ($Path -eq "/api/state") {
            $Contracts = if (Test-Path "$WorkingDir\DEPLOYED_CONTRACTS.json") { Get-Content "$WorkingDir\DEPLOYED_CONTRACTS.json" -Raw | ConvertFrom-Json } else { @{} }
            $Dag       = if (Test-Path "$WorkingDir\BTREE_MERKLE_DAG_1296000ARC.json") { Get-Content "$WorkingDir\BTREE_MERKLE_DAG_1296000ARC.json" -Raw | ConvertFrom-Json } else { @{} }
            $Bft       = if (Test-Path "$WorkingDir\BFT_QUORUM_PROOF.json") { Get-Content "$WorkingDir\BFT_QUORUM_PROOF.json" -Raw | ConvertFrom-Json } else { @{} }
            $Ledger    = @()
            if (Test-Path "$WorkingDir\SOVEREIGN_LEDGER.jsonl") {
                $Lines = @(Get-Content "$WorkingDir\SOVEREIGN_LEDGER.jsonl" | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
                foreach ($L in $Lines) { $Ledger += (($L.TrimStart([char]0xFEFF)) | ConvertFrom-Json) }
            }
            $Payload = @{ contracts = $Contracts; dag = $Dag; bft = $Bft; ledger = $Ledger } | ConvertTo-Json -Depth 10 -Compress
            $Bytes   = [System.Text.Encoding]::UTF8.GetBytes($Payload)
            $Response.ContentType = "application/json"
            $Response.OutputStream.Write($Bytes, 0, $Bytes.Length)
        }
        elseif ($Path -eq "/rpc") {
            $Reader  = New-Object System.IO.StreamReader($Request.InputStream)
            $RpcBody = $Reader.ReadToEnd()
            $Res     = Invoke-WebRequest -Uri $AnvilRpc -Method Post -Body $RpcBody -ContentType "application/json" -UseBasicParsing
            $Bytes   = [System.Text.Encoding]::UTF8.GetBytes($Res.Content)
            $Response.ContentType = "application/json"
            $Response.OutputStream.Write($Bytes, 0, $Bytes.Length)
        }
        elseif ($Path -eq "/action/compound") {
            if (Test-Path "$WorkingDir\VAULT_ADDRESS.txt") {
                $VAddr = (Get-Content "$WorkingDir\VAULT_ADDRESS.txt" -Raw).Trim()
                & cast send $VAddr "compoundAndDistribute()" --rpc-url $AnvilRpc --private-key $PrivKey | Out-Null
            }
            $Bytes = [System.Text.Encoding]::UTF8.GetBytes('{"status":"ok"}')
            $Response.ContentType = "application/json"
            $Response.OutputStream.Write($Bytes, 0, $Bytes.Length)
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









