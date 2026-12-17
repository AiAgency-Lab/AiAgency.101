#!/data/data/com.termux/files/usr/bin/env python3
import hashlib
import json
import math
import subprocess
import sys
from datetime import datetime
from pathlib import Path

GRID_DIR = Path("/data/data/com.termux/files/home/Tron-grid")
LEDGER_P = GRID_DIR / "evm_tx_ledger.jsonl"
MANIFEST_P = GRID_DIR / "state_manifest.json"
DOM_SNAP_P = GRID_DIR / "domain_ownership_snapshot.json"
DOM_SHA_P = GRID_DIR / "domain_ownership_snapshot.sha256"
PORT_SNAP_P = GRID_DIR / "live_portfolio_snapshot.json"
PORT_SHA_P = GRID_DIR / "live_portfolio_snapshot.sha256"
BFT_LOG_P = GRID_DIR / "bft_quorum_log.jsonl"
BFT_STATE_P = GRID_DIR / "bft_quorum_state.json"


def sha256_bytes(b: bytes) -> str:
    return hashlib.sha256(b).hexdigest()


def sha256_file(p: Path) -> str | None:
    return sha256_bytes(p.read_bytes()) if p.exists() else None


def check_sha_sidecar(data_p: Path, sha_p: Path) -> bool:
    if not data_p.exists() or not sha_p.exists():
        return False
    recorded = sha_p.read_text(encoding="utf-8").strip().split()[0]
    return recorded == sha256_file(data_p)


def v1_ledger_crypto() -> dict:
    if not LEDGER_P.exists():
        return {"id": "V1_LEDGER_CRYPTO", "vote": "REJECT", "reason": "missing_ledger"}
    raw_lines = [ln for ln in LEDGER_P.read_text(encoding="utf-8").splitlines() if ln.strip()]
    prev_raw_hash = None
    linked_started = False
    broken = 0
    malformed = 0
    for idx, raw in enumerate(raw_lines, start=1):
        try:
            obj = json.loads(raw)
        except Exception:
            malformed += 1
            continue
        rec_prev = obj.get("prev_ledger_sha256")
        if idx >= 3 and rec_prev:
            linked_started = True
        if linked_started and idx >= 3:
            if rec_prev != prev_raw_hash:
                broken += 1
        prev_raw_hash = sha256_bytes(raw.encode("utf-8"))

    dom_ok = check_sha_sidecar(DOM_SNAP_P, DOM_SHA_P)
    port_ok = check_sha_sidecar(PORT_SNAP_P, PORT_SHA_P)
    ok = (malformed == 0 and broken == 0 and len(raw_lines) > 0 and dom_ok and port_ok)
    return {
        "id": "V1_LEDGER_CRYPTO",
        "vote": "APPROVE" if ok else "REJECT",
        "entries": len(raw_lines),
        "malformed": malformed,
        "broken_links": broken,
        "head_sha256": prev_raw_hash,
        "sidecars_ok": dom_ok and port_ok,
    }


def v2_ipfs_dag() -> dict:
    try:
        pin_ls = subprocess.run(
            ["ipfs", "pin", "ls", "--type=recursive"],
            capture_output=True,
            text=True,
            timeout=6,
        )
        if pin_ls.returncode != 0:
            return {"id": "V2_IPFS_DAG", "vote": "REJECT", "reason": "ipfs_offline"}
        pinned = {ln.split()[0] for ln in pin_ls.stdout.splitlines() if ln.strip()}
        last_pin = None
        if LEDGER_P.exists():
            for raw in LEDGER_P.read_text(encoding="utf-8").splitlines():
                if not raw.strip():
                    continue
                obj = json.loads(raw)
                if obj.get("type") == "ipfs_pin":
                    last_pin = obj
        if not last_pin:
            return {"id": "V2_IPFS_DAG", "vote": "REJECT", "reason": "no_pin_record"}
        m_v0 = (last_pin.get("state_manifest.json") or {}).get("cid_v0")
        l_v0 = (last_pin.get("evm_tx_ledger.jsonl") or {}).get("cid_v0")
        ok = bool(m_v0 in pinned and l_v0 in pinned)
        return {
            "id": "V2_IPFS_DAG",
            "vote": "APPROVE" if ok else "REJECT",
            "manifest_cid_v0": m_v0,
            "ledger_cid_v0": l_v0,
            "pinned_verified": ok,
        }
    except Exception as exc:
        return {"id": "V2_IPFS_DAG", "vote": "REJECT", "reason": str(exc)}


def v3_dns_web3() -> dict:
    if not DOM_SNAP_P.exists():
        return {"id": "V3_DNS_WEB3", "vote": "REJECT", "reason": "missing_domain_snapshot"}
    dom_data = json.loads(DOM_SNAP_P.read_text(encoding="utf-8"))
    total = int(dom_data.get("total_tracked_domains") or 0)
    resolved = int(dom_data.get("resolved_count") or 0)
    deed_ok = any(
        d.get("domain") == "robdoe.com" and d.get("resolves") is True
        for d in dom_data.get("domains", [])
    )
    ok = (total > 0 and resolved >= math.ceil(total * 0.66) and deed_ok)
    return {
        "id": "V3_DNS_WEB3",
        "vote": "APPROVE" if ok else "REJECT",
        "resolved": f"{resolved}/{total}",
        "deed_key_active": deed_ok,
    }


def v4_portfolio_entropy() -> dict:
    if not PORT_SNAP_P.exists():
        return {"id": "V4_PORTFOLIO_ENTROPY", "vote": "REJECT", "reason": "missing_portfolio_snapshot"}
    port_data = json.loads(PORT_SNAP_P.read_text(encoding="utf-8"))
    sub_tot = float((port_data.get("sub_portfolios_summary") or {}).get("total_usd") or 0.0)
    tok_tot = float((port_data.get("token_positions_summary") or {}).get("total_usd") or 0.0)
    ent = float((port_data.get("token_positions_summary") or {}).get("normalized_entropy") or -1.0)
    ok = (
        math.isfinite(sub_tot)
        and math.isfinite(tok_tot)
        and sub_tot > 0
        and tok_tot > 0
        and 0.0 <= ent <= 1.0
    )
    return {
        "id": "V4_PORTFOLIO_ENTROPY",
        "vote": "APPROVE" if ok else "REJECT",
        "sub_total_usd": round(sub_tot, 2),
        "token_total_usd": round(tok_tot, 2),
        "normalized_entropy": round(ent, 6),
    }



def v5_kaggle_games() -> dict:
    k_snap = GRID_DIR / "kaggle_games_state.json"
    k_sha = GRID_DIR / "kaggle_games_state.sha256"
    if not k_snap.exists():
        return {"id": "V5_KAGGLE_GAMES", "vote": "REJECT", "reason": "missing_kaggle_state"}
    data = json.loads(k_snap.read_text(encoding="utf-8"))
    tracked = int(data.get("tracked_count") or 0)
    sidecar_ok = check_sha_sidecar(k_snap, k_sha)
    ok = tracked > 0 and sidecar_ok
    return {
        "id": "V5_KAGGLE_GAMES",
        "vote": "APPROVE" if ok else "REJECT",
        "mode": data.get("mode"),
        "tracked_games": tracked,
        "sha256_verified": sidecar_ok,
    }



def v6_circadian_bioelectric() -> dict:
    sc_snap = GRID_DIR / "robdoe_scraper_state.json"
    sc_sha = GRID_DIR / "robdoe_scraper_state.sha256"
    if not sc_snap.exists():
        return {"id": "V6_CIRCADIAN_BIOELECTRIC", "vote": "REJECT", "reason": "missing_scraper_state"}
    data = json.loads(sc_snap.read_text(encoding="utf-8"))
    cyc = data.get("cycle") or {}
    coherence = float(cyc.get("coherence_index") or -1.0)
    probed = int(data.get("targets_probed") or 0)
    sidecar_ok = check_sha_sidecar(sc_snap, sc_sha)
    ok = probed > 0 and sidecar_ok and (0.0 <= coherence <= 1.0)
    return {
        "id": "V6_CIRCADIAN_BIOELECTRIC",
        "vote": "APPROVE" if ok else "REJECT",
        "cycle_mode": cyc.get("cycle_mode"),
        "coherence_index": coherence,
        "reachable": f"{data.get('reachable_count', 0)}/{probed}",
        "sha256_verified": sidecar_ok,
    }



def v7_seven_chakras() -> dict:
    c_snap = GRID_DIR / "seven_chakras_state.json"
    c_sha = GRID_DIR / "seven_chakras_state.sha256"
    if not c_snap.exists():
        return {"id": "V7_SEVEN_CHAKRAS", "vote": "REJECT", "reason": "missing_seven_chakras_state"}
    data = json.loads(c_snap.read_text(encoding="utf-8"))
    aligned = int(data.get("chakras_aligned") or 0)
    total = int(data.get("chakras_total") or 7)
    mean_al = float(data.get("mean_alignment") or 0.0)
    sidecar_ok = check_sha_sidecar(c_snap, c_sha)
    ok = sidecar_ok and aligned >= 5 and mean_al >= 0.55
    return {
        "id": "V7_SEVEN_CHAKRAS",
        "vote": "APPROVE" if ok else "REJECT",
        "aligned": f"{aligned}/{total}",
        "mean_alignment": mean_al,
        "balance_index": data.get("balance_index"),
        "sha256_verified": sidecar_ok,
    }



def v8_resonance_resistance() -> dict:
    r_snap = GRID_DIR / "resonance_resistance_state.json"
    r_sha = GRID_DIR / "resonance_resistance_state.sha256"
    if not r_snap.exists():
        return {"id": "V8_RESONANCE_RESISTANCE", "vote": "REJECT", "reason": "missing_resonance_resistance_state"}
    data = json.loads(r_snap.read_text(encoding="utf-8"))
    ext_r = float(data.get("external_resonance") or 0.0)
    int_r = float(data.get("internal_resistance") or 1.0)
    q_fac = float(data.get("q_factor") or 0.0)
    sidecar_ok = check_sha_sidecar(r_snap, r_sha)
    ok = sidecar_ok and (0.0 <= ext_r <= 1.0) and (0.0 <= int_r <= 1.0) and (q_fac > 0.25)
    return {
        "id": "V8_RESONANCE_RESISTANCE",
        "vote": "APPROVE" if ok else "REJECT",
        "external_resonance": ext_r,
        "internal_resistance": int_r,
        "net_resonance": data.get("net_resonance"),
        "q_factor": q_fac,
        "regime": data.get("regime"),
        "sha256_verified": sidecar_ok,
    }


def main() -> int:
    append_ledger = "--append-ledger" in sys.argv
    ts = datetime.now().astimezone().isoformat()

    votes = [
        v1_ledger_crypto(),
        v2_ipfs_dag(),
        v3_dns_web3(),
        v4_portfolio_entropy(),
        v5_kaggle_games(),
        v6_circadian_bioelectric(),
        v7_seven_chakras(),
        v8_resonance_resistance(),
    ]
    n_nodes = len(votes)
    f_faults = (n_nodes - 1) // 3
    quorum_threshold = 2 * f_faults + 1
    approvals = sum(1 for v in votes if v["vote"] == "APPROVE")
    quorum_reached = approvals >= quorum_threshold

    state_material = {
        "ledger_sha256": sha256_file(LEDGER_P),
        "manifest_sha256": sha256_file(MANIFEST_P),
        "domains_sha256": sha256_file(DOM_SNAP_P),
        "portfolio_sha256": sha256_file(PORT_SNAP_P),
        "kaggle_games_sha256": sha256_file(GRID_DIR / "kaggle_games_state.json"),
        "robdoe_scraper_sha256": sha256_file(GRID_DIR / "robdoe_scraper_state.json"),
        "seven_chakras_sha256": sha256_file(GRID_DIR / "seven_chakras_state.json"),
        "resonance_resistance_sha256": sha256_file(GRID_DIR / "resonance_resistance_state.json"),
    }
    state_root = sha256_bytes(json.dumps(state_material, sort_keys=True).encode("utf-8"))

    prev_bft_sha = None
    round_num = 1
    if BFT_LOG_P.exists():
        blines = [ln for ln in BFT_LOG_P.read_text(encoding="utf-8").splitlines() if ln.strip()]
        if blines:
            round_num = len(blines) + 1
            prev_bft_sha = sha256_bytes(blines[-1].encode("utf-8"))

    attestation = {
        "timestamp": ts,
        "protocol": "PBFT-Lite-3f+1",
        "entity": "Robdoe Pty Tld",
        "portfolio_id": "robdoe.com+1.com",
        "round": round_num,
        "n_validators": n_nodes,
        "max_byzantine_faults_f": f_faults,
        "quorum_required": quorum_threshold,
        "approvals": approvals,
        "quorum_reached": quorum_reached,
        "bft_state_root_sha256": state_root,
        "prev_bft_sha256": prev_bft_sha,
        "artifacts": state_material,
        "votes": votes,
    }

    with BFT_LOG_P.open("a", encoding="utf-8") as bf:
        bf.write(json.dumps(attestation, separators=(",", ":")) + "\n")
    BFT_STATE_P.write_text(json.dumps(attestation, indent=2) + "\n", encoding="utf-8")

    if append_ledger and quorum_reached and LEDGER_P.exists():
        existing_lines = [ln for ln in LEDGER_P.read_text(encoding="utf-8").splitlines() if ln.strip()]
        prev_ledger_hash = sha256_bytes(existing_lines[-1].encode("utf-8")) if existing_lines else None
        ledger_entry = {
            "timestamp": ts,
            "type": "bft_quorum_attestation",
            "entity": "Robdoe Pty Tld",
            "portfolio_id": "robdoe.com+1.com",
            "round": round_num,
            "quorum": f"{approvals}/{n_nodes} (f={f_faults})",
            "bft_state_root_sha256": state_root,
            "prev_ledger_sha256": prev_ledger_hash,
        }
        with LEDGER_P.open("a", encoding="utf-8") as lf:
            lf.write(json.dumps(ledger_entry, separators=(",", ":")) + "\n")

    print(json.dumps(attestation, indent=2))
    return 0 if quorum_reached else 2


if __name__ == "__main__":
    raise SystemExit(main())
