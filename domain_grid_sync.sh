#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail

GRID_DIR="/data/data/com.termux/files/home/Tron-grid"
DOMAINS_FILE="$GRID_DIR/owned_domains.json"
HISTORY_FILE="$GRID_DIR/domain_ownership_history.jsonl"
OUT_JSON="$GRID_DIR/domain_ownership_snapshot.json"
OUT_MD="$GRID_DIR/domain_ownership_snapshot.md"
OUT_SHA="$GRID_DIR/domain_ownership_snapshot.sha256"

python3 - "$DOMAINS_FILE" "$HISTORY_FILE" "$OUT_JSON" "$OUT_MD" "$OUT_SHA" << 'PY'
import hashlib
import json
import shutil
import subprocess
import sys
import urllib.parse
import urllib.request
from datetime import datetime
from pathlib import Path

domains_p, history_p, out_json_p, out_md_p, out_sha_p = [Path(x) for x in sys.argv[1:6]]
ts = datetime.now().astimezone().isoformat()

cfg = json.loads(domains_p.read_text(encoding="utf-8"))
has_dig = shutil.which("dig") is not None

def fetch_json(url: str, timeout: float = 6.0):
    req = urllib.request.Request(
        url,
        headers={"Accept": "application/json", "User-Agent": "TronGrid-DomainSync/3.0"},
    )
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return json.loads(resp.read().decode("utf-8"))

def query_doh(name: str, qtype: str) -> list[str]:
    url = f"https://cloudflare-dns.com/dns-query?name={urllib.parse.quote(name)}&type={urllib.parse.quote(qtype)}"
    try:
        data = fetch_json(url)
        return [ans.get("data", "").strip() for ans in data.get("Answer", []) if ans.get("data")]
    except Exception:
        return []

def query_dig(name: str, qtype: str) -> list[str]:
    try:
        res = subprocess.run(
            ["dig", "@1.1.1.1", "+short", name, qtype],
            capture_output=True,
            text=True,
            timeout=5,
        )
        if res.returncode == 0:
            return [ln.strip() for ln in res.stdout.splitlines() if ln.strip()]
    except Exception:
        pass
    return []

def query_ud_web3(domain_name: str) -> dict:
    # Probe Unstoppable Domains public metadata + resolve endpoints
    endpoints = [
        f"https://api.unstoppabledomains.com/metadata/{urllib.parse.quote(domain_name)}",
        f"https://api.unstoppabledomains.com/resolve/domains/{urllib.parse.quote(domain_name)}",
    ]
    for url in endpoints:
        try:
            data = fetch_json(url)
            if not isinstance(data, dict):
                continue
            meta = data.get("meta") if isinstance(data.get("meta"), dict) else {}
            recs = data.get("records") if isinstance(data.get("records"), dict) else {}
            attrs = data.get("attributes") if isinstance(data.get("attributes"), list) else []
            token_id = data.get("tokenId") or meta.get("tokenId")
            owner = meta.get("owner") or data.get("owner")
            blockchain = meta.get("blockchain") or data.get("blockchain")
            if not blockchain and attrs:
                for a in attrs:
                    if isinstance(a, dict) and str(a.get("trait_type", "")).lower() in ("blockchain", "tld"):
                        blockchain = a.get("value")
            if token_id or owner or recs or data.get("name") == domain_name:
                return {
                    "resolved_web3": True,
                    "token_id": str(token_id) if token_id else None,
                    "owner": owner,
                    "blockchain": blockchain or "unstoppable-registry",
                    "ipfs_hash": recs.get("ipfs.html.value") or recs.get("dweb.ipfs.hash"),
                }
        except Exception:
            continue
    return {"resolved_web3": False, "owner": None, "blockchain": None}

records = []
for item in cfg.get("domains", []):
    dom = item["domain"].strip()
    kind = item.get("kind", "unknown").lower()

    ns = query_dig(dom, "NS") if has_dig else query_doh(dom, "NS")
    a = query_dig(dom, "A") if has_dig else query_doh(dom, "A")
    aaaa = query_dig(dom, "AAAA") if has_dig else query_doh(dom, "AAAA")
    txt = query_dig(dom, "TXT") if has_dig else query_doh(dom, "TXT")
    dns_ok = bool(ns or a or aaaa or txt)

    web3_info = None
    web3_ok = False
    if kind == "web3" or not dns_ok:
        web3_info = query_ud_web3(dom)
        web3_ok = bool((web3_info or {}).get("resolved_web3"))

    resolved = dns_ok or web3_ok
    records.append({
        "domain": dom,
        "kind": item.get("kind", "unknown"),
        "role": item.get("role", "member"),
        "ns": ns,
        "a": a,
        "aaaa": aaaa,
        "txt": txt,
        "dns_resolves": dns_ok,
        "web3": web3_info,
        "resolves": resolved,
    })

prev_sha256 = None
if history_p.exists():
    lines = [ln for ln in history_p.read_text(encoding="utf-8").splitlines() if ln.strip()]
    if lines:
        prev_sha256 = hashlib.sha256(lines[-1].encode("utf-8")).hexdigest()

resolved_count = sum(1 for r in records if r["resolves"])
payload = {
    "timestamp": ts,
    "owner_entity": cfg.get("owner_entity", "Robdoe Pty Tld"),
    "portfolio_id": cfg.get("portfolio_id", "robdoe.com+1.com"),
    "operator_wallet": cfg.get("operator_wallet"),
    "prev_history_sha256": prev_sha256,
    "total_tracked_domains": len(records),
    "resolved_count": resolved_count,
    "domains": records,
}

raw = (json.dumps(payload, indent=2) + "\n").encode("utf-8")
out_json_p.write_bytes(raw)
digest = hashlib.sha256(raw).hexdigest()
out_sha_p.write_text(f"{digest}  {out_json_p.name}\n", encoding="utf-8")

hist_entry = {
    "timestamp": ts,
    "snapshot_sha256": digest,
    "prev_history_sha256": prev_sha256,
    "resolved_count": resolved_count,
    "total_tracked_domains": len(records),
}
with history_p.open("a", encoding="utf-8") as hf:
    hf.write(json.dumps(hist_entry, separators=(",", ":")) + "\n")
PY
sha256sum -c "$OUT_SHA" >/dev/null
