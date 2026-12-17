#!/data/data/com.termux/files/usr/bin/env python3
import hashlib
import json
from datetime import datetime
from pathlib import Path

GRID_DIR = Path("/data/data/com.termux/files/home/Tron-grid")
LEDGER_P = GRID_DIR / "evm_tx_ledger.jsonl"
JSON_OUT = GRID_DIR / "eula_entity_license.json"
MD_OUT = GRID_DIR / "EULA_ENTITY_LICENSE.md"
SHA_OUT = GRID_DIR / "eula_entity_license.sha256"


def sha256_bytes(b: bytes) -> str:
    return hashlib.sha256(b).hexdigest()


def get_ledger_head() -> tuple[int, str | None]:
    if not LEDGER_P.exists():
        return 0, None
    lines = [ln for ln in LEDGER_P.read_text(encoding="utf-8").splitlines() if ln.strip()]
    if not lines:
        return 0, None
    return len(lines), sha256_bytes(lines[-1].encode("utf-8"))


def main() -> int:
    ts = datetime.now().astimezone().isoformat()
    entries, head_sha = get_ledger_head()

    lineage_pillars = [
        {
            "name": "Ben Wolfe",
            "alias_note": "Sovereign lineage pillar",
            "archetype": "Sharp precision, zero amateur drift & decisive execution",
        },
        {
            "name": "Hōne Heke",
            "alias_note": "Ngāpuhi chief, Bay of Islands (1807/1808–1850)",
            "archetype": "Sovereignty, rangatiratanga & flagstaff challenge",
        },
        {
            "name": "Ned Kelly",
            "alias_note": "Victorian bushranger & Glenrowan stand (1854/1855–1880)",
            "archetype": "Forged plate armour, defiance & Jerilderie manifesto",
        },
    ]

    license_obj = {
        "document_type": "ENTITY_END_USER_LICENSE_AGREEMENT",
        "version": "1.1.0",
        "issued_at": ts,
        "licensor_entity": "Robdoe Pty Tld",
        "primary_deed_key": "robdoe.com",
        "portfolio_id": "robdoe.com+1.com",
        "jurisdiction": "New South Wales, Australia",
        "matter_composition_ratio": {
            "chon_matter_percent": 96.0,
            "chon_elements": ["Carbon (C)", "Hydrogen (H)", "Oxygen (O)", "Nitrogen (N)"],
            "non_chon_or_trace_percent": 4.0,
            "ratio_string": "96% CHON matter / 4% non-CHON & trace",
        },
        "historical_lineage_pillars": lineage_pillars,
        "ledger_anchor": {
            "ledger_file": "evm_tx_ledger.jsonl",
            "entries_count": entries,
            "head_raw_sha256": head_sha,
        },
        "terms": {
            "ownership_and_sovereignty": "All scripts, manifests, domain registries, BFT attestations, and ledger records under Robdoe Pty Tld remain sovereign to the entity unless expressly licensed in writing.",
            "permitted_use": "Local execution, audit verification, telemetry logging, and IPFS content pinning within authorized operator environments.",
            "prohibited_use": "Unauthorized commercial resale, spoofing of state digests or BFT attestations, or stripping license/hash provenance.",
            "no_warranty_and_as_is": "Provided AS-IS with deterministic cryptographic verification via SHA-256 and hash-linked ledger records.",
        },
    }

    raw_json = (json.dumps(license_obj, indent=2) + "\n").encode("utf-8")
    JSON_OUT.write_bytes(raw_json)
    json_sha = sha256_bytes(raw_json)

    md_text = f"""# ENTITY END-USER LICENSE AGREEMENT (EULA)

* **Licensor Entity:** Robdoe Pty Tld
* **Primary Deed Key:** `robdoe.com` (`robdoe.com+1.com`)
* **Jurisdiction:** New South Wales, Australia
* **Issued:** {ts}
* **Matter Composition Ratio:** **96% CHON matter** (Carbon, Hydrogen, Oxygen, Nitrogen) / **4% non-CHON & trace**
* **Lineage Pillars:** Ben Wolfe, Hōne Heke, Ned Kelly
* **Anchored Ledger Entries:** {entries}
* **Anchored Ledger Head SHA-256:** `{head_sha or "N/A"}`
* **License JSON SHA-256:** `{json_sha}`

## 1. Scope & Matter Ratio (96% CHON / 4%)
This Entity License governs the `Tron-grid` telemetry, BFT quorum attestations, domain and scraper manifests, and hash-linked ledger artifacts issued under **Robdoe Pty Tld**, calibrated to the **96% CHON matter / 4%** ratio across organic baseline and non-CHON/trace layers.

## 2. Lineage & Sovereignty
Inscribed under **Ben Wolfe** (zero amateur drift and decisive execution), **Hōne Heke** (rangatiratanga and standing firm on sovereignty), and **Ned Kelly** (forged armour and unyielding resolve), all rights and state provenance remain anchored to **Robdoe Pty Tld**.

## 3. Integrity & Verification
Every snapshot and license artifact is paired with SHA-256 digests and chained into `evm_tx_ledger.jsonl`. Any alteration to licensed state or ledger entries breaks downstream hash verification.
"""
    raw_md = md_text.encode("utf-8")
    MD_OUT.write_bytes(raw_md)
    md_sha = sha256_bytes(raw_md)

    SHA_OUT.write_text(
        f"{json_sha}  {JSON_OUT.name}\n{md_sha}  {MD_OUT.name}\n",
        encoding="utf-8",
    )

    print(
        json.dumps(
            {
                "ok": True,
                "entity": "Robdoe Pty Tld",
                "matter_ratio": "96% CHON matter / 4%",
                "pillars": [p["name"] for p in lineage_pillars],
                "ledger_head_sha256": head_sha,
                "eula_json_sha256": json_sha,
                "eula_md_sha256": md_sha,
            },
            indent=2,
        )
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
