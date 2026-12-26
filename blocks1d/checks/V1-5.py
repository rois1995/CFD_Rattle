#!/usr/bin/env python3
"""V1-5: the numbers that lanes_muscl_run and lanes_muscl_turns expect, computed again outside Rattle with numpy.

Reads the sizes, the expected numbers and the time rules from the Rattle sources. Exits with 1 if one number is different.
From the repo root: python3 -I blocks1d/checks/V1-5.py
"""
import re
import struct
import sys
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parent.parent
MASK = 2**64 - 1
FE, RK2, RK3 = (), ((0.5, 0.5),), ((0.75, 0.25), (0.3333333333333333, 0.6666666666666666))


def find(text, pattern, what):
    """The only match of a pattern; a changed source must not pass unseen."""
    found = re.findall(pattern, text, re.S)
    if len(found) != 1:
        sys.exit(f"error: {what}: {len(found)} matches instead of 1")
    return found[0]


def as_float(bits):
    return struct.unpack("<d", struct.pack("<Q", bits))[0]


def spread(low, i, factor):
    return low + i * factor % 1009 * 4398046511104


def wave_start(n):
    """`start` of lanes_turns."""
    return np.array([[as_float(spread(4602678819172646912, i, 7919) ^ (i % 2) << 63) for i in range(n)]])


def gas_start(n):
    """`start` of lanes_gas_turns: 3 rows of n numbers."""
    return np.array([
        [as_float(spread(4607182418800017408, i, 6397)) for i in range(n)],
        [as_float(spread(4602678819172646912, i, 7919) ^ (i % 2) << 63) for i in range(n)],
        [as_float(spread(4611686018427387904, i, 5281)) for i in range(n)],
    ])


def number(u):
    """`bits_of` of lanes_muscl_turns."""
    h = 1
    for x in u.T.ravel():
        h = ((h << 5 | h >> 59) & MASK) ^ struct.unpack("<Q", struct.pack("<d", x))[0]
    return h


# ---- The formulas of the scalar blocks

def largest(a, b):
    return np.where(a <= b, b, a)


def smallest(a, b):
    return -largest(-a, -b)


def constant(back, fwd, a, b, c):
    return b, b


def minmod(back, fwd, a, b, c):
    x, y = back * (b - a), fwd * (c - b)
    half = (largest(0.0, smallest(x, y)) + smallest(0.0, largest(x, y))) * 0.5
    return b - half, b + half


def unlimited(back, fwd, a, b, c):
    half = (back * (b - a) + fwd * (c - b)) * 0.5 * 0.5
    return b - half, b + half


class Burgers:
    """Flux, largest speed, and the two signals of a state."""

    def __call__(self, u):
        return u * u * 0.5, np.abs(u[0]), u[0], u[0]


class Gas:
    def __init__(self, gamma):
        self.gamma = gamma

    def __call__(self, u):
        r, m, e = u
        v = m / r
        p = (self.gamma - 1.0) * (e - m * m / (2.0 * r))
        c = np.sqrt(self.gamma * p / r)
        return np.stack([m, m * v + p, (e + p) * v]), np.abs(v) + c, v - c, v + c


def rusanov(model, left, right):
    f, a, _, _ = model(left)
    g, b, _, _ = model(right)
    speed = np.where(a < b, b, a)
    return 0.5 * (f + g) - speed * 0.5 * (right - left), speed


def hll(model, left, right):
    f, _, slow_l, fast_l = model(left)
    g, _, slow_r, fast_r = model(right)
    sl = smallest(0.0, smallest(slow_l, slow_r))
    sr = largest(0.0, largest(fast_l, fast_r))
    with np.errstate(divide="ignore", invalid="ignore"):
        middle = (sr * f - sl * g + sl * sr * (right - left)) / (sr - sl)
    return np.where(sl < sr, middle, f), largest(-sl, sr)


class Even:
    """Cells of one width. With dx: `Spaced`; without: `Uniform`."""

    def __init__(self, dx=None):
        self.dx = dx

    def factors(self, n):
        return 1.0, 1.0

    def update(self, u, k, jump):
        return u - k * jump if self.dx is None else u + k * (-jump / self.dx)


class Widths:
    def __init__(self, w):
        self.w = w

    def factors(self, n):
        w, prev, following = self.w, np.roll(self.w, 1), np.roll(self.w, -1)
        return 2.0 * w / (prev + w), 2.0 * w / (w + following)

    def update(self, u, k, jump):
        return u - k / self.w * jump


def faces(space, u):
    """The n + 1 fluxes and the largest speed."""
    flux, model, rec, ring, mesh = space
    first, last = u[:, :1], u[:, -1:]
    line = np.concatenate([last if ring else first, u, first if ring else last], axis=1)
    minus, plus = rec(*mesh.factors(u.shape[1]), line[:, :-2], u, line[:, 2:])
    start = plus[:, -1:] if ring else rec(1.0, 1.0, first, first, first)[1]
    end = minus[:, :1] if ring else rec(1.0, 1.0, last, last, last)[0]
    f, speed = flux(model, np.concatenate([start, plus], axis=1), np.concatenate([minus, end], axis=1))
    return f, max(0.0, speed.max())


def march(space, stages, rule, u):
    """The run to the end time. Gives the state and the number of steps."""
    mesh, t, steps = space[-1], 0.0, 0
    while t < rule.end:
        f, wave = faces(space, u)
        k, t = rule(t, wave)
        v = mesh.update(u, k, f[:, 1:] - f[:, :-1])
        for a, b in stages:
            g = faces(space, v)[0]
            v = a * u + b * mesh.update(v, k, g[:, 1:] - g[:, :-1])
        u, steps = v, steps + 1
    return u, steps


class Fixed:
    def __init__(self, lam, dt, end):
        self.lam, self.dt, self.end = lam, dt, end

    def __call__(self, t, wave):
        return self.lam, t + self.dt


class Cfl:
    """`CflRule` (k is dt / width) or `Adaptive` (k is dt)."""

    def __init__(self, width, cfl, end, scaled):
        self.width, self.cfl, self.end, self.scaled = width, cfl, end, scaled

    def __call__(self, t, wave):
        left, best = self.end - t, self.cfl * self.width / wave
        dt = best if best < left else left
        return dt / self.width if self.scaled else dt, self.end if dt == left else min(t + dt, self.end)


def floats(text, pattern, what):
    found = find(text, pattern, what)
    return [float(x) for x in ((found,) if isinstance(found, str) else found)]


NUMBER = r"([\d.]+)"


def cases(run):
    """The cases of lanes_muscl_run, each a function of the number of cells."""
    air = Gas(*floats(run, rf"Gas \{{ gamma: {NUMBER} \}}", "gamma"))
    small = Fixed(*floats(run, rf"FixedStep \{{ lam: {NUMBER}, dt: {NUMBER}, end: {NUMBER} \}}", "fixed steps"))
    cfl = Cfl(*floats(run, rf"CflRule \{{ dx: {NUMBER}, cfl: {NUMBER}, end: {NUMBER} \}}", "CFL rule"), True)
    number_of, end = floats(run, rf"Adaptive \{{ least: least_width\(&w\), cfl: {NUMBER}, end: {NUMBER} \}}", "adaptive rule")
    dx, = floats(run, rf"let even = Spaced \{{ dx: {NUMBER} \}};", "spaced cells")
    wave = Burgers()

    def on_widths(space, stages, start):
        def go(n):
            w = np.array([as_float(spread(4575657221408423936, i, 5281)) for i in range(n)])
            return march((*space, Widths(w)), stages, Cfl(min(1024.0, w.min()), number_of, end, False), start(n))
        return go

    def on_even(space, mesh, stages, rule, start):
        return lambda n: march((*space, mesh), stages, rule, start(n))

    return {
        "wave_minmod": on_even((rusanov, wave, minmod, True), Even(dx), RK3, small, wave_start),
        "wave_free": on_widths((rusanov, wave, unlimited, True), FE, wave_start),
        "wave_first": on_even((rusanov, wave, constant, False), Even(dx), RK2, small, wave_start),
        "wave_hll": on_widths((hll, wave, minmod, False), RK2, wave_start),
        "gas_minmod": on_even((hll, air, minmod, False), Even(), RK2, cfl, gas_start),
        "gas_first": on_even((hll, air, constant, True), Even(), FE, cfl, gas_start),
        "gas_free": on_even((rusanov, air, unlimited, True), Even(), RK2, cfl, gas_start),
        "gas_widths": on_widths((hll, air, minmod, True), RK3, gas_start),
    }


def timed(name, lib):
    """A case of lanes_muscl_turns: the space, the stages, the start."""
    air = Gas(*set(floats(lib, rf"pub fn gas_muscl.*?Gas \{{ gamma: {NUMBER} \}}", "gamma")))
    return {
        "wave_muscl": ((rusanov, Burgers(), minmod, True, Even()), RK2, wave_start),
        "gas_hll": ((hll, air, constant, True, Even()), FE, gas_start),
        "gas_muscl": ((hll, air, minmod, True, Even()), RK2, gas_start),
    }[name]


def main():
    bad = 0

    def compare(what, got, expected):
        nonlocal bad
        if got != expected:
            bad += 1
            print(f"DIFFERENT {what}: numpy {got}, source {expected}")

    run = (ROOT / "lanes_muscl_run/src/main.rt").read_text("utf-8")
    sizes = [int(x) for x in re.findall(r"\d+", find(run, r"black_box\(\[(.*?)\]\)", "sizes"))]
    all_cases = cases(run)
    if len(re.findall(r"let \w+ = \[\n", run)) != len(all_cases):
        sys.exit("error: not one table for each case")
    for name, case in all_cases.items():
        table = [int(x) for x in re.findall(r"\d+", find(run, rf"let {name} = \[(.*?)\];", name))]
        if len(table) != len(sizes):
            sys.exit(f"error: {name} has {len(table)} numbers for {len(sizes)} sizes")
        steps = set()
        for n, expected in zip(sizes, table):
            state, count = case(n)
            steps.add(count)
            compare(f"lanes_muscl_run {name} n={n}", number(state), expected)
        print(f"lanes_muscl_run {name}: {len(sizes)} sizes, {min(steps)} to {max(steps)} steps")

    lib = (ROOT / "lanes_muscl_turns/src/lib.rt").read_text("utf-8")
    lam, dt = floats(lib, rf"FixedStep \{{ lam: {NUMBER}, dt: {NUMBER}, end \}}", "time steps")
    done = {}
    mains = sorted((ROOT / "lanes_muscl_turns").glob("*/main.rt"))
    if len(mains) != 12:
        sys.exit(f"error: {len(mains)} programs in lanes_muscl_turns")
    for path in mains:
        text = path.read_text("utf-8")
        name = find(text, r"let space = (\w+)\(\);", f"{path}: case")
        n, expected = int(find(text, r"black_box\((\d+)\)", f"{path}: size")), int(find(text, r"== (\d+) \{ 0 \}", f"{path}: number"))
        end = float(find(text, r"&start, ([\d.]+)", f"{path}: end time"))
        key = name, n, end
        if key not in done:
            space, stages, start = timed(name, lib)
            state, steps = march(space, stages, Fixed(lam, dt, end), start(n))
            done[key] = number(state)
            print(f"lanes_muscl_turns {name} n={n}: {steps} steps")
        compare(f"lanes_muscl_turns {path.parent.name}", done[key], expected)
    print(f"lanes_muscl_turns: {len(mains)} programs")
    print("different numbers:", bad)
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
