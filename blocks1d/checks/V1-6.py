#!/usr/bin/env python3
"""V1-6: the whole programs with lanes, computed again outside Rattle with numpy.

Reads tables, time rules, steps and expected numbers from the Rattle sources of lanes_whole_burgers, lanes_whole_square,
lanes_whole_gas and lanes_whole_turns, and the tables of the case E1-6 from euler. The formulas are those of V1-5.py.
Exits with 1 if one number is different. From the repo root: python3 -I blocks1d/checks/V1-6.py
"""
import importlib.util
import re
import sys
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parent.parent
sys.dont_write_bytecode = True  # the import of V1-5.py must leave no file in the repository
spec = importlib.util.spec_from_file_location("formulas", ROOT / "checks/V1-5.py")
v5 = importlib.util.module_from_spec(spec)
spec.loader.exec_module(v5)
NUMBER = v5.NUMBER
bad = 0


def compare(what, got, expected):
    global bad
    if got != expected:
        bad += 1
        print(f"DIFFERENT {what}: numpy {got}, source {expected}")


def read(name):
    return (ROOT / name).read_text("utf-8")


def table(text, name):
    size, body = v5.find(text, rf"pub fn {name}\(\) -> \[f64; (\d+)\][^{{]*(?:\{{ result[^}}]*\}}\s*)?\{{\s*\[(.*?)\]\s*\}}", name)
    xs = np.array([float(x) for x in body.split(",") if x.strip()])
    if len(xs) != int(size):
        sys.exit(f"error: {name} has {len(xs)} numbers")
    return xs


def same(what, u, expected):
    compare(what, v5.number(u), v5.number(np.atleast_2d(expected)))


def main():
    wave, ends = v5.Burgers(), {}

    text = read("lanes_whole_burgers/src/main.rt")
    calls = re.findall(rf"case_ok::<(\d+), \d+, (\w+)>\(\s*\w+ \{{\}}, {NUMBER}, {NUMBER}, {NUMBER}, (\d+), {NUMBER}, &(\w+)\(\), &(\w+)\(\)", text)
    names = ["minmod_27", "free_27", "fixed_200", "time_200"]
    if len(calls) != len(names):
        sys.exit("error: lanes_whole_burgers does not have 4 cases")
    for name, (n, rec, dx, dt, stop, steps, time, first, last) in zip(names, calls):
        limit = {"Minmod": v5.minmod, "Unlimited": v5.unlimited}[rec]
        rule = v5.Fixed(float(dt), float(dt), float(stop))
        u, k = v5.march((v5.rusanov, wave, limit, True, v5.Even(float(dx))), v5.RK3, rule, table(text, first)[None, :])
        t = 0.0
        for _ in range(k):
            t += float(dt)
        same(f"lanes_whole_burgers {name}", u, table(text, last))
        compare(f"{name} cells, steps, time", (u.shape[1], k, t), (int(n), int(steps), float(time)))
        ends[name] = u, k

    text = read("lanes_whole_square/src/main.rt")
    w = table(text, "widths")
    cfl, end = v5.floats(text, rf"cfl: {NUMBER}, end: {NUMBER} \}}", "rule of the square wave")
    u, k = v5.march((v5.rusanov, wave, v5.unlimited, True, v5.Widths(w)), v5.FE, v5.Cfl(w.min(), cfl, end, False), table(text, "initial")[None, :])
    same("lanes_whole_square", u, table(text, "last"))
    compare("square_100 steps", k, int(v5.find(text, r"done\.steps != (\d+)", "steps of the square wave")))
    ends["square_100"] = u, k

    text = read("lanes_whole_gas/src/main.rt")
    air = v5.Gas(*v5.floats(text, rf"Gas \{{ gamma: {NUMBER} \}}", "gamma"))
    half, *cells = v5.find(text, r"if i < (\d+) \{ \[(.*?)\] \} else \{ \[(.*?)\] \}", "start of the tube")
    left, right = ([float(x) for x in c.split(",")] for c in cells)
    rule = v5.Cfl(*v5.floats(text, rf"CflRule \{{ dx: {NUMBER}, cfl: {NUMBER}, end: {NUMBER} \}}", "rule of the tube"), True)
    u, k = v5.march((v5.hll, air, v5.minmod, False, v5.Even()), v5.RK2, rule, np.array([left] * int(half) + [right] * (50 - int(half))).T)
    compare("tube_50 steps", k, int(v5.find(text, r"done\.steps != (\d+)", "steps of the tube")))
    h = v5.number(u)
    for x in (v5.struct.unpack("<Q", v5.struct.pack("<d", rule.end))[0], k):
        h = ((h << 5 | h >> 59) & v5.MASK) ^ x
    compare("lanes_whole_gas", h, int(v5.find(text, r"number\(&end\.u\) != (\d+)", "number of the tube")))
    ends["tube_50"] = u, k

    text = read("euler/src/lib.rt")
    start, last = (np.stack([table(text, f"{kind}_{c}") for c in "rme"]) for kind in ("initial", "reference"))
    u, k = v5.march((v5.rusanov, v5.Gas(2.0), v5.constant, True, v5.Even()), v5.FE, v5.Cfl(0.0125, 0.4, 0.125, True), start)
    same("the case E1-6", u, last)
    compare("euler_80 steps", k, int(v5.find(read("lanes_euler/src/main.rt"), r"end\.steps == (\d+)", "steps of lanes_euler")))
    ends["euler_80"] = u, k

    if sys.argv[1:] == ["--show"]:
        print({name: (v5.number(u), k) for name, (u, k) in ends.items()})
        return bad
    lib = read("lanes_whole_turns/src/lib.rt")
    for new, folder, old in (("initial_27", "burgers", "initial_27"), ("initial_200", "burgers", "initial_200"),
                             ("widths", "square", "widths"), ("initial_square", "square", "initial")):
        same(f"lanes_whole_turns {new}", table(lib, new)[None, :], table(read(f"lanes_whole_{folder}/src/main.rt"), old))
    mains = sorted((ROOT / "lanes_whole_turns").glob("*/main.rt"))
    for path in mains:
        name, expected = v5.find(path.read_text("utf-8"), r"if (\w+)\(.*?\) == (\d+) \{ 0 \}", f"{path}: number")
        name = name.removesuffix("_core")
        compare(f"lanes_whole_turns {path.parent.name}", v5.number(ends[name][0]), int(expected))
        compare(f"{name}: steps in lanes_whole_turns", ends[name][1], int(v5.find(
            lib, rf"pub fn {name}<.*?start, (\d+), count", f"steps of {name}")))
    if len(mains) != 22:
        sys.exit(f"error: {len(mains)} programs in lanes_whole_turns")
    for name, (u, k) in ends.items():
        print(f"{name}: cells {u.shape[1]}, steps {k}, number {v5.number(u)}")
    print(f"lanes_whole_turns: {len(mains)} programs")
    print("different numbers:", bad)
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
