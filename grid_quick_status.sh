#!/data/data/com.termux/files/home/.termux/files/usr/bin/bash
set -euo pipefail
cd /data/data/com.termux/files/home/Tron-grid
python3 parallel_multi_mirror.py
python3 grid_full_hardening_audit.py
if [ -f impossible_seal_log.jsonl ]; then
  echo "=== RECENT SEALS ==="
  tail -n 3 impossible_seal_log.jsonl
fi
