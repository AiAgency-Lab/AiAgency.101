<#
Run this when ready to mirror your 4 contracts onto Base Sepolia or Arbitrum Sepolia.
Example:
  .\DeployTestnetMirror.ps1 -RpcUrl "https://base.org" -PrivateKey "0xYOUR_TESTNET_PRIVATE_KEY"
#>
param(
    [Parameter(Mandatory=$true)][string]$RpcUrl,
    [Parameter(Mandatory=$true)][string]$PrivateKey,
    [string]$Owner = "0x84CA4aFC3F395ebc0b519680B546Cd604C9c2018"
)
Set-Location "C:\bitcoin-erc721"
$W2 = "0xabf4e0A237E4632b1740fdBe118162aA33b4F5aD"
$W3 = "0x1AE2AF702063d304F8EBAC2153c91D79c62E381c"

Write-Host "[TESTNET MIRROR] Deploying Quad Contracts to $RpcUrl..." -ForegroundColor Cyan
$D1 = ((& forge create .\src\SovereignDomainERC721.sol:SovereignDomainERC721 --rpc-url $RpcUrl --private-key $PrivateKey --broadcast 2>&1) | Out-String)
$A1 = if ($D1 -match "Deployed to:\s*(0x[a-fA-F0-9]{40})") { $Matches[1] } else { throw $D1 }

$WalletsArg = '"[' + "$Owner,$W2,$W3" + ']"'
$D2 = ((& forge create .\src\SovereignCompoundVault.sol:SovereignCompoundVault --rpc-url $RpcUrl --private-key $PrivateKey --broadcast --constructor-args $WalletsArg 500 2>&1) | Out-String)
$A2 = if ($D2 -match "Deployed to:\s*(0x[a-fA-F0-9]{40})") { $Matches[1] } else { throw $D2 }

$SatHashes = @()
for ($s = 0; $s -lt 16; $s++) {
    $Sha = [System.Security.Cryptography.SHA256]::Create()
    $SatHashes += ("0x" + (([System.BitConverter]::ToString($Sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes("ROBDOENET_SAT16_NODE_$s`_BAYSIDE_SYDNEY_AU"))) -replace '-', '').ToLower()))
    $Sha.Dispose()
}
$Sat16Arg = '"[' + ($SatHashes -join ",") + ']"'
$NodesArg = '"[Bayside-Sydney-NSW-AU,Botany-Bay-Node-01,aiagency101.xyo,RobdoeNet.com]"'
$D3 = ((& forge create .\src\RobdoeNetGeoEco1of1.sol:RobdoeNetGeoEco1of1 --rpc-url $RpcUrl --private-key $PrivateKey --broadcast --constructor-args $Owner '"ipfs://sovereign/robdoenet.com"' $NodesArg $Sat16Arg 2>&1) | Out-String)
$A3 = if ($D3 -match "Deployed to:\s*(0x[a-fA-F0-9]{40})") { $Matches[1] } else { throw $D3 }

$D4 = ((& forge create .\src\SovereignStringTheory1of1.sol:SovereignStringTheory1of1 --rpc-url $RpcUrl --private-key $PrivateKey --broadcast --constructor-args $Owner 2>&1) | Out-String)
$A4 = if ($D4 -match "Deployed to:\s*(0x[a-fA-F0-9]{40})") { $Matches[1] } else { throw $D4 }

[ordered]@{ rpc_url = $RpcUrl; owner = $Owner; SovereignDomainERC721 = $A1; SovereignCompoundVault = $A2; RobdoeNetGeoEco1of1 = $A3; SovereignStringTheory1of1 = $A4 } | ConvertTo-Json | Out-File ".\TESTNET_DEPLOYED_CONTRACTS.json" -Encoding utf8 -Force
Write-Host "[TESTNET MIRROR COMPLETE] Saved to TESTNET_DEPLOYED_CONTRACTS.json" -ForegroundColor Green
