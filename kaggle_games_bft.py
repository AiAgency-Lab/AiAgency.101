#!/data/data/com.termux/files/usr/bin/env python3
import hashlib
import json
import os
import shutil
import subprocess
from datetime import datetime
from pathlib import Path

GRID_DIR = Path("/data/data/com.termux/files/home/Tron-grid")
REG_P = GRID_DIR / "kaggle_games_registry.json"
OUT_JSON_P = GRID_DIR / "kaggle_games_state.json"
OUT_SHA_P = GRID_DIR / "kaggle_games_state.sha256"


def sha256_bytes(b: bytes) -> str:
    return hashlib.sha256(b).hexdigest()


def load_or_seed_registry() -> dict:
    if REG_P.exists():
        return json.loads(REG_P.read_text(encoding="utf-8"))
    seed = {
        "owner_entity": "Robdoe Pty Tld",
        "portfolio_id": "robdoe.com+1.com",
        "tracked_games_and_competitions": [
            {"slug": "connectx", "title": "Connect X", "mode": "game-agent", "status": "tracked"},
            {"slug": "halite", "title": "Halite Simulation", "mode": "multi-agent-game", "status": "tracked"},
            {"slug": "lux-ai-season-3", "title": "Lux AI Challenge", "mode": "strategy-game", "status": "tracked"},
            {"slug": "kaggle-llm-science-exam", "title": "Benchmark & Evaluation", "mode": "eval-suite", "status": "tracked"},
        ],
    }
    REG_P.write_text(json.dumps(seed, indent=2) + "\n", encoding="utf-8")
    return seed


def probe_kaggle_cli() -> dict:
    has_cli = shutil.which("kaggle") is not None
    has_token = bool(
        os.environ.get("KAGGLE_API_TOKEN")
        or (Path.home() / ".kaggle" / "access_token").exists()
        or (Path.home() / ".kaggle" / "kaggle.json").exists()
        or (os.environ.get("KAGGLE_USERNAME") and os.environ.get("KAGGLE_KEY"))
    )
    info = {
        "cli_installed": has_cli,
        "auth_configured": has_token,
        "live_competitions": [],
        "live_datasets": [],
        "quota_status": None,
        "mode": "local_registry_fallback",
    }
    if has_cli and has_token:
        try:
            comp = subprocess.run(
                ["kaggle", "competitions", "list", "--page-size", "5", "--csv"],
                capture_output=True,
                text=True,
                timeout=10,
            )
            if comp.returncode == 0 and comp.stdout.strip():
                lines = [ln.strip() for ln in comp.stdout.strip().splitlines()]
                info["live_competitions"] = lines[1:6] if len(lines) > 1 else lines
                info["mode"] = "kaggle_live_api"
        except Exception as exc:
            info["cli_error"] = str(exc)
    return info


def main() -> int:
    ts = datetime.now().astimezone().isoformat()
    reg = load_or_seed_registry()
    live = probe_kaggle_cli()

    payload = {
        "timestamp": ts,
        "entity": "Robdoe Pty Tld",
        "portfolio_id": "robdoe.com+1.com",
        "mode": live["mode"],
        "cli_installed": live["cli_installed"],
        "auth_configured": live["auth_configured"],
        "tracked_count": len(reg.get("tracked_games_and_competitions", [])),
        "tracked_games_and_competitions": reg.get("tracked_games_and_competitions", []),
        "live_competitions": live["live_competitions"],
    }
    raw = (json.dumps(payload, indent=2) + "\n").encode("utf-8")
    OUT_JSON_P.write_bytes(raw)
    digest = sha256_bytes(raw)
    OUT_SHA_P.write_text(f"{digest}  {OUT_JSON_P.name}\n", encoding="utf-8")
    print(json.dumps({"ok": True, "mode": payload["mode"], "tracked": payload["tracked_count"], "sha256": digest}, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
