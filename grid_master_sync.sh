#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail

GRID_DIR="/data/data/com.termux/files/home/Tron-grid"
DOMAINS_FILE="$GRID_DIR/owned_domains.json"
HOLDINGS_FILE="$GRID_DIR/portfolio_holdings.json"
DOMAIN_SNAP="$GRID_DIR/domain_ownership_snapshot.json"
PORTFOLIO_SNAP="$GRID_DIR/live_portfolio_snapshot.json"
MASTER_JSON="$GRID_DIR/grid_master_snapshot.json"
MASTER_MD="$GRID_DIR/grid_master_snapshot.md"
MASTER_SHA="$GRID_DIR/grid_master_snapshot.sha256"
MASTER_HIST="$GRID_DIR/grid_master_history.jsonl"

DO_COMMIT=0
for arg in "$@"; do
  if [[ "$arg" == "--commit" ]]; then
    DO_COMMIT=1
  fi
done

# 1. Seed full domain inventory if missing or upgradeable
python3 - "$DOMAINS_FILE" << 'PY'
import json
import sys
from pathlib import Path

p = Path(sys.argv[1])
seed_domains = [
    {"domain": "robdoe.com", "kind": "web2", "role": "deed-key"},
    {"domain": "robertdoe.pw", "kind": "web2", "role": "alias"},
    {"domain": "aiagency101.xyo", "kind": "web3", "role": "agency"},
    {"domain": "aiagency101.pw", "kind": "web2", "role": "agency"},
    {"domain": "orchardappletree.com", "kind": "web2", "role": "project"},
    {"domain": "theonlyio.com", "kind": "web2", "role": "project"},
    {"domain": "soakdoe.pw", "kind": "web2", "role": "project"},
    {"domain": "surchargedoe.pw", "kind": "web2", "role": "project"},
    {"domain": "web3io.pw", "kind": "web2", "role": "web3-gateway"},
    {"domain": "romanticio.link", "kind": "web2", "role": "project"},
    {"domain": "bundlco.bio", "kind": "web2", "role": "project"},
    {"domain": "fleecedoe.pw", "kind": "web2", "role": "project"},
    {"domain": "robdoe.brave", "kind": "web3", "role": "identity"},
    {"domain": "fleecedoe.brave", "kind": "web3", "role": "project"},
    {"domain": "soakdoe.her", "kind": "web3", "role": "project"},
    {"domain": "surchargedoe.her", "kind": "web3", "role": "project"},
]

if p.exists():
    cfg = json.loads(p.read_text(encoding="utf-8"))
else:
    cfg = {
        "owner_entity": "Robdoe Pty Tld",
        "portfolio_id": "robdoe.com+1.com",
        "operator_wallet": "0xC21dfD4f3D9726686E25e92048f6963dc9711863",
        "resolver": "1.1.1.1",
        "domains": [],
    }

existing = {d["domain"].strip().lower() for d in cfg.get("domains", []) if isinstance(d, dict) and d.get("domain")}
for item in seed_domains:
    if item["domain"].lower() not in existing:
        cfg.setdefault("domains", []).append(item)

cfg["owner_entity"] = "Robdoe Pty Tld"
cfg["portfolio_id"] = "robdoe.com+1.com"
p.write_text(json.dumps(cfg, indent=2) + "\n", encoding="utf-8")
PY

# 2. Run domain sync and live portfolio snapshot
if [[ -x "$GRID_DIR/domain_grid_sync.sh" ]]; then
  "$GRID_DIR/domain_grid_sync.sh" >/dev/null
fi

if [[ -x "$GRID_DIR/live_portfolio_snapshot.sh" ]]; then
  "$GRID_DIR/live_portfolio_snapshot.sh" >/dev/null
fi


# 2b. Sync Kaggle games & competition telemetry
if [[ -f "$GRID_DIR/kaggle_games_bft.py" ]]; then
  python3 "$GRID_DIR/kaggle_games_bft.py" >/dev/null
fi


# 2c. Run Robdoe web scrapers on circadian + bioelectric cycle
if [[ -f "$GRID_DIR/robdoe_circadian_bioelectric_scraper.py" ]]; then
  python3 "$GRID_DIR/robdoe_circadian_bioelectric_scraper.py" >/dev/null
fi

# 3. Optional ledger commit & IPFS pin
if [[ "$DO_COMMIT" -eq 1 && -f "$GRID_DIR/kinetic_momentum_commit.py" ]]; then
  python3 "$GRID_DIR/kinetic_momentum_commit.py" --pin-ipfs
fi




# 3a-0. Compute External Resonance vs. Internal Resistance metrics
if [[ -f "$GRID_DIR/resonance_resistance_engine.py" ]]; then
  python3 "$GRID_DIR/resonance_resistance_engine.py" >/dev/null
fi

# 3a. Compute 7 colour-coded chakras alignment state
if [[ -f "$GRID_DIR/seven_chakras_grid.py" ]]; then
  python3 "$GRID_DIR/seven_chakras_grid.py" >/dev/null
fi

# 3b. Run BFT 3f+1 Consensus Quorum Engine
if [[ -f "$GRID_DIR/bft_quorum_engine.py" ]]; then
  if [[ "$DO_COMMIT" -eq 1 ]]; then
    python3 "$GRID_DIR/bft_quorum_engine.py" --append-ledger >/dev/null
  else
    python3 "$GRID_DIR/bft_quorum_engine.py" >/dev/null
  fi
fi

# 4. Build unified master snapshot + probe IPFS pins + verify ledger chain
python3 - "$GRID_DIR" "$DOMAIN_SNAP" "$PORTFOLIO_SNAP" "$MASTER_JSON" "$MASTER_MD" "$MASTER_SHA" "$MASTER_HIST" << 'PY'
import hashlib
import json
import subprocess
import sys
from datetime import datetime
from pathlib import Path

grid_dir, dom_p, port_p, m_json_p, m_md_p, m_sha_p, m_hist_p = [Path(x) for x in sys.argv[1:8]]
ts = datetime.now().astimezone().isoformat()

dom_data = json.loads(dom_p.read_text(encoding="utf-8")) if dom_p.exists() else {}
port_data = json.loads(port_p.read_text(encoding="utf-8")) if port_p.exists() else {}

ledger_p = grid_dir / "evm_tx_ledger.jsonl"
manifest_p = grid_dir / "state_manifest.json"

ledger_count = 0
malformed_count = 0
last_pin = None
last_pin_idx = None
last_entry_type = None

if ledger_p.exists():
    for idx, raw in enumerate(ledger_p.read_text(encoding="utf-8").splitlines(), start=1):
        if not raw.strip():
            continue
        ledger_count += 1
        try:
            obj = json.loads(raw)
            last_entry_type = obj.get("type")
            if obj.get("type") == "ipfs_pin":
                last_pin = obj
                last_pin_idx = idx
        except Exception:
            malformed_count += 1

ipfs_status = {"daemon_online": False, "latest_pin_ledger_idx": last_pin_idx, "artifacts": {}}
try:
    pin_ls = subprocess.run(["ipfs", "pin", "ls", "--type=recursive"], capture_output=True, text=True, timeout=6)
    if pin_ls.returncode == 0:
        ipfs_status["daemon_online"] = True
        pinned_set = {ln.split()[0] for ln in pin_ls.stdout.splitlines() if ln.strip()}
        if isinstance(last_pin, dict):
            for art in ("state_manifest.json", "evm_tx_ledger.jsonl"):
                info = last_pin.get(art)
                if not isinstance(info, dict):
                    continue
                v0 = info.get("cid_v0")
                v1 = info.get("cid_v1")
                s0 = subprocess.run(["ipfs", "block", "stat", v0], capture_output=True, text=True, timeout=5) if v0 else None
                s1 = subprocess.run(["ipfs", "block", "stat", v1], capture_output=True, text=True, timeout=5) if v1 else None
                sz0 = next((int(l.split(":")[1].strip()) for l in (s0.stdout.splitlines() if s0 and s0.returncode == 0 else []) if l.startswith("Size:")), None)
                sz1 = next((int(l.split(":")[1].strip()) for l in (s1.stdout.splitlines() if s1 and s1.returncode == 0 else []) if l.startswith("Size:")), None)
                ipfs_status["artifacts"][art] = {
                    "sha256": info.get("sha256"),
                    "cid_v0": v0,
                    "cid_v0_pinned": v0 in pinned_set if v0 else False,
                    "cid_v0_bytes": sz0,
                    "cid_v1": v1,
                    "cid_v1_pinned": v1 in pinned_set if v1 else False,
                    "cid_v1_bytes": sz1,
                    "dag_pb_overhead_bytes": (sz0 - sz1) if (sz0 is not None and sz1 is not None) else None,
                }
except Exception as exc:
    ipfs_status["error"] = str(exc)

prev_sha = None
if m_hist_p.exists():
    hlines = [ln for ln in m_hist_p.read_text(encoding="utf-8").splitlines() if ln.strip()]
    if hlines:
        prev_sha = hashlib.sha256(hlines[-1].encode("utf-8")).hexdigest()

master_payload = {
    "timestamp": ts,
    "entity": "Robdoe Pty Tld",
    "portfolio_id": "robdoe.com+1.com",
    "prev_master_sha256": prev_sha,
    "ledger_health": {
        "total_entries": ledger_count,
        "malformed_entries": malformed_count,
        "last_entry_type": last_entry_type,
        "manifest_exists": manifest_p.exists(),
    },
    "ipfs_pin_verification": ipfs_status,
    "domains_summary": {
        "resolved_count": dom_data.get("resolved_count"),
        "total_tracked_domains": dom_data.get("total_tracked_domains"),
        "domains": dom_data.get("domains", []),
    },
    "portfolio_summary": {
        "price_source": port_data.get("price_source"),
        "sub_portfolios_summary": port_data.get("sub_portfolios_summary"),
        "token_positions_summary": port_data.get("token_positions_summary"),
        "limit_order_check": port_data.get("limit_order_check"),
    },
}

raw = (json.dumps(master_payload, indent=2) + "\n").encode("utf-8")
m_json_p.write_bytes(raw)
digest = hashlib.sha256(raw).hexdigest()
m_sha_p.write_text(f"{digest}  {m_json_p.name}\n", encoding="utf-8")

hist_row = {
    "timestamp": ts,
    "master_sha256": digest,
    "prev_master_sha256": prev_sha,
    "ledger_entries": ledger_count,
    "domains_resolved": f"{dom_data.get('resolved_count')}/{dom_data.get('total_tracked_domains')}",
    "ipfs_online": ipfs_status["daemon_online"],
}
with m_hist_p.open("a", encoding="utf-8") as hf:
    hf.write(json.dumps(hist_row, separators=(",", ":")) + "\n")

sub_tot = (port_data.get("sub_portfolios_summary") or {}).get("total_usd", 0.0)
tok_tot = (port_data.get("token_positions_summary") or {}).get("total_usd", 0.0)
ent_norm = (port_data.get("token_positions_summary") or {}).get("normalized_entropy", 0.0)

md = [
    f"# Tron-Grid Master Telemetry ({ts})",
    f"- **Entity / Portfolio ID:** `Robdoe Pty Tld` | `robdoe.com+1.com`",
    f"- **Master SHA-256:** `{digest}`",
    f"- **Ledger Chain:** `{ledger_count}` entries (`malformed={malformed_count}`, latest=`{last_entry_type}`)",
    f"- **Domains Synced:** `{dom_data.get('resolved_count')}/{dom_data.get('total_tracked_domains')}` resolved",
    f"- **Sub-Portfolios Total:** `${sub_tot:,.2f}` | **Tracked Tokens:** `${tok_tot:,.2f}` (`norm_entropy={ent_norm:.4f}`)",
    f"- **Kubo IPFS Daemon:** `online={ipfs_status['daemon_online']}` (latest pin @ ledger `#{last_pin_idx}`)",
]
for art, info in ipfs_status.get("artifacts", {}).items():
    md.append(
        f"  - `{art}`: v0=`{info['cid_v0']}` (pinned={info['cid_v0_pinned']}, {info['cid_v0_bytes']}B) | "
        f"v1=`{info['cid_v1']}` (pinned={info['cid_v1_pinned']}, {info['cid_v1_bytes']}B) | "
        f"overhead=`{info['dag_pb_overhead_bytes']}B`"
    )

m_md_p.write_text("\n".join(md) + "\n", encoding="utf-8")
print(m_md_p.read_text(encoding="utf-8"))
PY

sha256sum -c "$MASTER_SHA"
if [[ -f "$GRID_DIR/verify_ledger_chain.py" ]]; then
  python3 "$GRID_DIR/verify_ledger_chain.py" --from-first-linked | grep -E "chain_valid|total_entries|warning_count|head_raw_sha256"
fi
