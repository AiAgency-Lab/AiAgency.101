#!/usr/bin/env python3
import argparse
import hashlib
import json
from pathlib import Path


def sha256_text(text: str) -> str:
    return hashlib.sha256(text.encode("utf-8")).hexdigest()


def compute_witness_sha256(
    entry: dict,
    workspace_str: str,
    artifacts: dict,
    recorded_prev: str | None,
) -> str | None:
    ts = entry.get("timestamp")
    concat_stack_hash = entry.get("concat_stack_sha256")
    merkle_root = entry.get("merkle_root_sha256")
    if not all(isinstance(v, str) and v for v in (ts, concat_stack_hash, merkle_root)):
        return None
    seed = json.dumps({
        "timestamp": ts,
        "workspace": workspace_str,
        "concat_stack_hash": concat_stack_hash,
        "merkle_root": merkle_root,
        "artifacts": artifacts,
        "prev_ledger_hash": recorded_prev if recorded_prev is not None else ("0" * 64),
    }, sort_keys=True).encode("utf-8")
    return hashlib.sha256(seed).hexdigest()


def verify_ledger(
    ledger_path: Path,
    strict_genesis: bool = False,
    from_first_linked: bool = False,
    verify_witness_hash: bool = False,
) -> dict:
    if not ledger_path.exists():
        raise SystemExit(f"Ledger not found: {ledger_path}")

    grid_dir = ledger_path.resolve().parent
    manifest_path = grid_dir / "state_manifest.json"
    manifest_workspace = str(grid_dir)
    manifest_artifacts: dict = {}
    if manifest_path.exists():
        try:
            m_data = json.loads(manifest_path.read_text(encoding="utf-8"))
            if isinstance(m_data, dict):
                if isinstance(m_data.get("workspace"), str) and m_data["workspace"]:
                    manifest_workspace = m_data["workspace"]
                if isinstance(m_data.get("artifacts"), dict):
                    manifest_artifacts = m_data["artifacts"]
        except Exception:
            pass

    raw_lines = ledger_path.read_text(encoding="utf-8").splitlines()
    entries = []
    for idx, line in enumerate(raw_lines, start=1):
        if line.strip():
            entries.append((idx, line, line.strip()))

    if not entries:
        return {
            "ledger": str(ledger_path),
            "from_first_linked": from_first_linked,
            "verify_witness_hash": verify_witness_hash,
            "total_entries": 0,
            "chain_valid": True,
            "warnings": [],
            "checks": [],
        }

    genesis_zero = "0" * 64
    prev_raw_hash = None
    prev_stripped_hash = None
    checks = []
    warnings = []
    chain_valid = True
    chain_started = not from_first_linked

    for seq, (line_no, raw_line, stripped_line) in enumerate(entries, start=1):
        raw_hash = sha256_text(raw_line)
        stripped_hash = sha256_text(stripped_line)

        record_info = {
            "seq": seq,
            "line": line_no,
            "json_valid": False,
            "type": None,
            "prev_link_status": "unchecked",
            "expected_prev_sha256": prev_raw_hash,
            "recorded_prev_sha256": None,
            "raw_line_sha256": raw_hash,
            "stripped_line_sha256": stripped_hash,
            "witness_hash_status": "not_checked",
            "ok": False,
            "notes": [],
        }

        try:
            obj = json.loads(stripped_line)
            record_info["json_valid"] = True
            if isinstance(obj, dict):
                entry_type = obj.get("type")
                record_info["type"] = entry_type
                recorded_prev = obj.get("prev_ledger_sha256")
                record_info["recorded_prev_sha256"] = recorded_prev

                if from_first_linked and not chain_started:
                    if recorded_prev is None:
                        record_info["prev_link_status"] = "pre_chain_skipped"
                        record_info["ok"] = True
                        record_info["notes"].append("Skipped pre-chain entry before first prev_ledger_sha256")
                    else:
                        chain_started = True
                        record_info["prev_link_status"] = "first_linked_anchor"
                        record_info["ok"] = True
                        record_info["notes"].append(
                            f"Chain verification anchored at first linked entry (prev={recorded_prev})"
                        )
                elif seq == 1:
                    if recorded_prev is None:
                        record_info["prev_link_status"] = "genesis_no_prev_field"
                        if strict_genesis:
                            record_info["notes"].append("Missing prev_ledger_sha256 on first entry")
                        else:
                            record_info["ok"] = True
                    elif recorded_prev == genesis_zero:
                        record_info["prev_link_status"] = "genesis_zero_hash"
                        record_info["ok"] = True
                    else:
                        record_info["prev_link_status"] = "genesis_prior_hash"
                        record_info["ok"] = True
                        record_info["notes"].append("First entry references prior external state hash")
                else:
                    if recorded_prev is None:
                        record_info["prev_link_status"] = "missing_prev_hash"
                        record_info["notes"].append("Missing prev_ledger_sha256")
                    elif recorded_prev == prev_raw_hash:
                        record_info["prev_link_status"] = "matched_raw_line"
                        record_info["ok"] = True
                    elif recorded_prev == prev_stripped_hash:
                        record_info["prev_link_status"] = "matched_stripped_line"
                        record_info["ok"] = True
                        record_info["notes"].append("Matched stripped line hash (trailing whitespace differed)")
                    else:
                        record_info["prev_link_status"] = "mismatch"
                        record_info["notes"].append(
                            f"Expected {prev_raw_hash}, got {recorded_prev}"
                        )

                if verify_witness_hash and entry_type == "licence_stack_witness":
                    recorded_w = obj.get("witness_sha256")
                    recomputed_w = compute_witness_sha256(
                        obj,
                        workspace_str=manifest_workspace,
                        artifacts=manifest_artifacts,
                        recorded_prev=recorded_prev,
                    )
                    if not recorded_w:
                        record_info["witness_hash_status"] = "missing_witness_sha256_warning"
                        warn_msg = f"Entry #{seq} (line {line_no}): missing witness_sha256"
                        record_info["notes"].append(warn_msg)
                        warnings.append(warn_msg)
                    elif recomputed_w is None:
                        record_info["witness_hash_status"] = "missing_seed_fields_warning"
                        warn_msg = f"Entry #{seq} (line {line_no}): missing seed fields to recompute witness_sha256"
                        record_info["notes"].append(warn_msg)
                        warnings.append(warn_msg)
                    elif recorded_w == recomputed_w:
                        record_info["witness_hash_status"] = "matched"
                    else:
                        record_info["witness_hash_status"] = "historical_or_post_manifest_mismatch"
                        warn_msg = (
                            f"Entry #{seq} (line {line_no}): witness_sha256 differs against current manifest "
                            f"(recomputed={recomputed_w}, recorded={recorded_w})"
                        )
                        record_info["notes"].append(warn_msg)
                        warnings.append(warn_msg)
            else:
                record_info["notes"].append("Top-level JSON value is not an object")
        except json.JSONDecodeError as exc:
            record_info["notes"].append(f"Invalid JSON: {exc}")

        if not record_info["ok"]:
            chain_valid = False

        checks.append(record_info)
        prev_raw_hash = raw_hash
        prev_stripped_hash = stripped_hash

    return {
        "ledger": str(ledger_path),
        "from_first_linked": from_first_linked,
        "verify_witness_hash": verify_witness_hash,
        "total_entries": len(entries),
        "chain_valid": chain_valid,
        "warning_count": len(warnings),
        "warnings": warnings,
        "head_raw_sha256": prev_raw_hash,
        "checks": checks,
    }


def main() -> None:
    parser = argparse.ArgumentParser(description="Verify prev_ledger_sha256 links in evm_tx_ledger.jsonl")
    parser.add_argument(
        "--ledger",
        default="/data/data/com.termux/files/home/Tron-grid/evm_tx_ledger.jsonl",
        help="Path to evm_tx_ledger.jsonl",
    )
    parser.add_argument(
        "--strict-genesis",
        action="store_true",
        help="Require prev_ledger_sha256 to be present on entry #1",
    )
    parser.add_argument(
        "--from-first-linked",
        action="store_true",
        help="Skip leading entries without prev_ledger_sha256 and verify links from the first linked entry onward",
    )
    parser.add_argument(
        "--verify-witness-hash",
        action="store_true",
        help="Recompute witness_sha256 on licence_stack_witness entries and report non-fatal warnings on mismatch",
    )
    args = parser.parse_args()

    result = verify_ledger(
        Path(args.ledger),
        strict_genesis=args.strict_genesis,
        from_first_linked=args.from_first_linked,
        verify_witness_hash=args.verify_witness_hash,
    )
    print(json.dumps(result, indent=2, ensure_ascii=False))
    if not result["chain_valid"]:
        raise SystemExit(1)


if __name__ == "__main__":
    main()
