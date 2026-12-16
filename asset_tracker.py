import hashlib, json
with open("live_liquidity_state.json", "rb") as f:
    raw = f.read()
state = json.loads(raw.decode("utf-8"))
liq = state["liquidity_data"]
report = {"invariant": liq["invariant_base"], "system_status": liq["system_status"], "pool_count": len(liq["pools"]), "pools": liq["pools"], "file_sha256": hashlib.sha256(raw).hexdigest(), "hyper_seal": state["hyper_seal"], "compliance": "AU-ATO / UK-HMRC Property Pooling Enabled"}
print(json.dumps(report, indent=4))