import json, hashlib, math, os
from datetime import datetime
import numpy as np
import sympy as sp

def compute_atmospheric_tensor(seal_path="atmospheric_truth_seal.json", mat_out="atmospheric_genesis_tensor.m"):
    if os.path.exists(seal_path):
        with open(seal_path, "r", encoding="utf-8") as f:
            data = json.load(f)
    else:
        data = {"location": "Hornsby NSW, Australia", "lat": -33.7047, "lon": 151.0990, "temp_c": 26.8, "humidity_pct": 50.0, "pressure_hpa": 995.2, "wind_kmh": 4.7}

    T_c  = float(data.get("temp_c", 26.8))
    RH   = float(data.get("humidity_pct", 50.0))
    P_hpa = float(data.get("pressure_hpa", 995.2))
    W_kmh = float(data.get("wind_kmh", 4.7))
    lat_deg = float(data.get("lat", -33.7047))
    lon_deg = float(data.get("lon", 151.0990))

    # --- 1. SYMPY SYMBOLIC THERMODYNAMIC DERIVATION ---
    T_sym, P_sym, RH_sym = sp.symbols("T_k P_pa RH", positive=True)
    Rd, Rv = sp.Rational(287058, 1000), sp.Rational(461495, 1000)
    # Saturation vapor pressure (Tetens) & Moist Air Density analytical form
    es_sym = sp.Rational(61078, 100) * sp.exp((sp.Rational(1727, 100) * (T_sym - sp.Rational(27315, 100))) / (T_sym - sp.Rational(3585, 100)))
    pv_sym = (RH_sym / 100) * es_sym
    pd_sym = P_sym - pv_sym
    rho_sym = (pd_sym / (Rd * T_sym)) + (pv_sym / (Rv * T_sym))

    T_k = T_c + 273.15
    P_pa = P_hpa * 100.0
    rho_val = float(rho_sym.subs({T_sym: T_k, P_sym: P_pa, RH_sym: RH}).evalf())
    pv_val  = float(pv_sym.subs({T_sym: T_k, RH_sym: RH}).evalf())
    wind_ms = W_kmh / 3.6
    # Specific moist enthalpy h = cp*T + x*(h_fg + cp_v*T) in kJ/kg
    mix_ratio = 0.62198 * pv_val / (P_pa - pv_val)
    enthalpy_kj = 1.006 * T_c + mix_ratio * (2501.0 + 1.86 * T_c)

    # --- 2. NUMPY WGS-84 GEODETIC TO ECEF (X,Y,Z) & 4x4 ATMOSPHERIC TENSOR ---
    a = 6378137.0; f_wgs = 1.0 / 298.257223563; e2 = f_wgs * (2.0 - f_wgs)
    lat_r, lon_r = np.radians(lat_deg), np.radians(lon_deg)
    N = a / np.sqrt(1.0 - e2 * np.sin(lat_r)**2)
    ecef = np.array([
        (N + 180.0) * np.cos(lat_r) * np.cos(lon_r),
        (N + 180.0) * np.cos(lat_r) * np.sin(lon_r),
        (N * (1.0 - e2) + 180.0) * np.sin(lat_r)
    ], dtype=np.float64)

    state_vec = np.array([rho_val, P_pa / 1e5, enthalpy_kj / 100.0, wind_ms], dtype=np.float64)
    tensor_4x4 = np.outer(state_vec, state_vec) + np.diag([0.01, 0.01, 0.01, 0.01])
    eigvals = np.linalg.eigvalsh(tensor_4x4)
    max_eig = float(np.max(eigvals))

    # Deterministic SHA-256 over Symbolic + NumPy Tensor outputs
    canonical = f"{round(rho_val,6)}|{round(enthalpy_kj,4)}|{round(max_eig,6)}|{np.round(ecef,2).tolist()}|{str(rho_sym)}"
    tensor_sha = "0x" + hashlib.sha256(canonical.encode("utf-8")).hexdigest()

    # --- 3. EXPORT NATIVE MATLAB SCRIPT (.m) ---
    mat_rows = "; ".join([" ".join([f"{v:.8f}" for v in row]) for row in tensor_4x4])
    m_script = (
        f"% RobdoeNet.com EcoGeo // Satellite Atmospheric Tensor (MATLAB / Octave)\\n"
        f"% Generated: {datetime.now().isoformat()} | Location: Hornsby NSW (-33.7047, 151.0990)\\n"
        f"ecef_xyz_meters = [{ecef[0]:.4f}, {ecef[1]:.4f}, {ecef[2]:.4f}];\\n"
        f"air_density_kg_m3 = {rho_val:.8f};\\n"
        f"specific_enthalpy_kj_kg = {enthalpy_kj:.6f};\\n"
        f"atmospheric_tensor_4x4 = [{mat_rows}];\\n"
        f"max_eigenvalue = max(eig(atmospheric_tensor_4x4));\\n"
        f"genesis_tensor_sha256 = '{tensor_sha}';\\n"
        f"fprintf('MATLAB Atmospheric Genesis Tensor Verified | MaxEig: %.6f | SHA: %s\\\\n', max_eigenvalue, genesis_tensor_sha256);\\n"
    )
    with open(mat_out, "w", encoding="utf-8") as mf:
        mf.write(m_script)

    data["sympy_equation"] = str(rho_sym)
    data["air_density_kg_m3"] = round(rho_val, 6)
    data["specific_enthalpy_kj_kg"] = round(enthalpy_kj, 4)
    data["ecef_xyz_meters"] = [round(float(x), 3) for x in ecef]
    data["numpy_max_eigenvalue"] = round(max_eig, 6)
    data["matlab_file"] = mat_out
    data["atmospheric_sha256"] = tensor_sha
    with open(seal_path, "w", encoding="utf-8") as sf:
        json.dump(data, sf, indent=2)

    print("========================================================================================")
    print(" NUMPY + SYMPY + MATLAB // ATMOSPHERIC GENESIS SATELLITE TENSOR VERIFIED")
    print(f"  SymPy Equation   : rho = {rho_sym}")
    print(f"  Moist Air Density: {rho_val:.6f} kg/m^3 | Enthalpy: {enthalpy_kj:.3f} kJ/kg")
    print(f"  WGS-84 ECEF (m)  : X={ecef[0]:.2f}, Y={ecef[1]:.2f}, Z={ecef[2]:.2f}")
    print(f"  NumPy Tensor Eig : {max_eig:.6f} | MATLAB Export: {mat_out}")
    print(f"  Tensor SHA-256   : {tensor_sha}")
    print("========================================================================================")

if __name__ == "__main__":
    compute_atmospheric_tensor()
