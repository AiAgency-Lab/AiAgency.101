#!/usr/bin/env bash
set -euo pipefail

GRID_DIR="/data/data/com.termux/files/home/Tron-grid"
TMP_DIR="/data/data/com.termux/files/usr/tmp"
mkdir -p "$TMP_DIR"
cd "$GRID_DIR"

echo "=== 1. RUN TRACKER & SEAL SUMMARY ==="
python3 - << 'PY'
import json
from pathlib import Path

grid = Path("/data/data/com.termux/files/home/Tron-grid")
tracker_p = grid / "grid_run_tracker.jsonl"
seal_p = grid / "impossible_seal_log.jsonl"
state_p = grid / "merkle_root_state.json"

if state_p.exists():
    st = json.loads(state_p.read_text(encoding="utf-8"))
    print(f"Active Merkle Root : {st.get('merkle_root')}")
    print(f"Ledger Entries     : {st.get('ledger_entries')} (head={st.get('ledger_head_prefix')})")
    print(f"Latest Seal Hash   : {st.get('latest_seal_hash')}")

if tracker_p.exists():
    runs = [json.loads(ln) for ln in tracker_p.read_text(encoding="utf-8").splitlines() if ln.strip()]
    print(f"Recorded Runs      : {len(runs)}")
    for i, r in enumerate(runs[-5:], start=max(1, len(runs) - 4)):
        seal_h = (r.get("seal") or {}).get("seal_hash", "")[:12]
        print(f"  run[{i}] ts={r.get('timestamp_utc')} | entries={r.get('ledger_entries')} | seal={seal_h}...")

if seal_p.exists():
    seals = [json.loads(ln) for ln in seal_p.read_text(encoding="utf-8").splitlines() if ln.strip()]
    print(f"Seal Chain Length  : {len(seals)}")
PY

echo ""
echo "=== 2. NON-DESTRUCTIVE TAMPER DRILL ==="
python3 - << 'PY'
import hashlib, json, shutil
from pathlib import Path

src = Path("/data/data/com.termux/files/home/Tron-grid/impossible_seal_log.jsonl")
drill_copy = Path("/data/data/com.termux/files/usr/tmp/tamper_drill_seal_log.jsonl")
shutil.copy2(src, drill_copy)

lines = [json.loads(ln) for ln in drill_copy.read_text(encoding="utf-8").splitlines() if ln.strip()]
if len(lines) >= 2:
    orig_m = str(lines[0].get("merkle_root", ""))
    flipped_m = ("0" if orig_m[:1] != "0" else "1") + orig_m[1:]
    lines[0]["merkle_root"] = flipped_m

    digest_breaks = []
    link_breaks = []
    prev_hash = None
    for idx, obj in enumerate(lines, start=1):
        stored = obj.get("seal_hash")
        payload = {k: v for k, v in obj.items() if k != "seal_hash"}
        comp = hashlib.sha256(json.dumps(payload, sort_keys=True, separators=(",", ":")).encode("utf-8")).hexdigest()
        if stored != comp:
            digest_breaks.append(idx)
        expected_prev = None if idx == 1 else prev_hash
        if obj.get("prev_seal_hash") != expected_prev:
            link_breaks.append(idx)
        prev_hash = stored

    print(f"Simulated tamper on entry [1] -> caught digest mismatches at entries: {digest_breaks} | link mismatches at: {link_breaks}")

drill_copy.unlink(missing_ok=True)
PY

echo ""
echo "=== 3. COLD SNAPSHOT ARCHIVE + SHA-256 ==="
TS="$(date -u +%Y%m%dT%H%M%SZ)"
OUT_DIR="/data/data/com.termux/files/home/Tron-grid-archives"
mkdir -p "$OUT_DIR"
ARCHIVE="$OUT_DIR/tron_grid_snapshot_${TS}.tar.gz"

FILES_TO_PACK=()
for f in \
  merkle_root_state.json \
  merkle_root_state.sha256 \
  impossible_seal_log.jsonl \
  grid_run_tracker.jsonl \
  latest_grid_tracker.json \
  hardening_audit_report.json \
  parallel_mirror_manifest.json
do
  [ -e "$GRID_DIR/$f" ] && FILES_TO_PACK+=("$f")
done

if [ "${#FILES_TO_PACK[@]}" -gt 0 ]; then
  tar -czf "$ARCHIVE" -C "$GRID_DIR" "${FILES_TO_PACK[@]}"
  sha256sum "$ARCHIVE" > "${ARCHIVE}.sha256"
  echo "Archived ${#FILES_TO_PACK[@]} files -> $ARCHIVE"
  cat "${ARCHIVE}.sha256"
else
  echo "No snapshot files found to archive."
fi
