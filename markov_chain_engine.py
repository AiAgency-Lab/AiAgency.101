import json, hashlib, os
from datetime import datetime
import numpy as np

STATES = ["S0_SATELLITE_SYNC", "S1_XYO_ROYAL_WITNESS", "S2_COM5_UART_READY", "S3_CHAIN_ANCHORED"]

def run_markov_engine(cascade_file="genesis_witness_cascade.json", seal_out="markov_chain_seal.json"):
    c = json.load(open(cascade_file, "r", encoding="utf-8")) if os.path.exists(cascade_file) else {}
    # Empirical transition weights driven by verified live subsystem states
    s0_ok = 1.0 if c.get("tier1_google_atm_arcs") else 0.5
    s1_ok = 1.0 if c.get("tier3_royal_uk_meta_witness") else 0.5
    s2_ok = 1.0 if "NOT_DETECTED" not in str(c.get("com5_hardware_sig", "")) else 0.4
    s3_ok = 1.0 if c.get("order4_btree_arcs_root") else 0.5

    raw_P = np.array([
        [0.10, 0.75 * s0_ok, 0.10, 0.05],
        [0.05, 0.10, 0.70 * s1_ok, 0.15],
        [0.05, 0.05, 0.10, 0.80 * s2_ok],
        [0.65 * s3_ok, 0.15, 0.10, 0.10]
    ], dtype=np.float64)
    # Normalize rows so every row sums strictly to 1.0 (row-stochastic Markov matrix)
    P = raw_P / raw_P.sum(axis=1, keepdims=True)

    # Compute stationary distribution pi (pi * P = pi) via left eigenvector of eigenvalue 1
    eigvals, eigvecs = np.linalg.eig(P.T)
    idx = np.argmin(np.abs(eigvals - 1.0))
    pi = np.real(eigvecs[:, idx])
    pi = pi / np.sum(pi)

    # Spectral gap (mixing rate = 1 - |lambda_2|)
    sorted_eigs = np.sort(np.abs(eigvals))[::-1]
    spectral_gap = float(1.0 - sorted_eigs[1])
    n_step_8 = np.linalg.matrix_power(P, 8)

    canonical = f"{np.round(P, 6).tolist()}|{np.round(pi, 6).tolist()}|{round(spectral_gap, 6)}"
    markov_sha = "0x" + hashlib.sha256(canonical.encode("utf-8")).hexdigest()

    out = {
        "timestamp": datetime.now().isoformat(),
        "states": STATES,
        "transition_matrix_P": np.round(P, 6).tolist(),
        "stationary_distribution_pi": {STATES[i]: round(float(pi[i]), 6) for i in range(4)},
        "spectral_gap": round(spectral_gap, 6),
        "markov_sha256": markov_sha
    }
    with open(seal_out, "w", encoding="utf-8") as f:
        json.dump(out, f, indent=2)

    print("========================================================================================")
    print(" DISCRETE-TIME MARKOV CHAIN // ROBDOENET.COM INFRASTRUCTURE STATE ENGINE")
    print("  Transition Matrix P (4x4 Row-Stochastic):")
    for i, row in enumerate(P):
        print(f"    {STATES[i]:<22}: [{row[0]:.4f}, {row[1]:.4f}, {row[2]:.4f}, {row[3]:.4f}]")
    print("  Stationary Distribution (pi):")
    for i, s in enumerate(STATES):
        print(f"    {s:<22}: {pi[i]*100:.2f}%")
    print(f"  Spectral Mixing Gap   : {spectral_gap:.6f}")
    print(f"  Markov State SHA-256  : {markov_sha}")
    print("========================================================================================")

if __name__ == "__main__":
    run_markov_engine()
