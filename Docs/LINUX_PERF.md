# Linux x86_64 performance branch (`linux-perf`)

Goal: hold 60 / 90 / 120 / 144 Hz on Linux. Upstream (cefege v0.2.2) is tuned and measured on
Apple silicon only; on x86_64 Linux the engine was CPU-bound on its main thread, with the GPU
mostly idle.

Every change here preserves behavior: it is measured with `Build/perf_baseline.py`, checked
with `Build/rng_equiv.py` (byte-identical RNG traces against the upstream v0.2.2 binary) and,
for anything that touches rendering, `Build/frame_equiv.py`.

## Results

`perf_baseline` p50 tick in ms (uncapped, VSync off, fixed step, hidden window, 600 ticks),
Ryzen 7 4800H + RX 5600M (RADV), Arch Linux. fps = 1000 / p50.

| Map | upstream p50 ms | branch p50 ms | speedup | upstream fps | branch fps | branch p99 ms |
|---|---:|---:|---:|---:|---:|---:|
| GreatHall_G | 29.27 | 17.97 | 1.63x | 34.2 | 55.7 | 20.80 |
| Grandstaircase_hub | 24.28 | 13.35 | 1.82x | 41.2 | 74.9 | 34.40 |
| Grounds_hub | 24.44 | 14.06 | 1.74x | 40.9 | 71.1 | 20.23 |
| Entryhall_hub | 20.65 | 11.57 | 1.78x | 48.4 | 86.4 | 24.74 |
| Adv1Willow | 18.20 | 10.96 | 1.66x | 54.9 | 91.2 | 13.71 |
| Ch2Skurge | 17.68 | 9.28 | 1.90x | 56.6 | 107.7 | 12.82 |
| Duel01 | 17.03 | 9.80 | 1.74x | 58.7 | 102.1 | 14.54 |
| Quidditch | 15.83 | 8.88 | 1.78x | 63.2 | 112.7 | 13.11 |
| PrivetDr | 9.22 | 4.22 | 2.18x | 108.5 | 236.8 | 9.36 |

Upstream = the v0.2.2 release source built for generic x86-64 (no frame pointers); branch =
commit d9a9ec5. Interleaved runs in one session, median of 3 samples per map and binary.
Grandstaircase_hub and Entryhall_hub p99 include cutscene-script spikes (see known issues).
The 42-map `Build/smoke_maps.py` retail sweep passes 42/42 on both binaries.

Per-commit numbers are in each commit message; interleaved A/B runs (6 samples per binary,
alternating) are used for differences under about 3%, because separate batches drift by up to
2%.

## What was slow, and the fixes

| Commit | Cost removed |
|---|---|
| target x86-64-v3 | `f32::mul_add` became an out-of-line runtime-dispatched `fmaf` call |
| reflection lookup cache | per-frame UI hooks looked up absent classes by name; each miss scanned every object |
| popup page cache | the resolution popup hook scanned every object on every Draw |
| bind group dedupe | a frame/texture bind group was created per draw |
| `find_field` / `intern_str` caches | per-frame field-chain walks and case-folded name hashing |
| verified path cache | AOT script object literals re-resolved their path on every execution |
| TSC `appCycles` | stat timers called `clock_gettime` several times per mesh surface |
| dynamic params offset | a params bind group was created per draw |
| batched triangle fill | two dynamic adapter calls per mesh vertex |
| arena scratch reuse | staging vectors regrown (and recopied) from empty every flush |

## Tools

- `Tools/linux/build.sh [cmake --build args]`: memory-safe build (one Cargo product at a time,
  `CARGO_BUILD_JOBS=4`, MemAvailable watchdog). A `-j16` build of 0.2.2's generated script
  crates exhausted 30 GB.
- `Tools/linux/bench.sh [label] [maps] [repeats] [bin]`: per-sample uncapped benchmark;
  reports CutError counts instead of discarding those samples.
- Profiling: frame pointers are kept (`.cargo/config.toml`), so
  `perf record -e cpu-clock:u --user-callchains --call-graph fp -D 8000 -- python3 -I
  Build/perf_baseline.py --one GreatHall_G --engine-bin BIN ...` gives full call graphs
  (DWARF unwinding recovers only the leaf frame). `perf_event_paranoid=2` is enough.
  The process name in `perf script --comm` is the binary's file name.

## Dev-loop notes

- Build only `--target cargo-build_hp2_game_rust` while iterating, and copy
  `out/linux-x64/hp2_game_rust` into `dist/linux-x64/bin/`. Building `hp2_linux_dist` (which
  builds `hp2_import`) invalidates the shared crates, so the next game build recompiles about
  30 crates. Passing the importer's link fix through an env var instead of RUSTFLAGS did not
  stop this, so Corrosion's per-product Cargo invocations differ in some other way.
- Do not edit sources while a build runs: Cargo reads each crate when it reaches it, so the
  binary can mix old and new code. Archive each tested binary under `out/bins/<label>`.

## Known pre-existing issues (not caused by this branch)

- `frame_equiv`: Adv1Willow 120, Grounds_hub 240 and Duel01 30 vary between runs of the
  *same* binary, and change when the upstream binary runs under CPU load: some animated mesh
  input depends on wall-clock time even with `--fixed-dt`.
- Loading hub maps directly logs cutscene CutErrors (Grandstaircase_hub: 478 in 600 ticks),
  because campaign state that earlier story events set up is missing.
- `hp2-core` lib tests: 4 fail without an isolated CTest environment (`rng_seed` x2,
  `unix_process` x2); the same 4 fail on upstream.
- `HP2_STOCK_MENUS=1` disables `retail_frontend` and exposes the development level selector.
