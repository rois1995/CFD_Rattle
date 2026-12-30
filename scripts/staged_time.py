#!/usr/bin/env python3
"""Measure complete F2-1 processes on the reserved CPUs, including mesh construction."""

import os
import statistics
import subprocess
import time

PROGRAM = "bazel-bin/blocks/programs/staged_run/blocks_staged_run"
MODES = ["direct1", "staged1", "direct2", "staged2"]


def run(command, cpus):
    # GNU time launches the measured child so it cannot inherit Python's RSS peak.
    mask = ",".join(map(str, cpus))
    args = ["taskset", "-c", mask, "/usr/bin/time", "-f", "%M", *command]
    start = time.monotonic_ns()
    result = subprocess.run(args, stderr=subprocess.PIPE, text=True, check=True)
    return (time.monotonic_ns() - start) / 1e9, int(result.stderr)


def main():
    cpus = sorted(os.sched_getaffinity(0))
    if os.environ.get("AGENT_CPU_SLOTS") != "2" or len(cpus) != 2:
        raise SystemExit("Run under agent-cpu --two")
    print(f"CPUS={cpus} TABLE_BYTES={32768 * 3 * 4 * 8}", flush=True)
    floors = {}
    for n in (1, 2):
        floors[n] = max(run(["/bin/true"], cpus[:n])[1] for _ in range(8))
        print(f"CONTROL[/bin/true] cpus={n} maxrss_kib={floors[n]}", flush=True)
    samples = {mode: [] for mode in MODES}
    for mode in MODES:
        run([PROGRAM, mode], cpus[:int(mode[-1])])
    for turn in range(8):
        offset = turn % len(MODES)
        for mode in MODES[offset:] + MODES[:offset]:
            n = int(mode[-1])
            elapsed, rss = run([PROGRAM, mode], cpus[:n])
            samples[mode].append((elapsed, rss))
            bound = "<=" if rss <= floors[n] else "="
            print(f"{mode} run={turn + 1} wall_s={elapsed:.6f} maxrss_kib{bound}{rss}", flush=True)
    for mode, rows in samples.items():
        times, peaks = zip(*rows)
        bound = "<=" if min(peaks) <= floors[int(mode[-1])] else "="
        print(f"MEDIAN[{mode}] wall_s={statistics.median(times):.6f} maxrss_kib{bound}{statistics.median(peaks):g}")


if __name__ == "__main__":
    main()
