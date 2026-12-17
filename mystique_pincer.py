import argparse, hashlib, json, math, os, subprocess, sys, tarfile, time, urllib.request
from datetime import datetime, timezone
from pathlib import Path

GRID = Path("/data/data/com.termux/files/home/Tron-grid")
ARCH_DIR = Path("/data/data/com.termux/files/home/Tron-grid-archives")
ANCHORS_P = GRID / "evm_anchors.jsonl"
SEAL_JSON_P = GRID / "evm_anchors.seal.json"
SEAL_SHA_P = GRID / "evm_anchors.seal.sha256"
MANIFEST_P = GRID / "seal_pin_manifest.json"
MERKLE_P = GRID / "merkle_root_state.json"
RPC_URL = "https://ethereum-rpc.publicnode.com"

FWD_LEG = "blue"
REV_LEG = "red"
HARMONIC = "80yr_wobble_over_equinox"
AGENCY_RATIO = 0.04
ART = "wushu_taichi_qigong"
NOTE = "4% agency - Wushu, Tai Chi & Qigong | 80yr wobble over equinox | Mystique x Tenet pincer"

ARCHIVE_FILES = [
    "evm_anchors.jsonl",
    "evm_anchors.seal.json",
    "evm_anchors.seal.sha256",
    "seal_pin_manifest.json",
    "merkle_root_state.json",
    "merkle_root_state.sha256",
    "impossible_seal_log.jsonl",
    "grid_run_tracker.jsonl",
    "latest_grid_tracker.json",
    "hardening_audit_report.json",
    "parallel_mirror_manifest.json",
    "12_cycle_grid_runner.py",
    "mystique_pincer.py",
]

def atomic_write(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_name(f".{path.name}.tmp.{os.getpid()}")
    with tmp.open("w", encoding="utf-8") as fh:
        fh.write(text)
        fh.flush()
        os.fsync(fh.fileno())
    os.replace(tmp, path)

def sha256_bytes(b: bytes) -> str:
    return hashlib.sha256(b).hexdigest()

def sha256_file(p: Path) -> str:
    return sha256_bytes(p.read_bytes())

def canonical_sha(obj: dict, drop_key: str) -> str:
    payload = {k: v for k, v in obj.items() if k != drop_key}
    return sha256_bytes(json.dumps(payload, sort_keys=True, separators=(",", ":")).encode("utf-8"))

def equinox_wobble_metrics(now_dt: datetime) -> dict:
    # 80-year tropical wobble cycle anchored at J2000.0 (2000-01-01T12:00:00Z)
    j2000 = datetime(2000, 1, 1, 12, 0, 0, tzinfo=timezone.utc)
    days_since_j2000 = (now_dt - j2000).total_seconds() / 86400.0
    period_days = 80.0 * 365.2422
    phase = (days_since_j2000 % period_days) / period_days
    angle_deg = round(phase * 360.0, 4)
    # Equinox tilt harmonic (-1..+1) and 4% agency steer vector
    tilt_sin = round(math.sin(2.0 * math.pi * phase), 6)
    agency_steer = round(tilt_sin * AGENCY_RATIO, 6)
    return {
        "cycle_years": 80,
        "phase_0_to_1": round(phase, 6),
        "phase_deg": angle_deg,
        "equinox_harmonic_sin": tilt_sin,
        "agency_margin": "4%",
        "agency_steer_delta": agency_steer,
    }

def compute_chain_and_merkle(lines: list[str]):
    prev_h = "0" * 64
    nodes = []
    leaves = []
    for idx, raw in enumerate(lines):
        lh = sha256_bytes(raw.encode("utf-8"))
        ch = sha256_bytes(f"{prev_h}:{lh}".encode("utf-8"))
        nodes.append((idx, prev_h, lh, ch))
        leaves.append(sha256_bytes(f"leaf:{idx}:{lh}".encode("utf-8")))
        prev_h = ch

    if not leaves:
        merkle_root = sha256_bytes(b"empty_merkle_tree")
        depth = 0
    else:
        level = list(leaves)
        depth = 0
        while len(level) > 1:
            if len(level) % 2 == 1:
                level.append(level[-1])
            nxt = []
            for i in range(0, len(level), 2):
                nxt.append(sha256_bytes(f"{level[i]}:{level[i+1]}".encode("utf-8")))
            level = nxt
            depth += 1
        merkle_root = level[0]

    return nodes, prev_h, merkle_root, depth

def rpc_post(method: str, params: list, retries: int = 3):
    for attempt in range(1, retries + 1):
        try:
            req = urllib.request.Request(
                RPC_URL,
                data=json.dumps({"jsonrpc": "2.0", "id": attempt, "method": method, "params": params}).encode("utf-8"),
                headers={"Content-Type": "application/json", "User-Agent": "TronGrid-MystiqueTenet/3.0"},
                method="POST",
            )
            with urllib.request.urlopen(req, timeout=20) as resp:
                body = json.loads(resp.read().decode("utf-8"))
            if "error" in body:
                raise RuntimeError(str(body["error"]))
            return body.get("result")
        except Exception as exc:
            if attempt == retries:
                raise RuntimeError(f"{method} failed after {retries} attempts: {exc}")
            time.sleep(2 ** attempt)

def ipfs_pin(fp: Path) -> str:
    proc = subprocess.run(["ipfs", "add", "--pin=true", "--quieter", str(fp)], capture_output=True, text=True)
    if proc.returncode != 0:
        raise RuntimeError(f"ipfs add failed for {fp.name}: {(proc.stderr or proc.stdout).strip()}")
    out = [ln.strip() for ln in (proc.stdout or "").splitlines() if ln.strip()]
    if not out:
        raise RuntimeError(f"ipfs add empty output for {fp.name}")
    return out[-1]

def ipfs_pinned(cid: str) -> bool:
    if not cid:
        return False
    proc = subprocess.run(["ipfs", "pin", "ls", cid], capture_output=True, text=True)
    return proc.returncode == 0 and cid in (proc.stdout or "")

def load_log():
    lines = []
    seen_blocks = set()
    if ANCHORS_P.is_file():
        for ln in ANCHORS_P.read_text(encoding="utf-8").splitlines():
            if ln.strip():
                lines.append(ln)
                try:
                    obj = json.loads(ln)
                    if obj.get("block_number") is not None:
                        seen_blocks.add(int(obj["block_number"]))
                except Exception:
                    pass
    return lines, seen_blocks

def create_cold_archive() -> tuple[str, str, str, str]:
    ARCH_DIR.mkdir(parents=True, exist_ok=True)
    ts = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ")
    arch_path = ARCH_DIR / f"tron_grid_evm_anchor_{ts}.tar.gz"
    arch_sha_path = Path(f"{arch_path}.sha256")
    present = [name for name in ARCHIVE_FILES if (GRID / name).is_file()]
    with tarfile.open(arch_path, "w:gz") as tf:
        for name in present:
            tf.add(GRID / name, arcname=name)
    arch_sha = sha256_file(arch_path)
    atomic_write(arch_sha_path, f"{arch_sha}  {arch_path.name}\n")
    arch_cid = ipfs_pin(arch_path)
    return arch_path.name, str(arch_path), arch_sha, arch_cid

def seal_all(lines: list[str], blk: dict, blk_num: int, posture: str, wobble: dict, force_archive: bool):
    prev_seal = json.loads(SEAL_JSON_P.read_text(encoding="utf-8")) if SEAL_JSON_P.is_file() else {}
    nodes, chain_hash, merkle_root, depth = compute_chain_and_merkle(lines)
    line_hashes = [n[2] for n in nodes]
    anchors_sha = sha256_file(ANCHORS_P)

    arch_file = prev_seal.get("archive_file")
    arch_path = prev_seal.get("archive_path")
    arch_sha = prev_seal.get("archive_sha256")
    arch_cid = prev_seal.get("archive_ipfs_cid")
    did_archive = False

    seal_obj = {
        "sealed_utc": datetime.now(timezone.utc).isoformat(),
        "posture": posture,
        "fwd_leg": FWD_LEG,
        "rev_leg": REV_LEG,
        "art": ART,
        "agency_margin": "4%",
        "harmonic_cycle": HARMONIC,
        "wobble": wobble,
        "note": NOTE,
        "target_log": "evm_anchors.jsonl",
        "target_file_sha256": anchors_sha,
        "record_count": len(lines),
        "latest_block_number": blk_num,
        "latest_block_hash": blk.get("hash"),
        "merkle_root_sha256": merkle_root,
        "merkle_depth": depth,
        "archive_file": arch_file,
        "archive_path": arch_path,
        "archive_sha256": arch_sha,
        "archive_ipfs_cid": arch_cid,
        "line_sha256s": line_hashes,
        "chain_seal_sha256": chain_hash,
    }
    seal_obj["seal_document_sha256"] = canonical_sha(seal_obj, "seal_document_sha256")
    atomic_write(SEAL_JSON_P, json.dumps(seal_obj, indent=2) + "\n")
    atomic_write(SEAL_SHA_P, f"{seal_obj['seal_document_sha256']}  {SEAL_JSON_P.name}\n")

    if force_archive or not arch_file or not arch_sha or not arch_cid:
        arch_file, arch_path, arch_sha, arch_cid = create_cold_archive()
        did_archive = True
        seal_obj["archive_file"] = arch_file
        seal_obj["archive_path"] = arch_path
        seal_obj["archive_sha256"] = arch_sha
        seal_obj["archive_ipfs_cid"] = arch_cid
        seal_obj["seal_document_sha256"] = canonical_sha(seal_obj, "seal_document_sha256")
        atomic_write(SEAL_JSON_P, json.dumps(seal_obj, indent=2) + "\n")
        atomic_write(SEAL_SHA_P, f"{seal_obj['seal_document_sha256']}  {SEAL_JSON_P.name}\n")

    s_json_cid = ipfs_pin(SEAL_JSON_P)
    s_sha_cid = ipfs_pin(SEAL_SHA_P)

    merkle_state = {
        "kind": "merkle_root_state",
        "generated_utc": datetime.now(timezone.utc).isoformat(),
        "record_count": len(lines),
        "merkle_depth": depth,
        "merkle_root_sha256": merkle_root,
        "chain_seal_sha256": chain_hash,
        "wobble": wobble,
    }
    merkle_state["merkle_state_sha256"] = canonical_sha(merkle_state, "merkle_state_sha256")
    atomic_write(MERKLE_P, json.dumps(merkle_state, indent=2) + "\n")
    m_state_cid = ipfs_pin(MERKLE_P)

    manifest = {
        "kind": "seal_pin_manifest",
        "generated_utc": datetime.now(timezone.utc).isoformat(),
        "posture": posture,
        "fwd_leg": FWD_LEG,
        "rev_leg": REV_LEG,
        "art": ART,
        "agency_margin": "4%",
        "harmonic_cycle": HARMONIC,
        "wobble": wobble,
        "note": NOTE,
        "target_log": "evm_anchors.jsonl",
        "target_file_sha256": anchors_sha,
        "record_count": len(lines),
        "chain_seal_sha256": chain_hash,
        "merkle_root_sha256": merkle_root,
        "seal_document_sha256": seal_obj["seal_document_sha256"],
        "archive_file": arch_file,
        "archive_sha256": arch_sha,
        "archive_ipfs_cid": arch_cid,
        "pinned_seal_files": [
            {"file": "evm_anchors.seal.json", "sha256": sha256_file(SEAL_JSON_P), "ipfs_cid": s_json_cid},
            {"file": "evm_anchors.seal.sha256", "sha256": sha256_file(SEAL_SHA_P), "ipfs_cid": s_sha_cid},
            {"file": "merkle_root_state.json", "sha256": sha256_file(MERKLE_P), "ipfs_cid": m_state_cid},
        ],
    }
    manifest["manifest_sha256"] = canonical_sha(manifest, "manifest_sha256")
    atomic_write(MANIFEST_P, json.dumps(manifest, indent=2) + "\n")
    m_cid = ipfs_pin(MANIFEST_P)
    return seal_obj, manifest, m_cid, did_archive

def reverse_truth_audit(lines: list[str], seal_obj: dict, manifest_obj: dict, m_cid: str):
    nodes, tip_hash, merkle_root, depth = compute_chain_and_merkle(lines)
    for pos in range(len(nodes) - 1, -1, -1):
        idx, exp_prev, lh, ch = nodes[pos]
        if sha256_bytes(f"{exp_prev}:{lh}".encode("utf-8")) != ch:
            return False, f"Reverse link break at index {idx}", tip_hash, merkle_root, depth

    cids = [
        str(seal_obj.get("archive_ipfs_cid", "")).strip(),
        *[str(x.get("ipfs_cid", "")).strip() for x in manifest_obj.get("pinned_seal_files", [])],
        str(m_cid or "").strip(),
    ]
    pins_ok = all(ipfs_pinned(c) for c in cids if c)

    flags = {
        "recs": len(lines) == seal_obj.get("record_count") == manifest_obj.get("record_count"),
        "chain": tip_hash == seal_obj.get("chain_seal_sha256") == manifest_obj.get("chain_seal_sha256"),
        "merkle": merkle_root == seal_obj.get("merkle_root_sha256") == manifest_obj.get("merkle_root_sha256"),
        "log_sha": sha256_file(ANCHORS_P) == seal_obj.get("target_file_sha256") == manifest_obj.get("target_file_sha256"),
        "seal_sha": canonical_sha(seal_obj, "seal_document_sha256") == seal_obj.get("seal_document_sha256"),
        "man_sha": canonical_sha(manifest_obj, "manifest_sha256") == manifest_obj.get("manifest_sha256"),
        "pins": pins_ok,
    }
    ok = all(flags.values())
    detail = ",".join(f"{k}={v}" for k, v in flags.items())
    msg = f"TRUTH_LOCKED ({detail}, merkle_d={depth})" if ok else f"TRUTH_BROKEN ({detail})"
    return ok, msg, tip_hash, merkle_root, depth


WITNESS_P = GRID / "sovereign_witness_bundle.json"
SOVEREIGN_DOMAINS = [
    "robdoe.com",
    "robdoe.com+1.com",
    "robertdoe.pw",
    "aiagency101.xyo",
    "aiagency101.pw",
    "orchardappletree.com",
    "theonlyio.com",
    "soakdoe.pw",
    "surchargedoe.pw",
    "web3io.pw",
]

def emit_sovereign_witness(lines: list[str], seal_obj: dict, manifest_obj: dict, m_cid: str, wobble: dict) -> str:
    reg_payload = {
        "entity": "Robdoe Pty Tld",
        "primary_deed_key": "robdoe.com",
        "domains": SOVEREIGN_DOMAINS,
    }
    reg_sha = sha256_bytes(json.dumps(reg_payload, sort_keys=True, separators=(",", ":")).encode("utf-8"))
    bundle = {
        "kind": "sovereign_witness_bundle",
        "generated_utc": datetime.now(timezone.utc).isoformat(),
        "entity": "Robdoe Pty Tld",
        "primary_deed_key": "robdoe.com",
        "registry_sha256": reg_sha,
        "domains": SOVEREIGN_DOMAINS,
        "record_count": len(lines),
        "latest_block_number": seal_obj.get("latest_block_number"),
        "latest_block_hash": seal_obj.get("latest_block_hash"),
        "chain_seal_sha256": seal_obj.get("chain_seal_sha256"),
        "merkle_root_sha256": seal_obj.get("merkle_root_sha256"),
        "merkle_depth": seal_obj.get("merkle_depth"),
        "archive_file": seal_obj.get("archive_file"),
        "archive_sha256": seal_obj.get("archive_sha256"),
        "archive_ipfs_cid": seal_obj.get("archive_ipfs_cid"),
        "manifest_sha256": manifest_obj.get("manifest_sha256"),
        "manifest_ipfs_cid": m_cid,
        "wobble": wobble,
    }
    bundle["witness_sha256"] = canonical_sha(bundle, "witness_sha256")
    atomic_write(WITNESS_P, json.dumps(bundle, indent=2) + "\n")
    w_cid = ipfs_pin(WITNESS_P)
    return w_cid

def main():
    parser = argparse.ArgumentParser(description="Mystique x Tenet Pincer Engine")
    parser.add_argument("--cycles", type=int, default=1)
    parser.add_argument("--interval", type=int, default=8)
    parser.add_argument("--archive-every", type=int, default=5)
    parser.add_argument("--force-archive", action="store_true")
    args = parser.parse_args()

    unsealed_appends = 0
    last_cid = ""
    seal_obj = json.loads(SEAL_JSON_P.read_text(encoding="utf-8")) if SEAL_JSON_P.is_file() else {}
    manifest_obj = json.loads(MANIFEST_P.read_text(encoding="utf-8")) if MANIFEST_P.is_file() else {}

    for cyc in range(1, args.cycles + 1):
        now_dt = datetime.now(timezone.utc)
        wobble = equinox_wobble_metrics(now_dt)
        lines, seen = load_log()
        blk = rpc_post("eth_getBlockByNumber", ["latest", False])
        if not blk or not blk.get("number"):
            print("FAIL_CLOSED: RPC returned empty block")
            sys.exit(1)

        blk_num = int(blk["number"], 16)
        appended = False
        if blk_num not in seen:
            rec = {
                "kind": "mystique_tenet_anchor",
                "engine": "mystique_pincer_v3",
                "fwd_leg": FWD_LEG,
                "rev_leg": REV_LEG,
                "art": ART,
                "agency_margin": "4%",
                "harmonic_cycle": HARMONIC,
                "wobble": wobble,
                "note": NOTE,
                "timestamp_utc": now_dt.isoformat(),
                "rpc_url": RPC_URL,
                "chain_id": 1,
                "block_number": blk_num,
                "block_hash": blk.get("hash"),
                "parent_hash": blk.get("parentHash"),
                "state_root": blk.get("stateRoot"),
                "transactions_root": blk.get("transactionsRoot"),
                "receipts_root": blk.get("receiptsRoot"),
            }
            rec["snapshot_sha256"] = canonical_sha(rec, "snapshot_sha256")
            raw = json.dumps(rec, separators=(",", ":"))
            with ANCHORS_P.open("a", encoding="utf-8") as fh:
                fh.write(raw + "\n")
                fh.flush()
                os.fsync(fh.fileno())
            lines.append(raw)
            seen.add(blk_num)
            appended = True
            unsealed_appends += 1

        need_arch = args.force_archive or (args.archive_every > 0 and unsealed_appends >= args.archive_every)
        witness_cid = ""
        if appended or need_arch or not SEAL_JSON_P.is_file() or not MANIFEST_P.is_file() or not last_cid:
            posture = "MORPH_SEAL+ARCHIVE" if need_arch else ("MORPH_SEAL" if appended else "BOOTSTRAP_SEAL")
            seal_obj, manifest_obj, last_cid, did_arch = seal_all(lines, blk, blk_num, posture, wobble, need_arch)
            witness_cid = emit_sovereign_witness(lines, seal_obj, manifest_obj, last_cid, wobble)
            if did_arch:
                unsealed_appends = 0
        else:
            posture = "RECON_DEDUP"
            if WITNESS_P.is_file():
                witness_cid = ipfs_pin(WITNESS_P)

        ok, audit_msg, tip_h, m_root, m_depth = reverse_truth_audit(lines, seal_obj, manifest_obj, last_cid)
        if ok and witness_cid:
            ok = ok and ipfs_pinned(witness_cid)
        print("=" * 64)
        print(f"PINCER CYCLE [{cyc}/{args.cycles}]  POSTURE: {posture} -> MIRROR_AUDIT")
        print(f"MOMENTUM [{FWD_LEG:4s}] : block={blk_num} | appended={appended} | recs={len(lines)}")
        print(f"HARMONIC [{HARMONIC}] : phase={wobble['phase_0_to_1']} ({wobble['phase_deg']}°) | sin={wobble['equinox_harmonic_sin']} | 4%_steer={wobble['agency_steer_delta']}")
        print(f"TRUTH    [{REV_LEG:4s}] : {ok} | {audit_msg}")
        print(f"CHAIN_TIP_SHA  : {tip_h}")
        print(f"MERKLE_ROOT_SHA: {m_root} (depth={m_depth})")
        print(f"ARCHIVE_FILE   : {seal_obj.get('archive_file')}")
        print(f"ARCHIVE_CID    : {seal_obj.get('archive_ipfs_cid')}")
        print(f"MANIFEST_CID   : {last_cid}")
        if witness_cid:
            print(f"WITNESS_CID    : {witness_cid} (deed=robdoe.com)")
        print("=" * 64)

        if not ok:
            print("FAIL_CLOSED: Truth audit failed.")
            sys.exit(1)
        if cyc < args.cycles:
            time.sleep(args.interval)

if __name__ == "__main__":
    main()
