#!/usr/bin/env bash
# Uncapped retail benchmark via Build/perf_baseline.py, printed as p50/p99 ms and fps.
# Usage: Tools/linux/bench.sh [label] [maps] [repeats] [engine-bin]
# Defaults: label=current, maps=GreatHall_G,Grandstaircase_hub,PrivetDr,Grounds_hub, repeats=3
# Note: perf_baseline marks samples with cutscene CutErrors as FAILED; their timings are
# still valid, so this script reads every PERF_SAMPLE (including .error files).
set -u
cd "$(dirname "$0")/../.."
LABEL="${1:-current}"
MAPS="${2:-GreatHall_G,Grandstaircase_hub,PrivetDr,Grounds_hub}"
REPEATS="${3:-3}"
BIN="${4:-$PWD/dist/linux-x64/bin/hp2_game_rust}"
DATA="${HP2_DATA_ROOT:-$HOME/.local/share/harry-potter-2/Data/Retail}"
OUT="${HP2_BENCH_DIR:-$PWD/out/bench}/$LABEL"
rm -rf "$OUT"; mkdir -p "$OUT"
python3 -I Build/perf_baseline.py --engine-bin "$BIN" --data-root "$DATA" --maps "$MAPS" \
  --ticks 600 --repeats "$REPEATS" --label "$LABEL" --output "$OUT/report.json" > "$OUT/run.log" 2>&1
python3 -I - "$OUT" <<'EOF'
import json, re, sys, pathlib, statistics
out = pathlib.Path(sys.argv[1])
rows = {}
# perf_baseline writes per-sample logs next to the report; also scan its run log.
text = (out / "run.log").read_text(errors="replace")
for path in out.rglob("*"):
    if path.is_file() and path.suffix in (".error", ".json") or path.name.endswith(".sample"):
        text += "\n" + path.read_text(errors="replace")
for m in re.finditer(r"PERF_SAMPLE (\{.*\})", text):
    s = json.loads(m.group(1))
    rows.setdefault(s["map"], []).append(s)
print(f"{'map':<20}{'n':>3}{'p50 ms':>9}{'p99 ms':>9}{'fps@p50':>9}")
for name, ss in sorted(rows.items()):
    seen = {}
    for s in ss:
        seen[(s["tick"]["p50"], s["tick"]["p99"])] = s
    ss = list(seen.values())
    p50 = statistics.median(s["tick"]["p50"] for s in ss)
    p99 = statistics.median(s["tick"]["p99"] for s in ss)
    print(f"{name:<20}{len(ss):>3}{p50:>9.2f}{p99:>9.2f}{1000/p50:>9.1f}")
EOF
