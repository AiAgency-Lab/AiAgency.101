#!/usr/bin/env python3
import argparse
import hashlib
import json
from pathlib import Path


def sha256_file(path: Path) -> str | None:
    if not path.exists() or not path.is_file():
        return None
    return hashlib.sha256(path.read_bytes()).hexdigest()


def short(val: str | None, n: int = 12) -> str:
    if not val:
        return "none"
    return val[:n] if len(val) > n else val


def main() -> None:
    parser = argparse.ArgumentParser(description="Compact status summary for ~/Tron-grid")
    parser.add_argument(
        "--dir",
        default="/data/data/com.termux/files/home/Tron-grid",
        help="Target Tron-grid directory",
    )
    parser.add_argument(
        "--strict",
        action="store_true",
        help="Exit non-zero if any tracked artifact has DRIFT or MISSING status, or ledger has malformed lines",
    )
    args = parser.parse_args()

    grid_dir = Path(args.dir).resolve()
    manifest_path = grid_dir / "state_manifest.json"
    ledger_path = grid_dir / "evm_tx_ledger.jsonl"

    manifest = {}
    if manifest_path.exists():
        try:
            loaded = json.loads(manifest_path.read_text(encoding="utf-8"))
            if isinstance(loaded, dict):
                manifest = loaded
        except Exception as exc:
            print(f"[WARN] Could not parse state_manifest.json: {exc}")

    ledger_entries = []
    malformed_lines = 0
    if ledger_path.exists():
        for idx, line in enumerate(ledger_path.read_text(encoding="utf-8").splitlines(), start=1):
            s = line.strip()
            if not s:
                continue
            try:
                obj = json.loads(s)
                ledger_entries.append((idx, s, obj if isinstance(obj, dict) else {}))
            except Exception:
                malformed_lines += 1

    last_idx, last_raw, last_obj = ledger_entries[-1] if ledger_entries else (0, "", {})
    last_raw_hash = hashlib.sha256(last_raw.encode("utf-8")).hexdigest() if last_raw else None

    print(f"=== TRON-GRID STATUS: {grid_dir} ===")
    print(f"Updated     : {manifest.get('updated_at', 'n/a')}")
    print(f"Stack Root  : {short(manifest.get('concat_stack_sha256'))}  ({manifest.get('concat_stack_sha256', 'n/a')})")
    print(f"Merkle Root : {short(manifest.get('merkle_root_sha256'))}  ({manifest.get('merkle_root_sha256', 'n/a')})")
    print(f"Latest Wit. : {short(manifest.get('latest_witness_sha256'))}  ({manifest.get('latest_witness_sha256', 'n/a')})")
    print(
        f"Ledger      : {len(ledger_entries)} entries (malformed={malformed_lines}) | "
        f"last_line=#{last_idx} type={last_obj.get('type') or 'legacy'} | "
        f"last_line_sha256={short(last_raw_hash)}"
    )

    recorded_artifacts = manifest.get("artifacts") if isinstance(manifest.get("artifacts"), dict) else {}
    names = list(dict.fromkeys([
        "licence-stack.erc.json",
        "evm_tx_ledger.jsonl",
        "rpc_sink.log",
    ] + [k for k in recorded_artifacts.keys() if k != "state_manifest.json"]))

    drift_count = 0
    missing_count = 0

    print("--- Artifacts ---")
    for name in names:
        fp = grid_dir / name
        cur_hash = sha256_file(fp)
        rec_hash = recorded_artifacts.get(name)
        size_b = fp.stat().st_size if fp.exists() and fp.is_file() else 0

        if cur_hash is None:
            status = "MISSING"
            missing_count += 1
        elif rec_hash is None:
            status = "UNTRACKED"
        elif cur_hash == rec_hash:
            status = "OK"
        else:
            status = "DRIFT"
            drift_count += 1

        print(f"  {name:<23} {status:<9} {size_b:>6}B  cur={short(cur_hash)}  rec={short(rec_hash)}")

    m_fp = grid_dir / "state_manifest.json"
    m_hash = sha256_file(m_fp)
    m_size = m_fp.stat().st_size if m_fp.exists() and m_fp.is_file() else 0
    print(f"  {'state_manifest.json':<23} {'MANIFEST':<9} {m_size:>6}B  cur={short(m_hash)}  rec=self")

    if args.strict and (drift_count > 0 or missing_count > 0 or malformed_lines > 0):
        raise SystemExit(1)


if __name__ == "__main__":
    main()
