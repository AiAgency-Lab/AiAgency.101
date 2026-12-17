import hashlib
import json
import subprocess
from datetime import datetime, timezone
from pathlib import Path

GRID = Path("/data/data/com.termux/files/home/Tron-grid")
HOME = Path("/data/data/com.termux/files/home")
MIRRORS = [
    GRID / "mirror_bundle",
    HOME / "Tron-grid-mirror-alpha",
    HOME / "Tron-grid-mirror-beta",
]


def sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def compute_merkle_root(hex_hashes: list[str]) -> str:
    if not hex_hashes:
        return sha256_bytes(b"EMPTY_MERKLE_TREE")
    level = sorted(hex_hashes)
    while len(level) > 1:
        if len(level) % 2 == 1:
            level.append(level[-1])
        nxt = []
        for i in range(0, len(level), 2):
            pair = (level[i] + level[i + 1]).encode("utf-8")
            nxt.append(sha256_bytes(pair))
        level = nxt
    return level[0]


def verify_sidecars() -> dict:
    results = []
    mismatches = 0
    for sc in sorted(GRID.glob("*.sha256")):
        for line in sc.read_text(encoding="utf-8").splitlines():
            if not line.strip():
                continue
            parts = line.strip().split()
            expected, fname = parts[0], parts[-1]
            target = GRID / fname
            if not target.exists():
                mismatches += 1
                results.append({"sidecar": sc.name, "file": fname, "status": "MISSING"})
                continue
            actual = sha256_file(target)
            ok = actual == expected
            if not ok:
                mismatches += 1
            results.append({
                "sidecar": sc.name,
                "file": fname,
                "status": "MATCH" if ok else "MISMATCH",
                "sha256": actual,
            })
    return {"total": len(results), "mismatches": mismatches, "items": results}


def verify_mirrors() -> dict:
    manifest_p = GRID / "mirror_bundle" / "parallel_mirror_manifest.json"
    if not manifest_p.exists():
        return {"manifest_found": False, "mirrors": []}
    mdata = json.loads(manifest_p.read_text(encoding="utf-8"))
    artifacts = mdata.get("artifacts", {})
    mirror_reports = []
    for mdir in MIRRORS:
        if not mdir.exists():
            mirror_reports.append({"mirror": str(mdir), "exists": False, "matched": 0, "issues": len(artifacts)})
            continue
        matched = 0
        issues = 0
        for fname, info in artifacts.items():
            fp = mdir / fname
            if fp.exists() and sha256_file(fp) == info.get("sha256"):
                matched += 1
            else:
                issues += 1
        mirror_reports.append({
            "mirror": str(mdir),
            "exists": True,
            "matched": matched,
            "issues": issues,
        })
    return {"manifest_found": True, "mirrors": mirror_reports}


def verify_ledger() -> dict:
    lp = GRID / "evm_tx_ledger.jsonl"
    if not lp.exists():
        return {"exists": False, "entries": 0, "chain_checks": 0, "chain_breaks": 0}
    lines = [ln for ln in lp.read_text(encoding="utf-8").splitlines() if ln.strip()]
    parsed = []
    parse_errors = 0
    for idx, ln in enumerate(lines, start=1):
        try:
            parsed.append(json.loads(ln))
        except Exception:
            parse_errors += 1
            parsed.append({})

    chain_checks = 0
    chain_breaks = 0
    prev_keys = ("prev_hash", "previous_hash", "parent_hash", "last_hash")
    curr_keys = ("hash", "entry_hash", "tx_hash", "digest")

    for i in range(1, len(parsed)):
        prev_obj = parsed[i - 1]
        curr_obj = parsed[i]
        prev_h = next((prev_obj.get(k) for k in curr_keys if isinstance(prev_obj.get(k), str)), None)
        if not prev_h:
            prev_h = sha256_bytes(lines[i - 1].encode("utf-8"))
        claimed_prev = next((curr_obj.get(k) for k in prev_keys if isinstance(curr_obj.get(k), str)), None)
        if claimed_prev is not None:
            chain_checks += 1
            if claimed_prev != prev_h:
                chain_breaks += 1

    head_raw_sha256 = sha256_bytes(lines[-1].encode("utf-8")) if lines else ""
    return {
        "exists": True,
        "entries": len(lines),
        "parse_errors": parse_errors,
        "chain_checks": chain_checks,
        "chain_breaks": chain_breaks,
        "head_raw_sha256": head_raw_sha256,
    }


def check_ipfs_daemon() -> dict:
    try:
        proc = subprocess.run(["ipfs", "id"], capture_output=True, text=True, timeout=8)
        if proc.returncode == 0:
            info = json.loads(proc.stdout)
            return {"reachable": True, "peer_id": info.get("ID", "")}
        return {"reachable": False, "error": (proc.stderr or proc.stdout).strip()}
    except Exception as exc:
        return {"reachable": False, "error": str(exc)}


def main() -> int:
    sidecars = verify_sidecars()
    mirrors = verify_mirrors()
    ledger = verify_ledger()
    ipfs_status = check_ipfs_daemon()

    leaf_hashes = [item["sha256"] for item in sidecars["items"] if item.get("sha256")]
    if ledger.get("head_raw_sha256"):
        leaf_hashes.append(ledger["head_raw_sha256"])
    merkle_root = compute_merkle_root(leaf_hashes)

    report = {
        "timestamp_utc": datetime.now(timezone.utc).isoformat(),
        "entity": "Robdoe Pty Tld",
        "merkle_root": merkle_root,
        "sidecars": sidecars,
        "mirrors": mirrors,
        "ledger": ledger,
        "ipfs": ipfs_status,
    }

    report_path = GRID / "hardening_audit_report.json"
    report_path.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")

    print(f"MERKLE_ROOT   : {merkle_root}")
    print(f"SIDECARS      : {sidecars['total'] - sidecars['mismatches']}/{sidecars['total']} matched (mismatches={sidecars['mismatches']})")
    for m in mirrors.get("mirrors", []):
        print(f"MIRROR        : {Path(m['mirror']).name} -> matched={m['matched']} issues={m['issues']}")
    print(f"LEDGER        : entries={ledger['entries']} chain_checks={ledger['chain_checks']} chain_breaks={ledger['chain_breaks']} head={ledger['head_raw_sha256'][:16]}...")
    print(f"IPFS DAEMON   : reachable={ipfs_status['reachable']}")
    print(f"REPORT SAVED  : {report_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
