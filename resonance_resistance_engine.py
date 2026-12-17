#!/data/data/com.termux/files/usr/bin/env python3
import hashlib
import json
import math
from datetime import datetime
from pathlib import Path

GRID_DIR = Path("/data/data/com.termux/files/home/Tron-grid")
LEDGER_P = GRID_DIR / "evm_tx_ledger.jsonl"
DOM_SNAP_P = GRID_DIR / "domain_ownership_snapshot.json"
PORT_SNAP_P = GRID_DIR / "live_portfolio_snapshot.json"
SCRAPE_SNAP_P = GRID_DIR / "robdoe_scraper_state.json"
KAGGLE_SNAP_P = GRID_DIR / "kaggle_games_state.json"
BFT_STATE_P = GRID_DIR / "bft_quorum_state.json"
OUT_JSON_P = GRID_DIR / "resonance_resistance_state.json"
OUT_SHA_P = GRID_DIR / "resonance_resistance_state.sha256"
LOG_JSONL_P = GRID_DIR / "resonance_resistance_log.jsonl"


def sha256_bytes(b: bytes) -> str:
    return hashlib.sha256(b).hexdigest()


def load_json(p: Path) -> dict:
    if not p.exists():
        return {}
    try:
        return json.loads(p.read_text(encoding="utf-8"))
    except Exception:
        return {}


def clamp01(val: float) -> float:
    return max(0.0, min(1.0, val))


def main() -> int:
    now = datetime.now().astimezone()
    ts = now.isoformat()

    ledger_lines = [ln for ln in LEDGER_P.read_text(encoding="utf-8").splitlines() if ln.strip()] if LEDGER_P.exists() else []
    dom_data = load_json(DOM_SNAP_P)
    port_data = load_json(PORT_SNAP_P)
    scrape_data = load_json(SCRAPE_SNAP_P)
    kaggle_data = load_json(KAGGLE_SNAP_P)
    bft_data = load_json(BFT_STATE_P)

    # --- External Resonance (R_ext): coupling with outside network, domains, web & feeds ---
    dom_total = max(1, int(dom_data.get("total_tracked_domains") or 16))
    dom_res = int(dom_data.get("resolved_count") or 0)
    domain_coupling = clamp01(dom_res / dom_total)

    probed = max(1, int(scrape_data.get("targets_probed") or 1))
    reachable = int(scrape_data.get("reachable_count") or 0)
    web_coupling = clamp01(reachable / probed)

    kaggle_mode = str(kaggle_data.get("mode") or "local_registry_fallback")
    external_feed_coupling = 1.0 if kaggle_mode == "kaggle_live_api" else 0.65

    external_resonance = round(
        clamp01(0.45 * domain_coupling + 0.35 * web_coupling + 0.20 * external_feed_coupling),
        4,
    )

    # --- Internal Resistance (R_int): internal entropy skew, cycle drag & quorum friction ---
    ent = float((port_data.get("token_positions_summary") or {}).get("normalized_entropy") or 0.25)
    entropy_drag = clamp01(abs(ent - 0.5) * 1.4)

    cyc = scrape_data.get("cycle") or {}
    coherence = float(cyc.get("coherence_index") if cyc.get("coherence_index") is not None else 0.75)
    cycle_resistance = clamp01(1.0 - coherence)

    approvals = int(bft_data.get("approvals") or 0)
    n_val = max(1, int(bft_data.get("n_validators") or 1))
    quorum_friction = clamp01(1.0 - (approvals / n_val))

    internal_resistance = round(
        clamp01(0.40 * entropy_drag + 0.35 * cycle_resistance + 0.25 * quorum_friction),
        4,
    )

    net_resonance = round(external_resonance - internal_resistance, 4)
    # Quality factor (Q): higher when external resonance leads and internal resistance stays low
    q_factor = round(
        clamp01((external_resonance + 0.25) / max(0.15, (0.45 + internal_resistance))),
        4,
    )

    if net_resonance >= 0.15 and internal_resistance < 0.45:
        regime = "external_resonance_dominant"
    elif internal_resistance >= external_resonance:
        regime = "internal_resistance_damped"
    else:
        regime = "balanced_coupling"

    payload = {
        "timestamp": ts,
        "entity": "Robdoe Pty Tld",
        "portfolio_id": "robdoe.com+1.com",
        "external_resonance": external_resonance,
        "internal_resistance": internal_resistance,
        "net_resonance": net_resonance,
        "q_factor": q_factor,
        "regime": regime,
        "components": {
            "external": {
                "domain_coupling": round(domain_coupling, 4),
                "web_coupling": round(web_coupling, 4),
                "external_feed_coupling": round(external_feed_coupling, 4),
            },
            "internal": {
                "entropy_drag": round(entropy_drag, 4),
                "cycle_resistance": round(cycle_resistance, 4),
                "quorum_friction": round(quorum_friction, 4),
                "ledger_entries": len(ledger_lines),
            },
        },
    }

    raw = (json.dumps(payload, indent=2) + "\n").encode("utf-8")
    OUT_JSON_P.write_bytes(raw)
    digest = sha256_bytes(raw)
    OUT_SHA_P.write_text(f"{digest}  {OUT_JSON_P.name}\n", encoding="utf-8")

    with LOG_JSONL_P.open("a", encoding="utf-8") as lf:
        lf.write(
            json.dumps(
                {
                    "timestamp": ts,
                    "external_resonance": external_resonance,
                    "internal_resistance": internal_resistance,
                    "net_resonance": net_resonance,
                    "q_factor": q_factor,
                    "regime": regime,
                    "state_sha256": digest,
                },
                separators=(",", ":"),
            )
            + "\n"
        )

    print(json.dumps(payload, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
