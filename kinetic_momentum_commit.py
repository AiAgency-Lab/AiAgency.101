#!/usr/bin/env python3
from __future__ import annotations

import argparse
from datetime import datetime, timezone
import hashlib
import json
import math
from pathlib import Path
import re
import socket
import subprocess
import time
import urllib.error
import urllib.request

GRID_DIR = Path("/data/data/com.termux/files/home/Tron-grid")
MANIFEST_PATH = GRID_DIR / "state_manifest.json"
LEDGER_PATH = GRID_DIR / "evm_tx_ledger.jsonl"
OLLAMA_URL = "http://127.0.0.1:11434"


def sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def sha256_text(text: str) -> str:
    return sha256_bytes(text.encode("utf-8"))


def sha256_canonical(obj: dict) -> str:
    payload = json.dumps(obj, sort_keys=True, separators=(",", ":")).encode("utf-8")
    return hashlib.sha256(payload).hexdigest()


def run_cmd(args: list[str], timeout: int = 10) -> tuple[int, str, str]:
    try:
        proc = subprocess.run(args, capture_output=True, text=True, timeout=timeout)
        return proc.returncode, proc.stdout.strip(), proc.stderr.strip()
    except Exception as exc:
        return 1, "", str(exc)


def last_ledger_hash(path: Path) -> str:
    if path.exists() and path.stat().st_size > 0:
        for line in reversed(path.read_text(encoding="utf-8").splitlines()):
            if line.strip():
                return sha256_text(line)
    return "0" * 64


def append_entry(path: Path, payload: dict) -> dict:
    serialized = json.dumps(payload, ensure_ascii=False)
    with path.open("a", encoding="utf-8") as fh:
        fh.write(serialized + "\n")
    return {
        "entry": payload,
        "entry_sha256": sha256_text(serialized),
    }


def collect_net_and_ipfs() -> dict:
    rc, ip_out, _ = run_cmd(["ip", "addr"])
    interfaces = []
    if rc == 0 and ip_out:
        current = None
        for line in ip_out.splitlines():
            m_if = re.match(r"^\d+:\s+([^:]+):\s+<([^>]*)>", line)
            if m_if:
                current = {
                    "iface": m_if.group(1),
                    "flags": m_if.group(2).split(","),
                    "mac": None,
                    "ipv4": [],
                    "ipv6": [],
                }
                interfaces.append(current)
            elif current is not None:
                m_mac = re.search(
                    r"\blink/(?:ether|ieee802\.11)\s+([0-9a-fA-F:]{17})", line
                )
                if m_mac:
                    current["mac"] = m_mac.group(1).lower()
                m_v4 = re.search(r"\binet\s+([0-9.]+/\d+)", line)
                if m_v4:
                    current["ipv4"].append(m_v4.group(1))
                m_v6 = re.search(r"\binet6\s+([0-9a-fA-F:]+/\d+)", line)
                if m_v6:
                    current["ipv6"].append(m_v6.group(1))

    active_ifaces = [
        iface
        for iface in interfaces
        if "UP" in iface["flags"]
        and "LOOPBACK" not in iface["flags"]
        and (iface["ipv4"] or iface["mac"])
    ]

    dns_status = {}
    for host in ("cloudflare-dns.com", "one.one.one.one", "ipfs.io"):
        try:
            addrs = sorted({info[4][0] for info in socket.getaddrinfo(host, None)})
            dns_status[host] = {"ok": True, "addrs": addrs}
        except Exception as exc:
            dns_status[host] = {"ok": False, "error": str(exc)}

    rc_id, id_out, id_err = run_cmd(["ipfs", "id"])
    ipfs_status = {"reachable": rc_id == 0}
    if rc_id == 0:
        try:
            parsed = json.loads(id_out)
            ipfs_status["peer_id"] = parsed.get("ID")
            ipfs_status["addrs_count"] = len(parsed.get("Addresses") or [])
        except Exception:
            ipfs_status["raw"] = id_out[:240]
    else:
        ipfs_status["error"] = id_err or "ipfs unavailable"

    return {
        "interfaces": active_ifaces,
        "dns": dns_status,
        "ipfs": ipfs_status,
    }


def simulate_swarm_newton(
    n_agents: int = 5,
    steps: int = 6,
    dt: float = 0.05,
    coupling_k: float = 2.4,
    tachyon_boost: float = 3.0,
    damping: float = -0.15,
) -> dict:
    agents = []
    for idx in range(n_agents):
        angle = (2.0 * math.pi * idx) / n_agents
        agents.append(
            {
                "id": f"node-{idx}",
                "mass": 1.0 + 0.25 * (idx % 3),
                "x": math.cos(angle),
                "y": math.sin(angle),
                "vx": -0.5 * math.sin(angle),
                "vy": 0.5 * math.cos(angle),
            }
        )

    prev_hash = "0" * 64
    frames = []

    for step in range(steps):
        k_eff = coupling_k * (tachyon_boost if step % 2 == 0 else 1.0)
        mean_x = sum(a["x"] for a in agents) / n_agents
        mean_y = sum(a["y"] for a in agents) / n_agents

        ke_total = 0.0
        pe_coupling = 0.0
        agent_snaps = []

        for agent in agents:
            dx = mean_x - agent["x"]
            dy = mean_y - agent["y"]
            fx = k_eff * dx + damping * agent["vx"] + 0.2 * math.cos(step * 0.4)
            fy = k_eff * dy + damping * agent["vy"] + 0.2 * math.sin(step * 0.4)

            ax = fx / agent["mass"]
            ay = fy / agent["mass"]

            vx_next = agent["vx"] + ax * dt
            vy_next = agent["vy"] + ay * dt
            x_next = agent["x"] + vx_next * dt
            y_next = agent["y"] + vy_next * dt

            speed_sq = vx_next * vx_next + vy_next * vy_next
            ke_total += 0.5 * agent["mass"] * speed_sq
            pe_coupling += 0.5 * k_eff * (dx * dx + dy * dy)

            agent["vx"], agent["vy"], agent["x"], agent["y"] = (
                vx_next,
                vy_next,
                x_next,
                y_next,
            )
            agent_snaps.append(
                {
                    "id": agent["id"],
                    "m": agent["mass"],
                    "f": [round(fx, 6), round(fy, 6)],
                    "v": [round(vx_next, 6), round(vy_next, 6)],
                    "x": [round(x_next, 6), round(y_next, 6)],
                }
            )

        frame = {
            "step": step,
            "dt": dt,
            "k_eff": round(k_eff, 6),
            "kinetic_energy": round(ke_total, 6),
            "coupling_energy": round(pe_coupling, 6),
            "total_energy": round(ke_total + pe_coupling, 6),
            "prev_sha256": prev_hash,
            "agents": agent_snaps,
        }
        frame_hash = sha256_canonical(frame)
        frame["sha256"] = frame_hash
        frames.append(frame)
        prev_hash = frame_hash

    last = frames[-1]
    return {
        "steps": steps,
        "final_step_sha256": last["sha256"],
        "final_kinetic_energy": last["kinetic_energy"],
        "final_coupling_energy": last["coupling_energy"],
        "final_total_energy": last["total_energy"],
        "chain_digest_sha256": sha256_canonical({"frames": [f["sha256"] for f in frames]}),
    }


def http_get_json(url: str, timeout: float = 2.0) -> dict | None:
    try:
        with urllib.request.urlopen(url, timeout=timeout) as resp:
            return json.loads(resp.read().decode("utf-8"))
    except Exception:
        return None


def http_post_json(url: str, payload: dict, timeout: float = 35.0) -> dict:
    data = json.dumps(payload).encode("utf-8")
    req = urllib.request.Request(
        url,
        data=data,
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return json.loads(resp.read().decode("utf-8"))


def run_ephemeral_ollama(prompt: str, model_override: str | None = None) -> dict:
    started_here = False
    server_proc = None

    tags_data = http_get_json(f"{OLLAMA_URL}/api/tags", timeout=1.0)
    if tags_data is None:
        try:
            server_proc = subprocess.Popen(
                ["ollama", "serve"],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )
            started_here = True
            for _ in range(16):
                time.sleep(0.25)
                tags_data = http_get_json(f"{OLLAMA_URL}/api/tags", timeout=1.0)
                if tags_data is not None:
                    break
        except FileNotFoundError:
            return {
                "status": "ollama_binary_not_found",
                "endpoint": OLLAMA_URL,
                "started_ephemeral": False,
                "response_sha256": None,
            }

    try:
        if tags_data is None:
            return {
                "status": "server_unreachable",
                "endpoint": OLLAMA_URL,
                "started_ephemeral": started_here,
                "response_sha256": None,
            }

        models = [
            m.get("name")
            for m in (tags_data.get("models") or [])
            if isinstance(m, dict) and m.get("name")
        ]
        chosen_model = model_override or (models[0] if models else None)
        if not chosen_model:
            return {
                "status": "no_local_models_pulled",
                "endpoint": OLLAMA_URL,
                "started_ephemeral": started_here,
                "response_sha256": None,
            }

        try:
            gen_resp = http_post_json(
                f"{OLLAMA_URL}/api/generate",
                {"model": chosen_model, "prompt": prompt, "stream": False},
                timeout=40.0,
            )
            reply_text = (gen_resp.get("response") or "").strip()
            return {
                "status": "ok",
                "endpoint": OLLAMA_URL,
                "started_ephemeral": started_here,
                "model": chosen_model,
                "prompt": prompt,
                "response": reply_text,
                "response_sha256": sha256_text(reply_text),
            }
        except (urllib.error.URLError, TimeoutError, Exception) as exc:
            return {
                "status": "generate_error",
                "endpoint": OLLAMA_URL,
                "started_ephemeral": started_here,
                "model": chosen_model,
                "error": str(exc),
                "response_sha256": None,
            }
    finally:
        if started_here and server_proc is not None:
            server_proc.terminate()
            try:
                server_proc.wait(timeout=3)
            except subprocess.TimeoutExpired:
                server_proc.kill()


def ipfs_pin_file(file_path: Path) -> dict:
    _, cid_v0, err_v0 = run_cmd(["ipfs", "add", "-Q", "--pin", str(file_path)], timeout=15)
    if not cid_v0:
        raise RuntimeError(f"IPFS v0 pin failed for {file_path.name}: {err_v0}")
    _, cid_v1, err_v1 = run_cmd(
        ["ipfs", "add", "-Q", "--cid-version=1", "--pin", str(file_path)], timeout=15
    )
    if not cid_v1:
        raise RuntimeError(f"IPFS v1 pin failed for {file_path.name}: {err_v1}")
    return {
        "sha256": sha256_bytes(file_path.read_bytes()),
        "cid_v0": cid_v0,
        "cid_v1": cid_v1,
    }


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Commit a zero-idle kinetic momentum witness to evm_tx_ledger.jsonl."
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Compute telemetry, swarm physics, and Ollama output without modifying files.",
    )
    parser.add_argument(
        "--pin-ipfs",
        action="store_true",
        help="Pin state_manifest.json and evm_tx_ledger.jsonl to local IPFS and append an ipfs_pin entry.",
    )
    parser.add_argument(
        "--model",
        type=str,
        default=None,
        help="Explicit local Ollama model name to query (defaults to first installed model).",
    )
    args = parser.parse_args()

    if not LEDGER_PATH.exists():
        raise SystemExit(f"Missing ledger: {LEDGER_PATH}")

    prev_hash = last_ledger_hash(LEDGER_PATH)
    now_iso = datetime.now(timezone.utc).astimezone().isoformat()

    net_ipfs = collect_net_and_ipfs()
    swarm = simulate_swarm_newton()
    ollama_res = run_ephemeral_ollama(
        "Reply in one short phrase: state momentum confirmed.",
        model_override=args.model,
    )

    entry = {
        "type": "kinetic_momentum_witness",
        "timestamp": now_iso,
        "mode": "event_driven_zero_idle",
        "node_identity": net_ipfs,
        "swarm_newton_sha256": swarm,
        "ollama_local": ollama_res,
        "prev_ledger_sha256": prev_hash,
    }
    serialized = json.dumps(entry, ensure_ascii=False)
    entry_sha256 = sha256_text(serialized)

    if args.dry_run:
        print(
            json.dumps(
                {
                    "dry_run": True,
                    "candidate_entry_sha256": entry_sha256,
                    "prev_ledger_sha256": prev_hash,
                    "swarm_energies": {
                        "kinetic": swarm["final_kinetic_energy"],
                        "coupling": swarm["final_coupling_energy"],
                        "total": swarm["final_total_energy"],
                    },
                    "ollama_status": ollama_res["status"],
                    "ollama_response_sha256": ollama_res["response_sha256"],
                },
                indent=2,
                ensure_ascii=False,
            )
        )
        return

    with LEDGER_PATH.open("a", encoding="utf-8") as fh:
        fh.write(serialized + "\n")

    subprocess.run(
        ["python3", str(GRID_DIR / "witness_stack.py"), "--commit"],
        stdout=subprocess.DEVNULL,
        check=True,
    )
    subprocess.run([str(GRID_DIR / "check_grid.sh")], check=True)

    pin_info = None
    if args.pin_ipfs:
        manifest_pin = ipfs_pin_file(MANIFEST_PATH)
        ledger_pin = ipfs_pin_file(LEDGER_PATH)
        pin_prev = last_ledger_hash(LEDGER_PATH)
        pin_entry = {
            "type": "ipfs_pin",
            "timestamp": datetime.now(timezone.utc).astimezone().isoformat(),
            "artifacts": ["state_manifest.json", "evm_tx_ledger.jsonl"],
            "state_manifest.json": manifest_pin,
            "evm_tx_ledger.jsonl": ledger_pin,
            "prev_ledger_sha256": pin_prev,
        }
        pin_rec = append_entry(LEDGER_PATH, pin_entry)
        subprocess.run(
            ["python3", str(GRID_DIR / "witness_stack.py"), "--commit"],
            stdout=subprocess.DEVNULL,
            check=True,
        )
        subprocess.run([str(GRID_DIR / "check_grid.sh")], check=True)
        pin_info = {
            "pin_entry_sha256": pin_rec["entry_sha256"],
            "state_manifest.json": manifest_pin,
            "evm_tx_ledger.jsonl": ledger_pin,
        }

    print(
        json.dumps(
            {
                "appended_entry_sha256": entry_sha256,
                "prev_ledger_sha256": prev_hash,
                "swarm_final_step_sha256": swarm["final_step_sha256"],
                "swarm_energies": {
                    "kinetic": swarm["final_kinetic_energy"],
                    "coupling": swarm["final_coupling_energy"],
                    "total": swarm["final_total_energy"],
                },
                "ollama_status": ollama_res["status"],
                "ollama_response_sha256": ollama_res["response_sha256"],
                "ipfs_pin": pin_info,
            },
            indent=2,
            ensure_ascii=False,
        )
    )


if __name__ == "__main__":
    main()
