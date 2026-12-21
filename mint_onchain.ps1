#Requires -Version 5.1
param(
    [string]$RpcUrl = "http://127.0.0.1:8545",
    [string]$ContractAddress = "",
    [string]$PrivateKey = $env:ORACLE_SIGNER_KEY,
    [switch]$Broadcast
)
$ErrorActionPreference = "Stop"
$BaseDir = (Get-Location).Path
$PayloadFile = Join-Path $BaseDir "erc721_onchain_mint_payload.json"
if (-not (Test-Path $PayloadFile)) { Write-Error "Run .\seal_btree_git.ps1 first to generate erc721_onchain_mint_payload.json" }
$P = Get-Content $PayloadFile -Raw | ConvertFrom-Json
$To = $P.args.to; $Root = $P.args.btreeRoot; $Xyo = $P.args.xyoWitnessHash; $Git = $P.args.gitCommit; $Uri = $P.args.dataUri
Write-Host "================================================================================" -ForegroundColor DarkGray
Write-Host " LOCAL SOVEREIGN ERC-721 MINT DISPATCHER (ZERO CLOUD DEPENDENCY)" -ForegroundColor Cyan
Write-Host "  Target Vault (Self-Custody) : $To" -ForegroundColor White
Write-Host "  B-Tree Root (bytes32)       : $Root" -ForegroundColor Green
Write-Host "  XYO Witness (bytes32)       : $Xyo" -ForegroundColor Yellow
Write-Host "  Git Commit Seal             : $Git" -ForegroundColor Magenta
Write-Host "  On-Chain Data URI Length    : $($Uri.Length) bytes (100% Self-Contained)" -ForegroundColor White
Write-Host "================================================================================" -ForegroundColor DarkGray
if (-not $Broadcast) {
    Write-Host "[DRY-RUN VERIFIED] Ready for local or mainnet broadcast." -ForegroundColor Green
    Write-Host "  1) Deploy : forge create DiamondHutOracleNFT.sol:DiamondHutOracleNFT --rpc-url $RpcUrl --private-key `$env:ORACLE_SIGNER_KEY --constructor-args $To" -ForegroundColor DarkCyan
    Write-Host "  2) Mint   : .\mint_onchain.ps1 -Broadcast -RpcUrl <RPC> -ContractAddress <0x...> -PrivateKey <KEY>" -ForegroundColor DarkCyan
    exit 0
}
if (-not $ContractAddress -or -not $PrivateKey) { Write-Error "Provide -ContractAddress and -PrivateKey (or set `$env:ORACLE_SIGNER_KEY) with -Broadcast." }
if (-not (Get-Command cast -ErrorAction SilentlyContinue)) { Write-Error "Foundry (cast) not found in PATH. Install Foundry or paste args from erc721_onchain_mint_payload.json into Remix." }
& cast send $ContractAddress "mintSeal(address,bytes32,bytes32,string,string)" $To $Root $Xyo $Git $Uri --rpc-url $RpcUrl --private-key $PrivateKey
