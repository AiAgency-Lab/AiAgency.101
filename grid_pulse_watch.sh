#!/data/data/com.termux/files/usr/bin/env bash
set -u
GRID_DIR="/data/data/com.termux/files/home/Tron-grid"
INTERVAL="${1:-120}"

trap 'echo ""; echo "[PULSE] Stopped cleanly."; exit 0' INT TERM

echo "[PULSE] Starting Tron-grid watch (interval=${INTERVAL}s). Press Ctrl+C to stop."
while true; do
  TS="$(date '+%Y-%m-%d %H:%M:%S %Z')"
  "$GRID_DIR/grid_master_sync.sh" --commit >/dev/null 2>&1
  python3 - "$GRID_DIR" "$TS" << 'PY'
import json, sys
from pathlib import Path

g = Path(sys.argv[1])
ts = sys.argv[2]
load = lambda name: json.loads((g / name).read_text(encoding="utf-8")) if (g / name).exists() else {}

bft = load("bft_quorum_state.json")
rr = load("resonance_resistance_state.json")
chak = load("seven_chakras_state.json")

print(
    f"[{ts}] BFT={bft.get('approvals')}/{bft.get('n_validators')} "
    f"(quorum={bft.get('quorum_reached')}) | "
    f"R_ext={rr.get('external_resonance')} R_int={rr.get('internal_resistance')} "
    f"net={rr.get('net_resonance')} ({rr.get('regime')}) | "
    f"Chakras={chak.get('chakras_aligned')}/{chak.get('chakras_total')}"
)
PY
  sleep "$INTERVAL"
done
