#!/usr/bin/env bash
# blocks_time3.sh [RUNS]: the time that passes (wall clock) for the one solver with 1 and with 2 threads, on three grids in two dimensions,
# 4 lanes (blocks/turns_teams), next to the time loop without threads (blocks/turns2, where it has the grid). It has NO limit: it only
# prints. A program that does not end with code 0 is an error. Two cores. One run of each program does not count; then RUNS turns
# (default 7) of all programs, and the order rotates.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
RUNS=${1:-7}
source scripts/env.sh
source scripts/phase0a_guard.sh
phase0a_guard "$TOOLCHAIN_DIR"
targets=(//blocks/turns2:grid_64_four //blocks/turns2:grid_256_four)
for n in 64 256 512; do targets+=("//blocks/turns_teams:grid_${n}_t1" "//blocks/turns_teams:grid_${n}_t2"); done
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
B = "bazel-bin/blocks"
for n in (64, 256, 512):
    names = {"1 thread": f"{B}/turns_teams/grid_{n}_t1", "2 threads": f"{B}/turns_teams/grid_{n}_t2"}
    if n < 512:
        names["no threads"] = f"{B}/turns2/grid_{n}_four"
    keys = list(names)
    times = {k: [] for k in keys}
    for k in keys:
        run(names[k])
    for i in range(runs):
        j = i % len(keys)
        for k in keys[j:] + keys[:j]:
            times[k].append(run(names[k]))
    m = {k: statistics.median(times[k]) for k in keys}
    print(f"TIME[grid_{n}]: " + ", ".join(f"{k} {m[k]:.4f}s" for k in keys))
    print(f"RATIO[grid_{n}]: 2 threads / 1 thread {m['2 threads'] / m['1 thread']:.3f}"
          + (f", 1 thread / no threads {m['1 thread'] / m['no threads']:.3f}" if n < 512 else ""))
PY
echo "BLOCKS_TIME3=PASS (no limit)"
