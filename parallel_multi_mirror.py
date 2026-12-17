import hashlib
import json
import shutil
import subprocess
from datetime import datetime, timezone
from pathlib import Path

GRID = Path("/data/data/com.termux/files/home/Tron-grid")
HOME = Path("/data/data/com.termux/files/home")
MIRROR_BUNDLE = GRID / "mirror_bundle"
MIRRORS = [
    MIRROR_BUNDLE,
    HOME / "Tron-grid-mirror-alpha",
    HOME / "Tron-grid-mirror-beta",
]

CANDIDATE_FILES = [
    "domain_ownership_snapshot.json",
    "eula_entity_license.json",
    "EULA_ENTITY_LICENSE.md",
    "grid_master_snapshot.json",
    "kaggle_games_state.json",
    "live_portfolio_snapshot.json",
    "resonance_resistance_state.json",
    "robdoe_scraper_state.json",
    "seven_chakras_state.json",
    "seven_stations_state.json",
    "merkle_root_state.json",
    "impossible_seal_log.jsonl",
]


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def safe_copy(src: Path, dst: Path) -> bool:
    if not src.exists():
        return False
    dst.parent.mkdir(parents=True, exist_ok=True)
    if src.resolve() == dst.resolve():
        return False
    shutil.copy2(src, dst)
    return True


def pin_one_artifact_sequentially(path_obj: Path) -> dict:
    if not path_obj.exists():
        return {"file": path_obj.name, "pinned": False, "cid": "", "error": "missing_file"}
    try:
        add_proc = subprocess.run(
            ["ipfs", "add", "-Q", str(path_obj)],
            capture_output=True,
            text=True,
            timeout=30,
        )
        cid = add_proc.stdout.strip()
        if add_proc.returncode != 0 or not cid:
            return {
                "file": path_obj.name,
                "pinned": False,
                "cid": "",
                "error": (add_proc.stderr or add_proc.stdout).strip() or "ipfs_add_failed",
            }
        pin_proc = subprocess.run(
            ["ipfs", "pin", "add", cid],
            capture_output=True,
            text=True,
            timeout=30,
        )
        ok = pin_proc.returncode == 0
        return {
            "file": path_obj.name,
            "pinned": ok,
            "cid": cid,
            "error": "" if ok else ((pin_proc.stderr or pin_proc.stdout).strip() or "ipfs_pin_failed"),
        }
    except Exception as exc:
        return {"file": path_obj.name, "pinned": False, "cid": "", "error": str(exc)}


def main() -> int:
    MIRROR_BUNDLE.mkdir(parents=True, exist_ok=True)
    artifacts_meta: dict[str, dict] = {}
    staged_for_pin: list[Path] = []

    for fname in CANDIDATE_FILES:
        src = GRID / fname
        if not src.exists():
            continue
        digest = sha256_file(src)
        size_bytes = src.stat().st_size
        bundle_target = MIRROR_BUNDLE / fname
        safe_copy(src, bundle_target)
        artifacts_meta[fname] = {
            "sha256": digest,
            "size_bytes": size_bytes,
        }
        staged_for_pin.append(bundle_target if bundle_target.exists() else src)

    manifest_path = MIRROR_BUNDLE / "parallel_mirror_manifest.json"
    manifest_payload = {
        "updated_utc": datetime.now(timezone.utc).isoformat(),
        "entity": "Robdoe Pty Tld",
        "artifacts": artifacts_meta,
    }
    manifest_path.write_text(json.dumps(manifest_payload, indent=2) + "\n", encoding="utf-8")

    for mdir in MIRRORS:
        mdir.mkdir(parents=True, exist_ok=True)
        for fname in artifacts_meta:
            safe_copy(GRID / fname, mdir / fname)
        safe_copy(manifest_path, mdir / "parallel_mirror_manifest.json")

    pin_results = []
    for item_path in staged_for_pin + [manifest_path]:
        pin_results.append(pin_one_artifact_sequentially(item_path))

    pinned_count = sum(1 for r in pin_results if r["pinned"])
    print(f"MIRRORED_ARTIFACTS : {len(artifacts_meta)}")
    print(f"IPFS_PINS_OK       : {pinned_count}/{len(pin_results)}")
    for r in pin_results:
        status = "PINNED" if r["pinned"] else f"ERR({r['error']})"
        print(f"  - {r['file']}: {status} {r['cid']}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
