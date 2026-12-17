#!/usr/bin/env bash
set -euo pipefail

GRID_DIR="/data/data/com.termux/files/home/Tron-grid"

strip_ansi() {
  # Strip CSI sequences like ^[[D and raw control chars
  printf '%s' "$1" | sed -E 's/\x1b\[[0-9;?]*[ -/]*[@-~]//g; s/\[[0-9;?]*[A-Za-z]//g; s/[[:cntrl:]]//g'
}

TX_HASH="${TX_HASH:-}"
FROM_ADDR="${FROM_ADDR:-}"
AMOUNT="${AMOUNT:-}"
POOL_LABEL="${POOL_LABEL:-}"

if [[ -z "$TX_HASH" ]]; then
  read -r -p "tx_hash (0x...): " TX_HASH
fi
if [[ -z "$FROM_ADDR" ]]; then
  read -r -p "from_addr (0x...): " FROM_ADDR
fi
if [[ -z "$AMOUNT" ]]; then
  read -r -p "amount (e.g. 0.10): " AMOUNT
fi
if [[ -z "$POOL_LABEL" ]]; then
  read -r -p "pool_label [w4s]: " POOL_LABEL
fi

TX_HASH="$(strip_ansi "$TX_HASH")"
TX_HASH="${TX_HASH//[[:space:]]/}"

FROM_ADDR="$(strip_ansi "$FROM_ADDR")"
FROM_ADDR="${FROM_ADDR//[[:space:]]/}"

AMOUNT="$(strip_ansi "$AMOUNT")"
AMOUNT="${AMOUNT//[[:space:]]/}"

POOL_LABEL="$(strip_ansi "$POOL_LABEL")"
POOL_LABEL="${POOL_LABEL:-w4s}"

if [[ ! "$TX_HASH" =~ ^0x[0-9a-fA-F]{64}$ ]]; then
  echo "Error: tx_hash must be 0x followed by 64 hex characters (got: '$TX_HASH')." >&2
  exit 1
fi

if [[ ! "$FROM_ADDR" =~ ^0x[0-9a-fA-F]{40}$ ]]; then
  echo "Error: from_addr must be 0x followed by 40 hex characters (got: '$FROM_ADDR')." >&2
  exit 1
fi

if [[ -z "$AMOUNT" ]]; then
  echo "Error: amount cannot be empty." >&2
  exit 1
fi

TX_HASH="$TX_HASH" FROM_ADDR="$FROM_ADDR" AMOUNT="$AMOUNT" POOL_LABEL="$POOL_LABEL" GRID_DIR="$GRID_DIR" \
python3 - << 'EOF'
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path

grid_dir = Path(os.environ["GRID_DIR"]).resolve()
ledger_path = grid_dir / "evm_tx_ledger.jsonl"

def sha256_text(text: str) -> str:
    return hashlib.sha256(text.encode("utf-8")).hexdigest()

prev_ledger_hash = "0" * 64
if ledger_path.exists() and ledger_path.stat().st_size > 0:
    for line in reversed(ledger_path.read_text(encoding="utf-8").splitlines()):
        if line.strip():
            prev_ledger_hash = sha256_text(line)
            break

now_iso = datetime.now(timezone.utc).astimezone().isoformat()
entry = {
    "type": "metamask_pool_deposit",
    "timestamp": now_iso,
    "network": "ethereum-mainnet",
    "pool": "MetaMask Pooled Staking",
    "pool_label": os.environ["POOL_LABEL"].strip() or "w4s",
    "from_side_pot": os.environ["FROM_ADDR"],
    "amount": os.environ["AMOUNT"],
    "tx_hash": os.environ["TX_HASH"],
    "prev_ledger_sha256": prev_ledger_hash,
}

serialized = json.dumps(entry, ensure_ascii=False)
with ledger_path.open("a", encoding="utf-8") as fh:
    fh.write(serialized + "\n")

print(json.dumps({
    "appended": entry["type"],
    "pool_label": entry["pool_label"],
    "amount": entry["amount"],
    "tx_hash": entry["tx_hash"],
    "prev_ledger_sha256": prev_ledger_hash,
    "entry_sha256": sha256_text(serialized),
}, indent=2, ensure_ascii=False))
