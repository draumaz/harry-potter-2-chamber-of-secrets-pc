#!/usr/bin/env bash
# Uncapped retail benchmark: one Build/perf_baseline.py --one sample per map and repeat
# (fresh process, FrameRateLimit=1000, VSync off, --fixed-dt, hidden window).
# perf_baseline's batch mode aborts at the first sample with cutscene CutErrors; this keeps
# every sample and reports the CutError count next to the timings instead.
# Usage: Tools/linux/bench.sh [label] [maps] [repeats] [engine-bin]
set -u
cd "$(dirname "$0")/../.."
LABEL="${1:-current}"
MAPS="${2:-GreatHall_G,Grandstaircase_hub,PrivetDr,Grounds_hub}"
REPEATS="${3:-3}"
BIN="${4:-$PWD/dist/linux-x64/bin/hp2_game_rust}"
DATA="${HP2_DATA_ROOT:-$HOME/.local/share/harry-potter-2/Data/Retail}"
OUT="${HP2_BENCH_DIR:-$PWD/out/bench}/$LABEL"
rm -rf "$OUT"; mkdir -p "$OUT"
sha256sum "$BIN" > "$OUT/engine.sha256"
for map in ${MAPS//,/ }; do
  for ((i = 0; i < REPEATS; i++)); do
    python3 -I Build/perf_baseline.py --one "$map" --engine-bin "$BIN" --data-root "$DATA" \
      --ticks 600 --log "$OUT/$map-$i.log" > "$OUT/$map-$i.sample" 2>&1
  done
done
python3 -I - "$OUT" <<'EOF'
import json, re, sys, pathlib, statistics
out = pathlib.Path(sys.argv[1])
rows = {}
for path in sorted(out.glob("*.sample")):
    m = re.search(r"PERF_SAMPLE (\{.*\})", path.read_text(errors="replace"))
    if not m:
        print(f"NO SAMPLE: {path.name}", file=sys.stderr)
        continue
    s = json.loads(m.group(1))
    rows.setdefault(s["map"], []).append(s)
lines = [f"{'map':<20}{'n':>3}{'p50 ms':>9}{'p99 ms':>9}{'fps@p50':>9}{'cutErr':>8}"]
for name, ss in sorted(rows.items()):
    p50 = statistics.median(s["tick"]["p50"] for s in ss)
    p99 = statistics.median(s["tick"]["p99"] for s in ss)
    cut = max(s.get("cut_error_count", 0) for s in ss)
    lines.append(f"{name:<20}{len(ss):>3}{p50:>9.2f}{p99:>9.2f}{1000/p50:>9.1f}{cut:>8}")
(out / "summary.txt").write_text("\n".join(lines) + "\n")
print("\n".join(lines))
EOF
