import json, sqlite3
from http.server import BaseHTTPRequestHandler, HTTPServer
from datetime import datetime

DB = "robdoenet_ecogeo.db"
def init_db():
    with sqlite3.connect(DB) as c:
        c.execute("CREATE TABLE IF NOT EXISTS feeds (id INTEGER PRIMARY KEY AUTOINCREMENT, ts TEXT, btree TEXT, xyo TEXT, nav REAL, payload TEXT)")

HTML = """<!DOCTYPE html><html><head><title>RobdoeNet.com // EcoGeo Sovereign Oracle</title>
<style>body{font-family:Segoe UI,monospace;background:#0d1117;color:#c9d1d9;margin:24px}h1{color:#58a6ff}
.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(240px,1fr));gap:14px;margin:18px 0}
.card{background:#161b22;border:1px solid #30363d;border-radius:8px;padding:14px}.val{color:#3fb950;font-weight:bold;word-break:break-all}
pre{background:#161b22;border:1px solid #30363d;padding:14px;border-radius:8px;overflow:auto;color:#7ee787}</style></head>
<body><h1>ROBDOENET.COM // ECOGEO SPATIAL &amp; SOVEREIGN ORACLE</h1>
<div class="grid"><div class="card">Hub Resolver<div class="val">RobdoeNet.com &rarr; aiagency101.xyo</div></div>
<div class="card">Geo Anchor<div class="val">151.0990&deg; E, -33.7047&deg; S (Hornsby NSW)</div></div>
<div class="card">Reconciled NAV<div id="nav" class="val">Loading...</div></div>
<div class="card">Order-4 B-Tree Root<div id="bt" class="val">Loading...</div></div></div>
<h3>Live EcoGeo GeoJSON + Cryptographic Anchor Feed</h3><pre id="raw">Waiting for ingest...</pre>
<script>async function load(){const d=await(await fetch("/api/ecogeo/latest")).json();
if(d.telemetry_metrics){document.getElementById("nav").innerText="$"+Number(d.telemetry_metrics.net_nav_usd).toLocaleString()+" USD";
document.getElementById("bt").innerText="0x"+d.cryptographic_anchors.btree_root_hash;}
document.getElementById("raw").innerText=JSON.stringify(d,null,2);}load();setInterval(load,3000);</script></body></html>"""

class EcoGeoHandler(BaseHTTPRequestHandler):
    def _send(self, code, ctype, body):
        self.send_response(code); self.send_header("Content-Type", ctype); self.end_headers(); self.wfile.write(body)
    def do_GET(self):
        if self.path == "/": self._send(200, "text/html", HTML.encode())
        elif self.path == "/api/ecogeo/latest":
            with sqlite3.connect(DB) as c:
                row = c.execute("SELECT payload FROM feeds ORDER BY id DESC LIMIT 1").fetchone()
            self._send(200, "application/json", (row[0] if row else "{\"status\":\"AWAITING_INGEST\"}").encode())
    def do_POST(self):
        if self.path == "/api/ecogeo/ingest":
            raw = self.rfile.read(int(self.headers.get("Content-Length", 0))).decode("utf-8")
            d = json.loads(raw); anc = d.get("cryptographic_anchors", {}); met = d.get("telemetry_metrics", {})
            with sqlite3.connect(DB) as c:
                c.execute("INSERT INTO feeds (ts,btree,xyo,nav,payload) VALUES (?,?,?,?,?)", (datetime.now().isoformat(), anc.get("btree_root_hash",""), anc.get("xyo_witness_hash",""), met.get("net_nav_usd",0), raw))
            self._send(200, "application/json", json.dumps({"ingested": True, "hub": "RobdoeNet.com"}).encode())

if __name__ == "__main__":
    init_db(); print("[ECOGEO SERVER] Serving RobdoeNet.com EcoGeo Hub on http://0.0.0")
    HTTPServer(("0.0.0.0", 8088), EcoGeoHandler).serve_forever()
