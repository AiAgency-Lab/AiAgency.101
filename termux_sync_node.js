const crypto = require('crypto');
const http = require('http');
const fs = require('fs');

const WINDOWS_HUB_IP = "192.168.1.100"; // <-- Replace with your Windows PC's local Wi-Fi IP (ipconfig)
const WINDOWS_HUB_PORT = 8889;
const NODE_ID = "robdoe.termux";

function sendTelemetry() {
    const timestamp = new Date().toISOString();
    const payload = JSON.stringify({
        node: NODE_ID,
        domain: "RobdoeNet.com",
        device: "Motorola-Mobile",
        timestamp: timestamp,
        signature: crypto.createHash('sha256').update(NODE_ID + timestamp).digest('hex')
    });

    const options = {
        hostname: WINDOWS_HUB_IP,
        port: WINDOWS_HUB_PORT,
        path: '/api/termux-checkin',
        method: 'POST',
        headers: {
            'Content-Type': 'application/json',
            'Content-Length': Buffer.byteLength(payload)
        }
    };

    const req = http.request(options, (res) => {
        console.log(`[${timestamp}] Synced with RobdoeNet Windows Hub -> HTTP ${res.statusCode}`);
    });

    req.on('error', (err) => {
        console.log(`[${timestamp}] Offline mode (Saved locally): ${err.message}`);
        fs.appendFileSync('termux_offline_queue.jsonl', payload + '\n');
    });

    req.write(payload);
    req.end();
}

console.log("=== ROBDOENET TERMUX BRIDGE ACTIVE ===");
sendTelemetry();
setInterval(sendTelemetry, 30000); // Sync every 30 seconds
