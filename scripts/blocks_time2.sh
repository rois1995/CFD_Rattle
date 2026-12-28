#!/usr/bin/env bash
# blocks_time2.sh [RUNS]: the time of the one solver on three grids in two dimensions (blocks/turns2), with 1 lane and with 4 lanes
# along the rows. It has NO limit: it only prints. A program that does not end with code 0 is an error.
# One core. One run of each program does not count; then RUNS turns (default 7) of all programs, and the order rotates.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
RUNS=${1:-7}
CASES="grid_16 grid_64 grid_256"
targets=()
for c in $CASES; do
  targets+=("//blocks/turns2:${c}_one" "//blocks/turns2:${c}_four")
done
source scripts/env.sh
source scripts/phase0a_guard.sh
phase0a_guard "$TOOLCHAIN_DIR"
taskset -c 0,1 bazel --nohome_rc --nosystem_rc build --disk_cache= --remote_cache= --define checked=off --lockfile_mode=off "${targets[@]}"
python3 -I - "$RUNS" $CASES <<'PY'
import os, statistics, sys
runs, cases = int(sys.argv[1]), sys.argv[2:]
os.sched_setaffinity(0, {min(os.sched_getaffinity(0))})
def run(path):
    pid = os.fork()
    if pid == 0:
        os.execv(path, [path])
    _, status, usage = os.wait4(pid, 0)
    if status != 0:
        raise SystemExit(f"ERROR: {path} ended with status {status}")
    return usage.ru_utime + usage.ru_stime
NEW = "bazel-bin/blocks/turns2"
for c in cases:
    names = {"1 lane": f"{NEW}/{c}_one", "4 lanes": f"{NEW}/{c}_four"}
    keys = list(names)
    times = {k: [] for k in keys}
    for k in keys:
        run(names[k])
    for i in range(runs):
        j = i % len(keys)
        for k in keys[j:] + keys[:j]:
            times[k].append(run(names[k]))
    m = {k: statistics.median(times[k]) for k in keys}
    print(f"TIME[{c}]: " + ", ".join(f"{k} {m[k]:.4f}s" for k in keys))
    print(f"RATIO[{c}]: 4 lanes / 1 lane {m['4 lanes'] / m['1 lane']:.3f}")
PY
echo "BLOCKS_TIME2=PASS (no limit)"
