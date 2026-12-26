#!/usr/bin/env python3
"""V1-2 and V1-3: the numbers that lanes_run and lanes_turns expect, computed again outside Rattle with numpy.

Reads the sizes, the expected numbers and the time steps from the Rattle sources. Exits with 1 if one number is different.
From the repo root: python3 -I blocks1d/checks/V1-2.py
"""
import re
import struct
import sys
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parent.parent
MASK = 2**64 - 1


def find(text, pattern, what):
    """The only match of a pattern; a changed source must not pass unseen."""
    found = re.findall(pattern, text, re.S)
    if len(found) != 1:
        sys.exit(f"error: {what}: {len(found)} matches instead of 1")
    return found[0]


def numbers(text):
    return [int(x) for x in re.findall(r"\d+", text)]


def start(n):
    """`start` of lanes_turns/src/lib.rt."""
    out = np.empty(n)
    for i in range(n):
        bits = 4602678819172646912 + i * 7919 % 1009 * 4398046511104
        out[i] = struct.unpack("<d", struct.pack("<Q", bits ^ (i % 2) << 63))[0]
    return out


def number(u):
    """`bits` of lanes_turns/src/lib.rt."""
    h = 1
    for x in u:
        h = ((h << 5 | h >> 59) & MASK) ^ struct.unpack("<Q", struct.pack("<d", x))[0]
    return h


def faces(u):
    """The n + 1 Rusanov fluxes of Burgers on a ring, and the largest speed."""
    side = np.concatenate([u[-1:], u, u[:1]])
    size = np.abs(side)
    a = np.maximum(size[:-1], size[1:])
    f = side * side * 0.5
    return 0.5 * (f[:-1] + f[1:]) - a * 0.5 * (side[1:] - side[:-1]), a.max()


def euler(u, k, f):
    return u - k * (f[1:] - f[:-1])


def cfl_run(n, rk3):
    """To t = 0.125 with the rule `Cfl` of blocks1d/euler."""
    u, t = start(n), 0.0
    while t < 0.125:
        f, wave = faces(u)
        left, best = 0.125 - t, 0.4 * 0.0125 / wave
        dt = best if best < left else left
        k = dt / 0.0125
        t = 0.125 if dt == left else min(t + dt, 0.125)
        v = euler(u, k, f)
        if rk3:
            for a, b in ((0.75, 0.25), (0.3333333333333333, 0.6666666666666666)):
                v = a * u + b * euler(v, k, faces(v)[0])
        u = v
    return number(u)


def fixed_run(n, lam, steps):
    u = start(n)
    for _ in range(steps):
        u = euler(u, lam, faces(u)[0])
    return number(u)


def main():
    bad = 0

    def compare(what, got, expected):
        nonlocal bad
        if got != expected:
            bad += 1
            print(f"DIFFERENT {what}: numpy {got}, source {expected}")

    run = (ROOT / "lanes_run/src/main.rt").read_text("utf-8")
    sizes = numbers(find(run, r"black_box\(\[(.*?)\]\)", "sizes"))
    tables = {name: numbers(find(run, rf"let {name} = \[(.*?)\];", name)) for name in ("euler", "rk3")}
    for name, table in tables.items():
        if len(table) != len(sizes):
            sys.exit(f"error: {name} has {len(table)} numbers for {len(sizes)} sizes")
        for n, expected in zip(sizes, table):
            # A grid without cells is not run
            compare(f"lanes_run {name} n={n}", cfl_run(n, name == "rk3") if n else 0, expected)
    print(f"lanes_run: {len(sizes)} sizes, 2 methods")

    lib = (ROOT / "lanes_turns/src/lib.rt").read_text("utf-8")
    lam, dt, end = (float(x) for x in find(lib, r"FixedStep \{ lam: ([\d.]+), dt: ([\d.]+), end: ([\d.]+) \}", "time steps"))
    steps = round(end / dt)
    done = {}
    mains = sorted((ROOT / "lanes_turns").glob("*/main.rt"))
    if not mains:
        sys.exit("error: no program in lanes_turns")
    for path in mains:
        text = path.read_text("utf-8")
        n, expected = int(find(text, r"black_box\((\d+)\)", f"{path}: size")), int(find(text, r"== (\d+) \{ 0 \}", f"{path}: number"))
        if n not in done:
            done[n] = fixed_run(n, lam, steps)
        compare(f"lanes_turns {path.parent.name} n={n}", done[n], expected)
    print(f"lanes_turns: {len(mains)} programs, {steps} steps")
    print("different numbers:", bad)
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
