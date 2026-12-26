#!/usr/bin/env python3
"""V1-1: time of the face loops. Use: agent-cpu python3 -I blocks1d/checks/V1-1-time.py bazel-bin/blocks1d/face_lanes [TURNS]

Rule, written before the first run of this script: 4 lanes are a gain for a model only if the median time of the
program with 4 lanes is at most 0.80 of the median time of the FASTEST scalar program of that model.
Time: user + system CPU time (wait4), one core, one run of each program that does not count, then TURNS turns; in
each turn every program runs once and the order rotates.
"""
import os, statistics, sys
LIMIT = 0.80
SCALAR = ["solver", "cells", "split", "once", "blocks1"]
LANES = ["direct", "blocks4"]
folder, turns = sys.argv[1], int(sys.argv[2]) if len(sys.argv) > 2 else 11
os.sched_setaffinity(0, {min(os.sched_getaffinity(0))})
names = [f"{m}_{v}_loop" for m in ("burgers", "gas") for v in SCALAR + LANES]

def run(name):
    path = os.path.join(folder, name)
    pid = os.fork()
    if pid == 0:
        os.execv(path, [path])
    _, status, usage = os.wait4(pid, 0)
    if status != 0:
        raise SystemExit(f"ERROR: {name} ended with status {status}")
    return usage.ru_utime + usage.ru_stime

for n in names:
    run(n)
times = {n: [] for n in names}
for i in range(turns):
    k = i % len(names)
    for n in names[k:] + names[:k]:
        times[n].append(run(n))
median = {n: statistics.median(t) for n, t in times.items()}
faces = {"burgers": 4096 * 100000, "gas": 4096 * 12000}
for n in names:
    t = times[n]
    print(f"TIME[{n}]: median={median[n]:.4f}s min={min(t):.4f}s max={max(t):.4f}s ns_per_face={median[n] / faces[n.split('_')[0]] * 1e9:.2f} runs={len(t)}")
for m in ("burgers", "gas"):
    best = min(SCALAR, key=lambda v: median[f"{m}_{v}_loop"])
    for v in LANES:
        mine = median[f"{m}_{v}_loop"]
        print(f"RATIO[{m} {v}]: " + " ".join(f"/{s}={mine / median[f'{m}_{s}_loop']:.3f}" for s in SCALAR))
        r = mine / median[f"{m}_{best}_loop"]
        print(f"GAIN[{m} {v}]: ratio to the fastest scalar ({best}) = {r:.3f} limit={LIMIT:.2f} {'YES' if r <= LIMIT else 'NO'}")
