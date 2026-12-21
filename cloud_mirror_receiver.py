import hashlib, hmac, json, os, sqlite3
from http.server import BaseHTTPRequestHandler, HTTPServer
from datetime import datetime

SEED = b"ENGINE-5D::DIAMOND-HUT::XYO-BOUND-WITNESS::QUARTZ-D11"
DB_PATH = "mirror_vault.db"

def init_db():
    with sqlite3.connect(DB_PATH) as c:
        c.execute("CREATE TABLE IF NOT EXISTS mirrors (id INTEGER PRIMARY KEY AUTOINCREMENT, ts TEXT, btree_root TEXT, xyo_hash TEXT, payload TEXT)")

class MirrorHandler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/health":
            self.send_response(200); self.send_header("Content-Type", "application/json"); self.end_headers()
            self.wfile.write(json.dumps({"status": "MIRROR_READY", "node": "34.68.218.70", "mode": "PASSIVE_MIRROR"}).encode())
    def do_POST(self):
        length = int(self.headers.get("Content-Length", 0))
        raw = self.rfile.read(length).decode("utf-8")
        data = json.loads(raw)
        with sqlite3.connect(DB_PATH) as c:
            c.execute("INSERT INTO mirrors (ts, btree_root, xyo_hash, payload) VALUES (?,?,?,?)", (datetime.now().isoformat(), data.get("btree_root_hash",""), data.get("xyo_witness_hash",""), raw))
        self.send_response(200); self.send_header("Content-Type", "application/json"); self.end_headers()
        self.wfile.write(json.dumps({"mirrored": True, "ts": datetime.now().isoformat()}).encode())

if __name__ == "__main__":
    init_db()
    print("[MIRROR] Listening on 0.0.0.0:8080 (Passive Cloud Mirror - Local Node Remains Sovereign)")
    HTTPServer(("0.0.0.0", 8080), MirrorHandler).serve_forever()
