#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail

GRID_DIR="/data/data/com.termux/files/home/Tron-grid"
HOLDINGS_FILE="$GRID_DIR/portfolio_holdings.json"
HISTORY_FILE="$GRID_DIR/live_portfolio_history.jsonl"
OUT_JSON="$GRID_DIR/live_portfolio_snapshot.json"
OUT_MD="$GRID_DIR/live_portfolio_snapshot.md"
OUT_SHA="$GRID_DIR/live_portfolio_snapshot.sha256"

DO_COMMIT=0
for arg in "$@"; do
  if [[ "$arg" == "--commit" ]]; then
    DO_COMMIT=1
  fi
done

python3 - "$GRID_DIR" "$HOLDINGS_FILE" "$HISTORY_FILE" "$OUT_JSON" "$OUT_MD" "$OUT_SHA" << 'PY'
import hashlib
import json
import math
import sys
import urllib.error
import urllib.request
from datetime import datetime, timezone
from pathlib import Path

grid_dir, holdings_p, history_p, out_json_p, out_md_p, out_sha_p = [Path(x) for x in sys.argv[1:7]]
ts = datetime.now().astimezone().isoformat()

default_holdings = {
    "notes": "Edit quantities or sub-portfolios here; live spot prices update automatically when online.",
    "sub_portfolios": [
        {"name": "My Main Portfolio", "usd": 35337225938.34, "change_24h_pct": 1.10},
        {"name": "Portfolio 2", "usd": 4316311760.39, "change_24h_pct": 1.77},
        {"name": "Portfolio 3", "usd": 517609928.79, "change_24h_pct": 2.07},
        {"name": "Portfolio 4", "usd": 14137257474.18, "change_24h_pct": 1.08},
        {"name": "robdoe.com infur...", "usd": 0.00, "change_24h_pct": 0.0},
        {"name": "Robdoe.Operator", "usd": 0.00, "change_24h_pct": 0.0},
        {"name": "Portfolio 7", "usd": 9716046.56, "change_24h_pct": 0.92},
        {"name": "Portfolio 8", "usd": 341195521.62, "change_24h_pct": 0.84},
        {"name": "Portfolio 9", "usd": 301404246.24, "change_24h_pct": 1.80},
    ],
    "token_positions": [
        {"symbol": "BTC", "coingecko_id": "bitcoin", "amount": 814540.00, "fallback_usd": 59688.78, "fallback_24h_pct": 0.28},
        {"symbol": "BNB", "coingecko_id": "binancecoin", "amount": 6850000.00, "fallback_usd": 565.56, "fallback_24h_pct": 2.05},
        {"symbol": "ETH", "coingecko_id": "ethereum", "amount": 555286.00, "fallback_usd": 1661.77, "fallback_24h_pct": -0.21},
        {"symbol": "SOL", "coingecko_id": "solana", "amount": 8550000.00, "fallback_usd": 72.53, "fallback_24h_pct": -0.71},
        {"symbol": "TRX", "coingecko_id": "tron", "amount": 0.0, "fallback_usd": 0.2886, "fallback_24h_pct": 0.0},
        {"symbol": "XYO", "coingecko_id": "xyo-network", "amount": 60.71394, "fallback_usd": 0.002341, "fallback_24h_pct": 0.0},
    ],
    "limit_order_ref": {
        "pair": "XYO -> mUSD",
        "to_address_short": "0xacaA9...35DA",
        "target_musd_per_xyo": 0.00233946,
        "ui_approx_usd": 0.002341,
        "ui_vs_market_pct": 0.57,
    },
}

if not holdings_p.exists():
    holdings_p.write_text(json.dumps(default_holdings, indent=2) + "\n", encoding="utf-8")

cfg = json.loads(holdings_p.read_text(encoding="utf-8"))
positions = cfg.get("token_positions", [])
cg_ids = [p["coingecko_id"] for p in positions if p.get("coingecko_id")]

def fetch_json(url: str, timeout: float = 6.0):
    req = urllib.request.Request(
        url,
        headers={"User-Agent": "TronGrid-Termux-Snapshot/1.0", "Accept": "application/json"},
    )
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return json.loads(resp.read().decode("utf-8"))

live_prices = {}
price_source = "fallback_reference"
if cg_ids:
    ids_param = ",".join(dict.fromkeys(cg_ids))
    cg_url = (
        f"https://api.coingecko.com/api/v3/simple/price"
        f"?ids={ids_param}&vs_currencies=usd&include_24hr_change=true"
    )
    try:
        data = fetch_json(cg_url)
        if isinstance(data, dict) and any(k in data for k in cg_ids):
            live_prices = data
            price_source = "coingecko_live"
    except (urllib.error.URLError, TimeoutError, ValueError, Exception):
        live_prices = {}

enriched_tokens = []
total_tokens_usd = 0.0
for pos in positions:
    cg_id = pos.get("coingecko_id", "")
    amt = float(pos.get("amount", 0.0))
    fb_price = float(pos.get("fallback_usd", 0.0))
    fb_chg = float(pos.get("fallback_24h_pct", 0.0))

    if cg_id in live_prices and isinstance(live_prices[cg_id], dict) and "usd" in live_prices[cg_id]:
        price = float(live_prices[cg_id]["usd"])
        chg_24h = float(live_prices[cg_id].get("usd_24h_change") or 0.0)
        src = "live"
    else:
        price = fb_price
        chg_24h = fb_chg
        src = "fallback"

    val_usd = amt * price
    total_tokens_usd += val_usd
    enriched_tokens.append({
        "symbol": pos["symbol"],
        "amount": amt,
        "price_usd": price,
        "change_24h_pct": chg_24h,
        "value_usd": val_usd,
        "price_source": src,
    })

for tok in enriched_tokens:
    tok["weight_pct"] = (tok["value_usd"] / total_tokens_usd * 100.0) if total_tokens_usd > 0 else 0.0

sub_portfolios = cfg.get("sub_portfolios", [])
sub_total_usd = sum(float(s.get("usd", 0.0)) for s in sub_portfolios)
sub_24h_delta_usd = sum(
    float(s.get("usd", 0.0)) * (float(s.get("change_24h_pct", 0.0)) / 100.0)
    for s in sub_portfolios
)
sub_24h_pct = (sub_24h_delta_usd / sub_total_usd * 100.0) if sub_total_usd > 0 else 0.0

# Macro vs micro concentration entropy across non-zero token positions
weights = [t["value_usd"] / total_tokens_usd for t in enriched_tokens if t["value_usd"] > 0 and total_tokens_usd > 0]
shannon_entropy = -sum(w * math.log2(w) for w in weights) if weights else 0.0
max_entropy = math.log2(len(weights)) if len(weights) > 1 else 1.0
normalized_entropy = (shannon_entropy / max_entropy) if max_entropy > 0 else 0.0

xyo_tok = next((t for t in enriched_tokens if t["symbol"] == "XYO"), None)
xyo_spot = xyo_tok["price_usd"] if xyo_tok else 0.0
lim_ref = cfg.get("limit_order_ref", {})
target_musd = float(lim_ref.get("target_musd_per_xyo", 0.00233946))
implied_spread_pct = ((target_musd - xyo_spot) / xyo_spot * 100.0) if xyo_spot > 0 else 0.0

prev_sha256 = None
if history_p.exists():
    lines = [ln for ln in history_p.read_text(encoding="utf-8").splitlines() if ln.strip()]
    if lines:
        prev_sha256 = hashlib.sha256(lines[-1].encode("utf-8")).hexdigest()

snapshot = {
    "timestamp": ts,
    "price_source": price_source,
    "prev_history_sha256": prev_sha256,
    "sub_portfolios_summary": {
        "total_usd": round(sub_total_usd, 2),
        "est_24h_change_usd": round(sub_24h_delta_usd, 2),
        "est_24h_change_pct": round(sub_24h_pct, 4),
        "items": sub_portfolios,
    },
    "token_positions_summary": {
        "total_usd": round(total_tokens_usd, 2),
        "shannon_entropy_bits": round(shannon_entropy, 6),
        "normalized_entropy": round(normalized_entropy, 6),
        "positions": enriched_tokens,
    },
    "limit_order_check": {
        **lim_ref,
        "current_xyo_spot_usd": xyo_spot,
        "implied_vs_spot_pct": round(implied_spread_pct, 4),
    },
}

json_bytes = (json.dumps(snapshot, indent=2) + "\n").encode("utf-8")
out_json_p.write_bytes(json_bytes)
snap_sha = hashlib.sha256(json_bytes).hexdigest()
out_sha_p.write_text(f"{snap_sha}  {out_json_p.name}\n", encoding="utf-8")

history_record = {
    "timestamp": ts,
    "price_source": price_source,
    "snapshot_sha256": snap_sha,
    "prev_history_sha256": prev_sha256,
    "sub_portfolios_total_usd": round(sub_total_usd, 2),
    "token_positions_total_usd": round(total_tokens_usd, 2),
    "normalized_entropy": round(normalized_entropy, 6),
}
with history_p.open("a", encoding="utf-8") as hf:
    hf.write(json.dumps(history_record, separators=(",", ":")) + "\n")

md_lines = [
    f"# Live Portfolio & Grid Snapshot ({ts})",
    f"- **Price Feed:** `{price_source}` | **Snapshot SHA-256:** `{snap_sha[:16]}...`",
    f"- **Sub-Portfolios Total:** `${sub_total_usd:,.2f}` (est. 24h: `${sub_24h_delta_usd:+,.2f}` / `{sub_24h_pct:+.2f}%`)",
    f"- **Tracked Token Positions Total:** `${total_tokens_usd:,.2f}` | **Concentration Entropy:** `{shannon_entropy:.4f}` bits (`norm={normalized_entropy:.4f}`)",
    "",
    "## Tracked Token Positions",
]
for t in enriched_tokens:
    md_lines.append(
        f"- **{t['symbol']}** (`{t['price_source']}`): `{t['amount']:,.4f}` @ `${t['price_usd']:,.6f}` (`{t['change_24h_pct']:+.2f}%`) = **`${t['value_usd']:,.2f}`** (`{t['weight_pct']:.2f}%`)"
    )

md_lines += [
    "",
    "## Limit Order Reference",
    f"- **{lim_ref.get('pair', 'XYO -> mUSD')}** (`{lim_ref.get('to_address_short', '')}`): target `{target_musd}` (`UI ~${lim_ref.get('ui_approx_usd')}`), spot `${xyo_spot:,.6f}` (`diff={implied_spread_pct:+.2f}%`)",
]
out_md_p.write_text("\n".join(md_lines) + "\n", encoding="utf-8")
print(out_md_p.read_text(encoding="utf-8"))
PY

sha256sum -c "$OUT_SHA"

if [[ "$DO_COMMIT" -eq 1 ]]; then
  python3 "$GRID_DIR/kinetic_momentum_commit.py" --pin-ipfs
fi
