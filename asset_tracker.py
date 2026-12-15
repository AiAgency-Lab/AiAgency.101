import hashlib
import json

def verify_and_audit(json_path="live_liquidity_state.json"):
    with open(json_path, "r", encoding="utf-8") as f:
        doc = json.load(f)

    liq = doc.get("liquidity_data", {})
    recorded_seal = doc.get("hyper_seal", "")
    canonical = json.dumps(liq, sort_keys=True, separators=(",", ":")).encode("utf-8")
    computed_sha512 = hashlib.sha512(canonical).hexdigest()

    report = {
        "invariant_base": liq.get("invariant_base"),
        "timestamp": liq.get("timestamp"),
        "recorded_hyper_seal": recorded_seal,
        "computed_sha512": computed_sha512,
        "seal_matches_canonical": (recorded_seal == computed_sha512),
        "pool_count": len(liq.get("pools", {})),
        "source_type": "LOCAL_STATIC_JSON_SNAPSHOT"
    }
    print(json.dumps(report, indent=4))

if __name__ == "__main__":
    verify_and_audit()
