#!/usr/bin/env bash
# Memory-safe Linux x64 build: one Cargo product at a time (also avoids the
# shared-target-dir provenance race), capped rustc parallelism, and a watchdog
# that stops the build if MemAvailable drops below HP2_BUILD_MIN_MB.
# Usage: Tools/linux/build.sh [cmake --build args...]   e.g. --target cargo-build_hp2_game_rust
set -u
cd "$(dirname "$0")/../.."
JOBS="${HP2_BUILD_JOBS:-4}"
MIN_MB="${HP2_BUILD_MIN_MB:-4096}"
[ -f out/linux-x64/CMakeCache.txt ] || cmake --preset linux-x64 || exit 1
(
  while sleep 3; do
    avail=$(awk '/MemAvailable/{print int($2/1024)}' /proc/meminfo)
    if [ "$avail" -lt "$MIN_MB" ]; then
      echo "build.sh watchdog: MemAvailable ${avail} MB < ${MIN_MB} MB, stopping build" >&2
      pkill -f 'cmake --build --preset linux-x64'; pkill -x cargo; pkill -x rustc
      exit 0
    fi
  done
) &
watchdog=$!
trap 'kill $watchdog 2>/dev/null' EXIT
CARGO_BUILD_JOBS="$JOBS" cmake --build --preset linux-x64 -j1 "$@"
