#!/usr/bin/env python3
import argparse
from datetime import datetime, timezone
import hashlib
import json
from pathlib import Path


def sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def sha256_text(text: str) -> str:
    return sha256_bytes(text.encode("utf-8"))


def sha256_file(path: Path) -> str | None:
    if not path.exists() or not path.is_file():
        return None
    return sha256_bytes(path.read_bytes())


def compute_merkle_root(hex_leaves: list[str]) -> str:
    if not hex_leaves:
        return sha256_text("")
    layer = [h.lower() for h in hex_leaves]
    while len(layer) > 1:
        if len(layer) % 2 == 1:
            layer.append(layer[-1])
        next_layer = []
        for i in range(0, len(layer), 2):
            combined = f"{layer[i]}{layer[i + 1]}"
            next_layer.append(sha256_text(combined))
        layer = next_layer
    return layer[0]


def get_last_ledger_hash(ledger_path: Path) -> str:
    if not ledger_path.exists() or ledger_path.stat().st_size == 0:
        return "0" * 64
    lines = ledger_path.read_text(encoding="utf-8").splitlines()
    for line in reversed(lines):
        s = line.strip()
        if s:
            return sha256_text(s)
    return "0" * 64


def load_manifest_hashes(manifest_path: Path) -> dict:
    if not manifest_path.exists():
        return {}
    try:
        data = json.loads(manifest_path.read_text(encoding="utf-8"))
    except Exception:
        return {}
    if isinstance(data, dict):
        if isinstance(data.get("artifacts"), dict):
            return data["artifacts"]
        if isinstance(data.get("file_hashes"), dict):
            return data["file_hashes"]
    return {}


def main() -> None:
    parser = argparse.ArgumentParser(description="Verify & witness Tron-grid licence stack")
    parser.add_argument("--commit", action="store_true", help="Append witness record to evm_tx_ledger.jsonl and sync state_manifest.json")
    parser.add_argument("--dir", default=".", help="Target Tron-grid directory (default: current directory)")
    args = parser.parse_args()

    grid_dir = Path(args.dir).resolve()
    stack_path = grid_dir / "licence-stack.erc.json"
    ledger_path = grid_dir / "evm_tx_ledger.jsonl"
    manifest_path = grid_dir / "state_manifest.json"
    log_path = grid_dir / "rpc_sink.log"

    if not stack_path.exists():
        raise SystemExit(f"Missing {stack_path}. Run build_licence_stack.py first.")

    stack_doc = json.loads(stack_path.read_text(encoding="utf-8"))
    stack_body = stack_doc.get("licence_stack", {})
    licences = stack_body.get("licences", [])

    licence_report = []
    licence_hashes = []
    all_licences_valid = True

    for item in licences:
        raw = item.get("raw_text", "")
        actual = sha256_text(raw)
        recorded = item.get("sha256")
        matched = (recorded is None) or (actual == recorded)
        if not matched:
            all_licences_valid = False
        licence_hashes.append(actual)
        binding = item.get("token_binding", {})
        licence_report.append({
            "id": item.get("id"),
            "variable_name": item.get("variable_name"),
            "standard": binding.get("standard"),
            "role": binding.get("role"),
            "sha256": actual,
            "recorded_sha256": recorded,
            "integrity_ok": matched,
        })

    concat_stack_hash = sha256_text("".join(licence_hashes))
    recorded_stack_root = stack_body.get("stack_root_sha256")
    stack_root_ok = (recorded_stack_root is None) or (concat_stack_hash == recorded_stack_root)

    # state_manifest.json is excluded from its own artifacts map to avoid self-hash drift
    artifact_names = [
        "licence-stack.erc.json",
        "evm_tx_ledger.jsonl",
        "rpc_sink.log",
    ]
    artifacts = {}
    artifact_sizes = {}
    for name in artifact_names:
        p = grid_dir / name
        artifacts[name] = sha256_file(p)
        artifact_sizes[name] = p.stat().st_size if p.exists() and p.is_file() else 0

    prior_manifest_hashes = load_manifest_hashes(manifest_path)
    drift = {}
    for name, current_h in artifacts.items():
        prev_h = prior_manifest_hashes.get(name)
        if prev_h and current_h and prev_h != current_h:
            drift[name] = {"previous": prev_h, "current": current_h}

    merkle_leaves = [h for h in (licence_hashes + [v for v in artifacts.values() if v]) if h]
    merkle_root = compute_merkle_root(merkle_leaves)

    prev_ledger_hash = get_last_ledger_hash(ledger_path)
    now_iso = datetime.now(timezone.utc).astimezone().isoformat()

    witness_seed = json.dumps({
        "timestamp": now_iso,
        "workspace": str(grid_dir),
        "concat_stack_hash": concat_stack_hash,
        "merkle_root": merkle_root,
        "artifacts": artifacts,
        "prev_ledger_hash": prev_ledger_hash,
    }, sort_keys=True).encode("utf-8")
    witness_hash = sha256_bytes(witness_seed)

    summary = {
        "timestamp": now_iso,
        "workspace": str(grid_dir),
        "all_licences_valid": all_licences_valid,
        "stack_root_ok": stack_root_ok,
        "concat_stack_sha256": concat_stack_hash,
        "merkle_root_sha256": merkle_root,
        "witness_sha256": witness_hash,
        "prev_ledger_sha256": prev_ledger_hash,
        "drift_detected": len(drift) > 0,
        "drift": drift,
        "licences": licence_report,
        "artifacts": artifacts,
        "artifact_bytes": artifact_sizes,
        "committed": False,
    }

    if args.commit:
        ledger_entry = {
            "type": "licence_stack_witness",
            "timestamp": now_iso,
            "witness_sha256": witness_hash,
            "merkle_root_sha256": merkle_root,
            "concat_stack_sha256": concat_stack_hash,
            "prev_ledger_sha256": prev_ledger_hash,
            "standards": stack_body.get("token_bindings", {}).get("standards", []),
            "licences": [
                {
                    "id": r["id"],
                    "standard": r["standard"],
                    "sha256": r["sha256"],
                    "integrity_ok": r["integrity_ok"],
                }
                for r in licence_report
            ],
        }
        with ledger_path.open("a", encoding="utf-8") as fh:
            fh.write(json.dumps(ledger_entry, ensure_ascii=False) + "\n")

        new_ledger_hash = sha256_file(ledger_path)
        artifacts["evm_tx_ledger.jsonl"] = new_ledger_hash
        if log_path.exists():
            with log_path.open("a", encoding="utf-8") as lf:
                lf.write(f"[{now_iso}] WITNESS witness={witness_hash} merkle={merkle_root}\n")
            artifacts["rpc_sink.log"] = sha256_file(log_path)

        merkle_leaves_post = [h for h in (licence_hashes + [v for v in artifacts.values() if v]) if h]
        merkle_root_post = compute_merkle_root(merkle_leaves_post)

        existing_manifest = {}
        if manifest_path.exists():
            try:
                loaded = json.loads(manifest_path.read_text(encoding="utf-8"))
                if isinstance(loaded, dict):
                    existing_manifest = loaded
            except Exception:
                existing_manifest = {}

        existing_manifest.pop("state_manifest.json", None)
        if isinstance(existing_manifest.get("artifacts"), dict):
            existing_manifest["artifacts"].pop("state_manifest.json", None)

        existing_manifest.update({
            "updated_at": now_iso,
            "workspace": str(grid_dir),
            "concat_stack_sha256": concat_stack_hash,
            "merkle_root_sha256": merkle_root_post,
            "latest_witness_sha256": witness_hash,
            "artifacts": artifacts,
        })
        manifest_path.write_text(json.dumps(existing_manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
        summary["committed"] = True
        summary["merkle_root_sha256"] = merkle_root_post
        summary["post_commit_ledger_sha256"] = new_ledger_hash

    print(json.dumps(summary, indent=2, ensure_ascii=False))


if __name__ == "__main__":
    main()
