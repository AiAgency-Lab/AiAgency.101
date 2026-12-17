#!/data/data/com.termux/files/usr/bin/env python3
import hashlib
import html
import json
import math
import re
import time
import urllib.request
from datetime import datetime
from pathlib import Path

GRID_DIR = Path("/data/data/com.termux/files/home/Tron-grid")
DOMAINS_P = GRID_DIR / "owned_domains.json"
OUT_JSON_P = GRID_DIR / "robdoe_scraper_state.json"
OUT_SHA_P = GRID_DIR / "robdoe_scraper_state.sha256"
LOG_JSONL_P = GRID_DIR / "robdoe_scraper_cycle_log.jsonl"


def sha256_bytes(b: bytes) -> str:
    return hashlib.sha256(b).hexdigest()


def compute_circadian_and_bioelectric(now: datetime) -> dict:
    mins = now.hour * 60 + now.minute + (now.second / 60.0)
    # 24h circadian angle (peak daylight/active band around midday/afternoon)
    circ_rad = 2.0 * math.pi * (mins / 1440.0)
    circadian_drive = round(0.5 + 0.5 * math.cos(circ_rad - (2.0 * math.pi * (14.5 / 24.0))), 4)

    # Bioelectric cycle: ~90-min ultradian primary + 27-min harmonic
    epoch_sec = now.timestamp()
    w_ultra = (2.0 * math.pi) / (90.0 * 60.0)
    w_harm = (2.0 * math.pi) / (27.0 * 60.0)
    bio_raw = 0.5 + 0.35 * math.sin(w_ultra * epoch_sec) + 0.15 * math.cos(w_harm * epoch_sec)
    bioelectric_potential = round(max(0.0, min(1.0, bio_raw)), 4)

    phase_delta = abs(math.sin(circ_rad / 2.0) - bioelectric_potential)
    coherence_index = round(max(0.0, min(1.0, 1.0 - (phase_delta * 0.65))), 4)

    cycle_mode = "deep_sweep" if (circadian_drive >= 0.45 and bioelectric_potential >= 0.40) else "light_pulse"
    recommended_pause_sec = round(max(0.25, min(3.0, 2.4 - (1.4 * coherence_index))), 2)

    return {
        "circadian_radians": round(circ_rad, 4),
        "circadian_drive": circadian_drive,
        "bioelectric_potential": bioelectric_potential,
        "coherence_index": coherence_index,
        "cycle_mode": cycle_mode,
        "recommended_pause_sec": recommended_pause_sec,
    }


def scrape_web_target(domain: str, timeout: float = 5.0) -> dict:
    urls = [f"https://{domain}", f"http://{domain}"]
    for url in urls:
        t0 = time.monotonic()
        try:
            req = urllib.request.Request(
                url,
                headers={
                    "User-Agent": "RobdoeCircadianBioScraper/1.0 (+https://robdoe.com)",
                    "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
                },
            )
            with urllib.request.urlopen(req, timeout=timeout) as resp:
                elapsed_ms = round((time.monotonic() - t0) * 1000.0, 1)
                body = resp.read(32768).decode("utf-8", errors="ignore")
                title_m = re.search(r"<title[^>]*>(.*?)</title>", body, re.IGNORECASE | re.DOTALL)
                title = html.unescape(re.sub(r"\s+", " ", title_m.group(1))).strip()[:140] if title_m else None
                desc_m = re.search(
                    r'<meta[^>]+name=["\']description["\'][^>]+content=["\'](.*?)["\']',
                    body,
                    re.IGNORECASE | re.DOTALL,
                )
                desc = html.unescape(re.sub(r"\s+", " ", desc_m.group(1))).strip()[:180] if desc_m else None
                return {
                    "domain": domain,
                    "url": url,
                    "reachable": True,
                    "status_code": resp.status,
                    "latency_ms": elapsed_ms,
                    "content_type": resp.headers.get("Content-Type", "").split(";")[0].strip() or None,
                    "server": resp.headers.get("Server"),
                    "title": title,
                    "description": desc,
                }
        except Exception as exc:
            elapsed_ms = round((time.monotonic() - t0) * 1000.0, 1)
            last_err = str(exc)
            last_url = url
            last_ms = elapsed_ms

    return {
        "domain": domain,
        "url": last_url,
        "reachable": False,
        "status_code": None,
        "latency_ms": last_ms,
        "error": last_err[:140],
    }


def main() -> int:
    now = datetime.now().astimezone()
    ts = now.isoformat()
    cycle = compute_circadian_and_bioelectric(now)

    web_targets = [
        "robdoe.com",
        "robertdoe.pw",
        "aiagency101.pw",
        "web3io.pw",
        "orchardappletree.com",
        "theonlyio.com",
    ]
    if DOMAINS_P.exists():
        try:
            cfg = json.loads(DOMAINS_P.read_text(encoding="utf-8"))
            extra_web2 = [
                d.get("domain", "").strip()
                for d in cfg.get("domains", [])
                if isinstance(d, dict) and d.get("kind") == "web2" and d.get("domain")
            ]
            for d in extra_web2:
                if d not in web_targets:
                    web_targets.append(d)
        except Exception:
            pass

    if cycle["cycle_mode"] == "light_pulse":
        web_targets = web_targets[:4]

    results = []
    for idx, dom in enumerate(web_targets):
        results.append(scrape_web_target(dom))
        if idx < len(web_targets) - 1:
            time.sleep(min(cycle["recommended_pause_sec"], 1.0))

    reachable_count = sum(1 for r in results if r.get("reachable"))
    payload = {
        "timestamp": ts,
        "entity": "Robdoe Pty Tld",
        "portfolio_id": "robdoe.com+1.com",
        "cycle": cycle,
        "targets_probed": len(results),
        "reachable_count": reachable_count,
        "scrapes": results,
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
                    "cycle_mode": cycle["cycle_mode"],
                    "circadian_drive": cycle["circadian_drive"],
                    "bioelectric_potential": cycle["bioelectric_potential"],
                    "coherence_index": cycle["coherence_index"],
                    "reachable": f"{reachable_count}/{len(results)}",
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
                "cycle_mode": cycle["cycle_mode"],
                "circadian_drive": cycle["circadian_drive"],
                "bioelectric_potential": cycle["bioelectric_potential"],
                "coherence_index": cycle["coherence_index"],
                "reachable": f"{reachable_count}/{len(results)}",
                "sha256": digest,
            },
            indent=2,
        )
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
