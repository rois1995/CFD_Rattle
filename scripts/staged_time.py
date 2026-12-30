#!/usr/bin/env python3
"""Measure complete F2-1 processes on the reserved CPUs, including mesh construction."""

import os
import statistics
import time

PROGRAM = "bazel-bin/blocks/programs/staged_run/blocks_staged_run"
MODES = ["direct1", "staged1", "direct2", "staged2"]


def run(mode, cpus):
    start = time.monotonic_ns()
    pid = os.fork()
    if pid == 0:
        os.sched_setaffinity(0, cpus[:int(mode[-1])])
        os.execv(PROGRAM, [PROGRAM, mode])
    _, status, usage = os.wait4(pid, 0)
    elapsed = (time.monotonic_ns() - start) / 1e9
    if status != 0:
        raise SystemExit(f"{mode} failed with wait status {status}")
    return elapsed, usage.ru_maxrss


def main():
    cpus = sorted(os.sched_getaffinity(0))
    if os.environ.get("AGENT_CPU_SLOTS") != "2" or len(cpus) != 2:
        raise SystemExit("Run under agent-cpu --two")
    print(f"CPUS={cpus} TABLE_BYTES={32768 * 3 * 4 * 8}", flush=True)
    samples = {mode: [] for mode in MODES}
    for mode in MODES:
        run(mode, cpus)
    for turn in range(8):
        offset = turn % len(MODES)
        for mode in MODES[offset:] + MODES[:offset]:
            elapsed, rss = run(mode, cpus)
            samples[mode].append((elapsed, rss))
            print(f"{mode} run={turn + 1} wall_s={elapsed:.6f} maxrss_kib={rss}", flush=True)
    for mode, rows in samples.items():
        times, peaks = zip(*rows)
        print(f"MEDIAN[{mode}] wall_s={statistics.median(times):.6f} maxrss_kib={statistics.median(peaks):g}")


if __name__ == "__main__":
    main()
