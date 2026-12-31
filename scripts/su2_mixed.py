#!/usr/bin/env python3
"""Convert a single SU2 zone and run one mixed gas step. See docs/PHASE2E_REPORT.md."""

from __future__ import annotations

import argparse
import math
import re
import struct
import subprocess
import sys
from dataclasses import dataclass
from fractions import Fraction
from pathlib import Path

BINARY = Path(__file__).resolve().parents[1] / "bazel-bin/blocks/programs/mixed_gas/blocks_mixed_gas"
LIMIT = 1 << 18
UNIT = 1 << 20
WALL_X, WALL_Y = 1 << 42, (1 << 42) + 1
ROW = struct.Struct("<4d")


def integer(text):
    if not re.fullmatch(r"[0-9]{1,12}", text):
        raise ValueError(f"invalid index or count {text!r}")
    return int(text)


def decimal(text):
    # Bound the exponent before converting to an exact fraction.
    if len(text) > 64 or not re.fullmatch(r"[+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)(?:[eE][+-]?[0-9]{1,3})?", text):
        raise ValueError(f"invalid decimal {text!r}")
    return Fraction(text)


def lines(source):
    for line in source:
        if len(line) > 4096 or not line.isascii():
            raise ValueError("expected short ASCII lines")
        data = line.partition("%")[0].strip()
        if data:
            yield data


def cross(a, b, c):
    return (b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1])


def turns(points, cell):
    for j in range(len(cell)):
        yield cross(points[cell[j - 2]], points[cell[j - 1]], points[cell[j]])


def oriented(raw, points, cell, i):
    if len(set(cell)) != len(cell) or max(cell) >= len(points):
        raise ValueError(f"cell {i} has invalid vertices")
    if all(t < 0 for t in turns(raw, cell)):
        cell = [cell[0], *reversed(cell[1:])]
    if not all(t > 0 for t in turns(raw, cell)) or not all(t > 0 for t in turns(points, cell)):
        raise ValueError(f"cell {i} must stay strictly convex and retain its orientation after rounding")
    return cell


def check_lattice(points, cell, i):
    # Only the p-r diagonal is used in the two determinants.
    for j in range(len(cell)):
        a, b = points[cell[j - 1]], points[cell[j]]
        if max(abs(x - y) for x, y in zip(a, b)) > UNIT:
            raise ValueError(f"cell {i} has an oversized edge component, reduce scale")
    if len(cell) == 4 and max(abs(x - y) for x, y in zip(points[cell[0]], points[cell[2]])) > UNIT:
        raise ValueError(f"cell {i} has an oversized diagonal component, reduce scale")
    twice = sum(cross(points[cell[0]], points[cell[j]], points[cell[j + 1]]) for j in range(1, len(cell) - 1))
    if not UNIT ** 2 // 512 <= twice <= 2048 * UNIT ** 2:
        raise ValueError(f"cell {i} has area outside [1/1024, 1024], check scale")


@dataclass
class Mesh:
    origin: tuple | None
    scale: Fraction | None
    points: list
    corner: list
    face: list
    owner: list
    other: list
    tags: dict

    @property
    def cells(self):
        return len(self.corner) // 4

    def packet(self, states):
        """Little-endian u64 counts, six index arrays, then one binary64 gas row per cell."""
        if self.scale is None:
            raise ValueError("the gas solver requires a lattice mesh")
        if len(states) != self.cells:
            raise ValueError("expected one state per cell")
        data = bytearray(struct.pack("<3Q", len(self.points), self.cells, len(self.owner)))
        for values in (*zip(*self.points), self.corner, self.face, self.owner, self.other):
            data.extend(struct.pack(f"<{len(values)}Q", *values))
        for i, state in enumerate(states):
            if len(state) != 4 or not all(math.isfinite(x) for x in state):
                raise ValueError(f"state {i} needs four finite components")
            data.extend(ROW.pack(*state))
        return data


def convert(source, assignments, scale="1"):
    scale = decimal(scale)
    if scale <= 0:
        raise ValueError("scale must be positive")
    rules = {}
    for value in assignments:
        tag, _, rule = value.rpartition("=")
        if not tag or tag in rules or rule not in ("outflow", "wall"):
            raise ValueError(f"invalid or repeated assignment {value!r}")
        rules[tag] = rule
    return read_zone(source, (rules, scale))[0]


def read_zone(source, gas=None):
    """Return a mesh and the original rational coordinates. With no gas rules keep binary64 points."""
    rules, scale = gas if gas is not None else (None, None)
    data = lines(source)

    def field(name):
        key, sep, value = next(data, "").partition("=")
        if not sep or key.strip() != name or not value.strip():
            raise ValueError(f"expected {name}")
        return value.strip()

    def count(name, maximum):
        n = integer(field(name))
        if not 1 <= n <= maximum:
            raise ValueError(f"{name} must be in [1, {maximum}]")
        return n

    def row(words, size, i):
        if len(words) == size + 1 and integer(words[-1]) == i:
            return words[:-1]
        if len(words) != size:
            raise ValueError(f"wrong length or row index at row {i}")
        return words

    if integer(field("NDIME")) != 2:
        raise ValueError("only NDIME=2 is supported")
    cells = []
    for i in range(count("NELEM", LIMIT)):
        words = next(data, "").split()
        if not words or words[0] not in ("5", "9"):
            raise ValueError(f"cell {i} must have type 5 or 9")
        cells.append(list(map(integer, row(words[1:], 3 if words[0] == "5" else 4, i))))
    raw, points = [], []
    for i in range(count("NPOIN", LIMIT)):
        words = row(next(data, "").split(), 2, i)
        raw.append(tuple(map(decimal, words)))
        if scale is None:
            point = tuple(map(float, words))
            if not all(abs(x) <= 1 << 64 for x in point):
                raise ValueError(f"point {i} outside Float64 geometry range")
            points.append(point)
    origin = None
    if scale is None:
        stored = [tuple(map(Fraction, p)) for p in points]
    else:
        origin = tuple(map(min, zip(*raw)))
        points = [tuple(round((x - base) * scale * UNIT) for x, base in zip(p, origin)) for p in raw]
        if any(max(p) > 1 << 40 for p in points):
            raise ValueError("mesh exceeds the coordinate range")
        stored = points
    if len(set(points)) != len(points):
        raise ValueError("duplicate or collapsed vertices")
    m = 4 * len(cells)
    mesh = Mesh(origin, scale, points, [], [m] * m, [], [], {})
    edges = {}
    seen = set()
    for i, vertices in enumerate(cells):
        cell = oriented(raw, stored, vertices, i)
        if scale is not None:
            check_lattice(points, cell, i)
        key = frozenset(cell)
        if key in seen:
            raise ValueError(f"duplicate cell {i}")
        seen.add(key)
        mesh.corner.extend(cell if len(cell) == 4 else [*cell, cell[0]])
        for j, a in enumerate(cell):
            s = 4 * i + j
            b = cell[(j + 1) % len(cell)]
            if (a, b) in edges:
                raise ValueError(f"same direction or nonmanifold edge {a} {b}")
            if (b, a) in edges:
                f = edges[b, a]
                mesh.other[f] = s
            else:
                f = len(mesh.owner)
                mesh.owner.append(s)
                mesh.other.append(m)
            mesh.face[s] = f
            edges[a, b] = f

    tags = set()
    for _ in range(count("NMARK", m)):
        tag = field("MARKER_TAG")
        if tag in tags or (rules is not None and tag not in rules):
            raise ValueError(f"unassigned or repeated marker {tag!r}")
        tags.add(tag)
        rule = rules.pop(tag) if rules is not None else None
        for _ in range(count("MARKER_ELEMS", m)):
            words = next(data, "").split()
            if len(words) != 3 or words[0] != "3":
                raise ValueError("expected a type 3 marker edge")
            a, b = map(integer, words[1:])
            f = edges.get((a, b), edges.get((b, a)))
            if f is None or mesh.other[f] < m or f in mesh.tags:
                raise ValueError(f"unknown, interior or duplicate marker edge {a} {b}")
            mesh.tags[f] = tag
            if rule == "wall":
                if raw[a][0] == raw[b][0] and points[a][0] == points[b][0]:
                    mesh.other[f] = WALL_X
                elif raw[a][1] == raw[b][1] and points[a][1] == points[b][1]:
                    mesh.other[f] = WALL_Y
                else:
                    raise ValueError(f"wall {tag!r} has an oblique edge")
    if rules or any(t >= m and f not in mesh.tags for f, t in enumerate(mesh.other)):
        raise ValueError("unused assignment or missing boundary marker")
    if next(data, None) is not None:
        raise ValueError("extra SU2 data")
    return mesh, raw, stored


def execute(mesh, states, mode="run"):
    result = subprocess.run([BINARY, mode], input=mesh.packet(states), stdout=subprocess.PIPE, check=True)
    expected = mesh.cells if mode == "run" else 2 * len(mesh.owner)
    if len(result.stdout) != ROW.size * expected:
        raise ValueError("unexpected solver output length")
    return list(ROW.iter_unpack(result.stdout))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mesh", type=Path)
    parser.add_argument("--scale", default="1", help="positive coordinate multiplier before rounding")
    parser.add_argument("--bc", action="append", required=True, metavar="TAG=outflow|wall")
    parser.add_argument("--states", type=Path, help="rho mx my E per input cell, default 1 0 0 2")
    args = parser.parse_args()
    try:
        with args.mesh.open(encoding="ascii") as source:
            mesh = convert(source, args.bc, args.scale)
        print(f"cells={mesh.cells} faces={len(mesh.owner)} origin={mesh.origin[0]},{mesh.origin[1]} "
              f"scale={mesh.scale} lattice=2^-20 gamma=2 dt=1/65536", file=sys.stderr)
        states = [(1., 0., 0., 2.)] * mesh.cells
        if args.states:
            states = []
            with args.states.open(encoding="ascii") as source:
                for line in lines(source):
                    if len(states) == mesh.cells:
                        raise ValueError("too many initial states")
                    states.append(tuple(map(float, line.split())))
        for state in execute(mesh, states):
            print(*state)
    except (ValueError, OSError, subprocess.CalledProcessError) as error:
        parser.error(str(error))


if __name__ == "__main__":
    main()
