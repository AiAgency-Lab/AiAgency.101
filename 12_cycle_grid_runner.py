#!/usr/bin/env python3
import argparse
import hashlib
import json
import subprocess
import sys
import time
from datetime import datetime, timezone
from pathlib import Path

GRID = Path("/data/data/com.termux/files/home/Tron-grid")
SEAL_LOG = GRID / "impossible_seal_log.jsonl"
AUDIT_REPORT = GRID / "hardening_audit_report.json"
STATE_JSON = GRID / "merkle_root_state.json"
TRACKER_LOG = GRID / "grid_run_tracker.jsonl"


def run_script(name: str):
    script = GRID / name
    t0 = time.monotonic()
    if not script.exists():
        return False, 1, 0.0, f"missing_{name}"
    proc = subprocess.run(
        [sys.executable, str(script)],
        cwd=str(GRID),
        capture_output=True,
        text=True,
    )
    elapsed = time.monotonic() - t0
    tail = (proc.stdout or proc.stderr or "").strip().splitlines()
    last_line = tail[-1] if tail else "no_output"
    return (proc.returncode == 0), proc.returncode, elapsed, last_line


def verify_seal_chain(path: Path):
    if not path.exists():
        return False, 0, None, None, "missing_seal_log"
    lines = [ln for ln in path.read_text(encoding="utf-8").splitlines() if ln.strip()]
    if not lines:
        return False, 0, None, None, "empty_seal_log"

    prev_hash = None
    tip_merkle = None
    tip_seal = None
    for idx, raw in enumerate(lines, start=1):
        try:
            obj = json.loads(raw)
        except Exception as exc:
            return False, len(lines), None, None, f"json_err_{idx}:{exc}"

        tip_merkle = obj.get("merkle_root")
        tip_seal = obj.get("seal_hash")
        payload = {k: v for k, v in obj.items() if k != "seal_hash"}
        computed_seal = hashlib.sha256(
            json.dumps(payload, sort_keys=True, separators=(",", ":")).encode("utf-8")
        ).hexdigest()
        expected_prev = None if idx == 1 else prev_hash

        if tip_seal != computed_seal:
            return False, len(lines), tip_merkle, tip_seal, f"digest_mismatch_{idx}"
        if obj.get("prev_seal_hash") != expected_prev:
            return False, len(lines), tip_merkle, tip_seal, f"link_mismatch_{idx}"
        prev_hash = tip_seal

    return True, len(lines), tip_merkle, tip_seal, "ok"


def read_audit_health(report_path: Path):
    if not report_path.exists():
        return False, "missing_report"
    try:
        r = json.loads(report_path.read_text(encoding="utf-8"))
    except Exception as exc:
        return False, f"report_json_err:{exc}"

    sc = r.get("sidecars") or {}
    mismatches = sc.get("mismatches")
    sc_ok = (mismatches == 0) if mismatches is not None else True

    ipfs = r.get("ipfs") or {}
    pinned_ok = True
    if isinstance(ipfs, dict):
        for k in ("pinned", "total", "failed", "errors"):
            if k in ipfs:
                if k == "failed" and isinstance(ipfs[k], int) and ipfs[k] > 0:
                    pinned_ok = False
                if k == "errors" and ipfs[k]:
                    pinned_ok = False

    return (sc_ok and pinned_ok), f"sc_mm={mismatches}"


def append_tracker_summary(summary: dict):
    with TRACKER_LOG.open("a", encoding="utf-8") as fh:
        fh.write(json.dumps(summary, separators=(",", ":")) + "\n")


def main():
    parser = argparse.ArgumentParser(description="Run 12 Tron-grid mirror, audit, and seal cycles.")
    parser.add_argument("--cycles", type=int, default=12)
    parser.add_argument("--stop-on-fail", action="store_true")
    parser.add_argument("--record-tracker", action="store_true")
    args = parser.parse_args()

    passed = 0
    durations = []
    last_merkle = None
    last_seal = None

    for cycle in range(1, args.cycles + 1):
        ts = datetime.now(timezone.utc).strftime("%H:%M:%SZ")
        c_start = time.monotonic()

        m_ok, m_rc, m_dt, m_info = run_script("parallel_multi_mirror.py")
        a_ok, a_rc, a_dt, a_info = run_script("grid_full_hardening_audit.py")
        c_ok, seal_count, tip_merkle, tip_seal, c_reason = verify_seal_chain(SEAL_LOG)
        h_ok, h_info = read_audit_health(AUDIT_REPORT)

        cycle_dt = time.monotonic() - c_start
        durations.append(cycle_dt)
        last_merkle = tip_merkle
        last_seal = tip_seal

        cycle_ok = m_ok and a_ok and c_ok and h_ok
        if cycle_ok:
            passed += 1

        print(
            f"[{cycle:02d}/{args.cycles:02d} {ts} {cycle_dt:4.2f}s] ok={cycle_ok} | "
            f"m={m_ok}(rc={m_rc},{m_dt:.2f}s) | a={a_ok}(rc={a_rc},{a_dt:.2f}s) | "
            f"chain={c_ok}({seal_count},{c_reason}) | audit_h={h_ok}({h_info}) | "
            f"merkle={str(tip_merkle)[:12]}..."
        )
        if not m_ok:
            print(f"   mirror_last: {m_info}")
        if not a_ok:
            print(f"   audit_last : {a_info}")
        if not cycle_ok and args.stop_on_fail:
            print("Stopping early due to --stop-on-fail.")
            break

    avg_dt = (sum(durations) / len(durations)) if durations else 0.0
    print(
        f"\nENHANCED_CYCLE_COMPLETE: {passed}/{len(durations)} PASSED | "
        f"avg_cycle={avg_dt:.2f}s | tip_merkle={last_merkle}"
    )

    if args.record_tracker:
        entry = {
            "timestamp_utc": datetime.now(timezone.utc).isoformat(),
            "runner": "12_cycle_grid_runner.py",
            "cycles_requested": args.cycles,
            "cycles_executed": len(durations),
            "cycles_passed": passed,
            "avg_cycle_seconds": round(avg_dt, 3),
            "tip_merkle_root": last_merkle,
            "tip_seal_hash": last_seal,
        }
        append_tracker_summary(entry)
        print(f"Appended summary entry to {TRACKER_LOG}")


if __name__ == "__main__":
    main()
