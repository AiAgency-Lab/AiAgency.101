#!/usr/bin/env bash
set -euo pipefail

GRID_DIR="/data/data/com.termux/files/home/Tron-grid"
cd "$GRID_DIR"

VERIFY_JSON="$(python3 verify_ledger_chain.py --from-first-linked --verify-witness-hash)"
WARN_COUNT="$(printf '%s\n' "$VERIFY_JSON" | python3 -c '
import json, sys
data = json.load(sys.stdin)
print(data.get("warning_count", 0))
for w in data.get("warnings") or []:
    print("WARN:", w, file=sys.stderr)
')"

echo "[CHAIN OK] evm_tx_ledger.jsonl links verified (--from-first-linked) | warnings=${WARN_COUNT}"

python3 - << 'PY'
from datetime import datetime, timezone
import hashlib
import json
from pathlib import Path

grid_dir = Path("/data/data/com.termux/files/home/Tron-grid")
manifest_path = grid_dir / "state_manifest.json"
ledger_path = grid_dir / "evm_tx_ledger.jsonl"

def sha256_file(p: Path) -> str:
    return hashlib.sha256(p.read_bytes()).hexdigest()

manifest = {}
if manifest_path.exists():
    try:
        manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    except Exception:
        manifest = {}

lines = []
malformed = 0
last_type = "none"
last_hash = "none"
if ledger_path.exists():
    for raw in ledger_path.read_text(encoding="utf-8").splitlines():
        if not raw.strip():
            continue
        lines.append(raw)
        try:
            obj = json.loads(raw)
            if isinstance(obj, dict) and obj.get("type"):
                last_type = str(obj["type"])
        except Exception:
            malformed += 1
    if lines:
        last_hash = hashlib.sha256(lines[-1].encode("utf-8")).hexdigest()

stack_root = manifest.get("concat_stack_sha256") or manifest.get("stack_root_sha256") or "none"
merkle_root = manifest.get("merkle_root_sha256") or "none"
latest_wit = manifest.get("latest_witness_sha256") or manifest.get("witness_sha256") or "none"
updated = datetime.now(timezone.utc).astimezone().isoformat()

print(f"=== TRON-GRID STATUS: {grid_dir} ===")
print(f"Updated     : {updated}")
print(f"Stack Root  : {stack_root[:12]}  ({stack_root})")
print(f"Merkle Root : {merkle_root[:12]}  ({merkle_root})")
print(f"Latest Wit. : {latest_wit[:12]}  ({latest_wit})")
print(f"Ledger      : {len(lines)} entries (malformed={malformed}) | last_line=#{len(lines)} type={last_type} | last_line_sha256={last_hash[:12]}")
print("--- Artifacts ---")

recorded_arts = manifest.get("artifacts") if isinstance(manifest.get("artifacts"), dict) else {}
for name in ("licence-stack.erc.json", "evm_tx_ledger.jsonl", "rpc_sink.log", "state_manifest.json"):
    p = grid_dir / name
    if not p.exists():
        print(f"  {name:<23} MISSING")
        continue
    cur_h = sha256_file(p)
    sz = p.stat().st_size
    if name == "state_manifest.json":
        print(f"  {name:<23} MANIFEST  {sz:>7}B  cur={cur_h[:12]}  rec=self")
    else:
        rec_entry = recorded_arts.get(name)
        rec_h = rec_entry.get("sha256", "none") if isinstance(rec_entry, dict) else (str(rec_entry) if rec_entry else "none")
        status = "OK" if rec_h != "none" and cur_h == rec_h else "DRIFT"
        print(f"  {name:<23} {status:<9} {sz:>7}B  cur={cur_h[:12]}  rec={rec_h[:12]}")
PY
