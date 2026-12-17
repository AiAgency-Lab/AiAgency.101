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
OUT_JSON_P = GRID_DIR / "seven_chakras_state.json"
OUT_SHA_P = GRID_DIR / "seven_chakras_state.sha256"
LOG_JSONL_P = GRID_DIR / "seven_chakras_log.jsonl"


def sha256_bytes(b: bytes) -> str:
    return hashlib.sha256(b).hexdigest()


def load_json(p: Path) -> dict:
    if not p.exists():
        return {}
    try:
        return json.loads(p.read_text(encoding="utf-8"))
    except Exception:
        return {}


def main() -> int:
    now = datetime.now().astimezone()
    ts = now.isoformat()

    ledger_lines = [ln for ln in LEDGER_P.read_text(encoding="utf-8").splitlines() if ln.strip()] if LEDGER_P.exists() else []
    dom_data = load_json(DOM_SNAP_P)
    port_data = load_json(PORT_SNAP_P)
    scrape_data = load_json(SCRAPE_SNAP_P)
    kaggle_data = load_json(KAGGLE_SNAP_P)
    bft_data = load_json(BFT_STATE_P)

    # 1. Root - Red (#FF1E27): Ledger & chain grounding
    root_score = 1.0 if len(ledger_lines) >= 1 else 0.0

    # 2. Sacral - Orange (#FF7A00): Circadian & bioelectric flow
    cyc = scrape_data.get("cycle") or {}
    sacral_score = float(cyc.get("coherence_index") if cyc.get("coherence_index") is not None else 0.72)

    # 3. Solar Plexus - Yellow (#FFD400): Portfolio & entropy balance
    sub_tot = float((port_data.get("sub_portfolios_summary") or {}).get("total_usd") or 0.0)
    ent = float((port_data.get("token_positions_summary") or {}).get("normalized_entropy") or 0.25)
    solar_score = round(max(0.0, min(1.0, (1.0 if sub_tot > 0 else 0.0) * (1.0 - 0.35 * abs(ent - 0.5)))), 4)

    # 4. Heart - Green (#16C75B): IPFS & BFT quorum vitality
    quorum_ok = bool(bft_data.get("quorum_reached"))
    heart_score = 1.0 if quorum_ok else 0.65

    # 5. Throat - Blue (#1E88FF): Domain & deed resolution clarity
    dom_total = int(dom_data.get("total_tracked_domains") or 0)
    dom_res = int(dom_data.get("resolved_count") or 0)
    throat_score = round(dom_res / dom_total, 4) if dom_total > 0 else 0.0

    # 6. Third Eye - Indigo (#4B3CFF): Kaggle games & strategic foresight
    k_tracked = int(kaggle_data.get("tracked_count") or 0)
    indigo_score = 1.0 if k_tracked > 0 else 0.5

    # 7. Crown - Violet (#9B30FF): Unified BFT + harmonic synthesis
    approvals = int(bft_data.get("approvals") or 0)
    n_val = max(1, int(bft_data.get("n_validators") or 1))
    crown_score = round(approvals / n_val, 4)

    chakras = [
        {"index": 1, "chakra": "Root (Muladhara)", "color_name": "Red", "hex": "#FF1E27", "hz_band": "396 Hz", "alignment": round(root_score, 4), "aligned": root_score >= 0.75},
        {"index": 2, "chakra": "Sacral (Svadhisthana)", "color_name": "Orange", "hex": "#FF7A00", "hz_band": "417 Hz", "alignment": round(sacral_score, 4), "aligned": sacral_score >= 0.50},
        {"index": 3, "chakra": "Solar Plexus (Manipura)", "color_name": "Yellow", "hex": "#FFD400", "hz_band": "528 Hz", "alignment": round(solar_score, 4), "aligned": solar_score >= 0.65},
        {"index": 4, "chakra": "Heart (Anahata)", "color_name": "Green", "hex": "#16C75B", "hz_band": "639 Hz", "alignment": round(heart_score, 4), "aligned": heart_score >= 0.75},
        {"index": 5, "chakra": "Throat (Vishuddha)", "color_name": "Blue", "hex": "#1E88FF", "hz_band": "741 Hz", "alignment": round(throat_score, 4), "aligned": throat_score >= 0.65},
        {"index": 6, "chakra": "Third Eye (Ajna)", "color_name": "Indigo", "hex": "#4B3CFF", "hz_band": "852 Hz", "alignment": round(indigo_score, 4), "aligned": indigo_score >= 0.75},
        {"index": 7, "chakra": "Crown (Sahasrara)", "color_name": "Violet", "hex": "#9B30FF", "hz_band": "963 Hz", "alignment": round(crown_score, 4), "aligned": crown_score >= 0.60},
    ]

    aligned_count = sum(1 for c in chakras if c["aligned"])
    mean_alignment = round(sum(c["alignment"] for c in chakras) / len(chakras), 4)
    # Harmonic spread index (1.0 = uniform balance across all 7 chakras)
    vals = [c["alignment"] for c in chakras]
    std_dev = math.sqrt(sum((v - mean_alignment) ** 2 for v in vals) / len(vals))
    balance_index = round(max(0.0, min(1.0, 1.0 - std_dev)), 4)

    payload = {
        "timestamp": ts,
        "entity": "Robdoe Pty Tld",
        "portfolio_id": "robdoe.com+1.com",
        "chakras_total": len(chakras),
        "chakras_aligned": aligned_count,
        "mean_alignment": mean_alignment,
        "balance_index": balance_index,
        "all_seven_aligned": aligned_count == len(chakras),
        "chakras": chakras,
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
                    "aligned": f"{aligned_count}/{len(chakras)}",
                    "mean_alignment": mean_alignment,
                    "balance_index": balance_index,
                    "state_sha256": digest,
                },
                separators=(",", ":"),
            )
            + "\n"
        )

    print(
        json.dumps(
            {
                "ok": True,
                "aligned": f"{aligned_count}/{len(chakras)}",
                "mean_alignment": mean_alignment,
                "balance_index": balance_index,
                "sha256": digest,
            },
            indent=2,
        )
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
