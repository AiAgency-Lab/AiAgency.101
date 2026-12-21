#Requires -Version 5.1
function Get-Sha1296000Arcs([string]$InputData) {
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $buf = [System.Text.Encoding]::UTF8.GetBytes("SHA1296000ARCS::" + $InputData)
        for ($arc = 0; $arc -lt 1296000; $arc++) { $buf = $sha.ComputeHash($buf) }
        return "0x" + ([System.BitConverter]::ToString($buf)).Replace("-","").ToLower()
    } finally { $sha.Dispose() }
}
function Get-ShaFast([string]$InputData) {
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try { return "0x" + ([System.BitConverter]::ToString($sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($InputData)))).Replace("-","").ToLower() } finally { $sha.Dispose() }
}
