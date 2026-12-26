#!/usr/bin/env python3
"""V1-4: the numbers that lanes_gas_run, lanes_gas_turns and lanes_euler expect, computed again outside Rattle with numpy.

Reads the sizes, the expected numbers, the time steps and the tables of E1-6 from the Rattle sources. Exits with 1 if one
number is different. From the repo root: python3 -I blocks1d/checks/V1-4.py
"""
import re
import struct
import sys
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parent.parent
MASK = 2**64 - 1
RK3 = ((0.75, 0.25), (0.3333333333333333, 0.6666666666666666))


def find(text, pattern, what):
    """The only match of a pattern; a changed source must not pass unseen."""
    found = re.findall(pattern, text, re.S)
    if len(found) != 1:
        sys.exit(f"error: {what}: {len(found)} matches instead of 1")
    return found[0]


def numbers(text):
    return [int(x) for x in re.findall(r"\d+", text)]


def as_float(bits):
    return struct.unpack("<d", struct.pack("<Q", bits))[0]


def start(n):
    """`start` of lanes_gas_turns/src/lib.rt: 3 rows of n numbers."""
    def spread(low, i, factor):
        return low + i * factor % 1009 * 4398046511104

    out = np.empty((3, n))
    for i in range(n):
        out[0, i] = as_float(spread(4607182418800017408, i, 6397))
        out[1, i] = as_float(spread(4602678819172646912, i, 7919) ^ (i % 2) << 63)
        out[2, i] = as_float(spread(4611686018427387904, i, 5281))
    return out


def number(u):
    """`bits` of lanes_gas_turns/src/lib.rt."""
    h = 1
    for x in u.T.ravel():
        h = ((h << 5 | h >> 59) & MASK) ^ struct.unpack("<Q", struct.pack("<d", x))[0]
    return h


def faces(gamma, u):
    """The n + 1 Rusanov fluxes of the gas on a ring, and the largest speed."""
    side = np.concatenate([u[:, -1:], u, u[:, :1]], axis=1)
    r, m, e = side
    v = m / r
    p = (gamma - 1.0) * (e - m * m / (2.0 * r))
    c = np.sqrt(gamma * p / r)
    size = np.abs(v) + c
    f = np.stack([m, m * v + p, (e + p) * v])
    a = np.maximum(size[:-1], size[1:])
    return 0.5 * (f[:, :-1] + f[:, 1:]) - a * 0.5 * (side[:, 1:] - side[:, :-1]), a.max()


def euler(u, k, f):
    return u - k * (f[:, 1:] - f[:, :-1])


def cfl_run(gamma, u, rk3, dx=0.0125, cfl=0.4, end=0.125):
    """To the time `end` with the rule of E1-6. Also gives the number of steps."""
    t, steps = 0.0, 0
    while t < end:
        f, wave = faces(gamma, u)
        left, best = end - t, cfl * dx / wave
        dt = best if best < left else left
        k = dt / dx
        t = end if dt == left else min(t + dt, end)
        v = euler(u, k, f)
        for a, b in RK3 if rk3 else ():
            v = a * u + b * euler(v, k, faces(gamma, v)[0])
        u, steps = v, steps + 1
    return u, steps


def fixed_run(gamma, n, lam, steps):
    u = start(n)
    for _ in range(steps):
        u = euler(u, lam, faces(gamma, u)[0])
    return number(u)


def main():
    bad = 0

    def compare(what, got, expected):
        nonlocal bad
        if got != expected:
            bad += 1
            print(f"DIFFERENT {what}: numpy {got}, source {expected}")

    run = (ROOT / "lanes_gas_run/src/main.rt").read_text("utf-8")
    rule = tuple(float(x) for x in find(run, r"CflRule \{ dx: ([\d.]+), cfl: ([\d.]+), end: ([\d.]+) \}", "time rule"))
    sizes = numbers(find(run, r"black_box\(\[(.*?)\]\)", "sizes"))
    for name, gamma, rk3 in (("two", 2.0, False), ("air", 1.4, False), ("rk3", 1.4, True)):
        table = numbers(find(run, rf"let {name} = \[(.*?)\];", name))
        if len(table) != len(sizes):
            sys.exit(f"error: {name} has {len(table)} numbers for {len(sizes)} sizes")
        for n, expected in zip(sizes, table):
            # A grid without cells is not run
            compare(f"lanes_gas_run {name} n={n}", number(cfl_run(gamma, start(n), rk3, *rule)[0]) if n else 0, expected)
    print(f"lanes_gas_run: {len(sizes)} sizes, 3 tables")

    lib = (ROOT / "lanes_gas_turns/src/lib.rt").read_text("utf-8")
    gamma = float(find(lib, r"Gas \{ gamma: ([\d.]+) \}", "gamma"))
    lam, dt, end = (float(x) for x in find(lib, r"FixedStep \{ lam: ([\d.]+), dt: ([\d.]+), end: ([\d.]+) \}", "time steps"))
    steps = round(end / dt)
    done = {}
    mains = sorted((ROOT / "lanes_gas_turns").glob("*/main.rt"))
    if not mains:
        sys.exit("error: no program in lanes_gas_turns")
    for path in mains:
        text = path.read_text("utf-8")
        n, expected = int(find(text, r"black_box\((\d+)\)", f"{path}: size")), int(find(text, r"== (\d+) \{ 0 \}", f"{path}: number"))
        if n not in done:
            done[n] = fixed_run(gamma, n, lam, steps)
        compare(f"lanes_gas_turns {path.parent.name} n={n}", done[n], expected)
    print(f"lanes_gas_turns: {len(mains)} programs, {steps} steps")

    # The case of E1-6: from the start tables to the reference tables in 95 steps
    source = (ROOT / "euler/src/lib.rt").read_text("utf-8")

    def table(name):
        values = [float(x) for x in find(source, rf"pub fn {name}\(\) -> \[f64; 80\].*?\n\{{\n    \[(.*?)\]\n", name).split(",") if x.strip()]
        if len(values) != 80:
            sys.exit(f"error: {name} has {len(values)} numbers")
        return values

    u, steps = cfl_run(2.0, np.array([table(f"initial_{x}") for x in "rme"]), False)
    compare("lanes_euler steps", steps, int(find((ROOT / "lanes_euler/src/main.rt").read_text("utf-8"), r"end\.steps == (\d+)", "steps")))
    compare("lanes_euler state", number(u), number(np.array([table(f"reference_{x}") for x in "rme"])))
    print(f"lanes_euler: {steps} steps")
    print("different numbers:", bad)
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
