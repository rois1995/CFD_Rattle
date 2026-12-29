#!/usr/bin/env bash
# blocks_time4.sh [RUNS]: the time that passes (wall clock) for first and for second order on 32768 triangles, with 1 and with 2 threads,
# 4 lanes, 32 steps (blocks/turns_tilts). It has NO limit: it only prints. A program that does not end with code 0 is an error. Two cores.
# One run of each program does not count; then RUNS turns (default 7) of all programs, and the order rotates.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
RUNS=${1:-7}
source scripts/env.sh
source scripts/phase0a_guard.sh
phase0a_guard "$TOOLCHAIN_DIR"
targets=()
for k in first second; do for t in 1 2; do targets+=("//blocks/turns_tilts:tri_${k}_t${t}"); done; done
taskset -c 0,1 bazel --nohome_rc --nosystem_rc build --disk_cache= --remote_cache= --define checked=off --lockfile_mode=off "${targets[@]}"
python3 -I - "$RUNS" <<'PY'
import os, statistics, sys, time
runs = int(sys.argv[1])
cores = sorted(os.sched_getaffinity(0))[:2]
if len(cores) < 2:
    raise SystemExit("ERROR: two cores are needed")
os.sched_setaffinity(0, cores)
def run(path):
    start = time.perf_counter()
    code = os.spawnv(os.P_WAIT, path, [path])
    if code != 0:
        raise SystemExit(f"ERROR: {path} ended with status {code}")
    return time.perf_counter() - start
keys = [(k, t) for k in ("first", "second") for t in (1, 2)]
path = {k: f"bazel-bin/blocks/turns_tilts/tri_{k[0]}_t{k[1]}" for k in keys}
times = {k: [] for k in keys}
for k in keys:
    run(path[k])
for i in range(runs):
    j = i % len(keys)
    for k in keys[j:] + keys[:j]:
        times[k].append(run(path[k]))
m = {k: statistics.median(times[k]) for k in keys}
print("TIME[triangles]: " + ", ".join(f"{k} order {t} thread{'s' if t > 1 else ''} {m[k, t]:.4f}s" for k, t in keys))
print(f"RATIO[triangles]: second / first order {m['second', 1] / m['first', 1]:.2f} (1 thread), {m['second', 2] / m['first', 2]:.2f} (2 threads); "
      f"2 threads / 1 thread {m['first', 2] / m['first', 1]:.3f} (first order), {m['second', 2] / m['second', 1]:.3f} (second order)")
PY
echo "BLOCKS_TIME4=PASS (no limit)"
