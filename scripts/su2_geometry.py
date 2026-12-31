#!/usr/bin/env python3
"""Check an SU2 zone in its original units. See docs/GEOMETRY_2G.md."""

import argparse
import json
import math
import struct
import subprocess
from collections import Counter
from dataclasses import dataclass
from fractions import Fraction
from pathlib import Path

from su2_mixed import Mesh, cross, read_zone

BINARY = Path(__file__).resolve().parents[1] / "bazel-bin/blocks/programs/geometry/blocks_geometry"
ROW = struct.Struct("<9d")
UNIT_ROUNDOFF = Fraction(1, 1 << 53)
HALF_MIN_SUBNORMAL = Fraction(1, 1 << 1075)


def roundoff(z):
    return UNIT_ROUNDOFF * abs(z) + HALF_MIN_SUBNORMAL


def product(x, y):
    """Round each difference and propagate its error as in Error.prod_bound."""
    a, b = Fraction(float(x)), Fraction(float(y))
    return a * b, abs(a) * roundoff(y) + abs(y) * roundoff(x) + roundoff(a * b)


def determinant(p, q, r):
    a, ea = product(q[0] - p[0], r[1] - p[1])
    b, eb = product(r[0] - p[0], q[1] - p[1])
    z = Fraction(float(a)) - Fraction(float(b))
    return Fraction(float(z)), ea + eb + roundoff(z)


def area_bound(p, q, r, t):
    d, ed = determinant(p, q, r)
    g, eg = determinant(p, r, t)
    return (ed + eg + roundoff(d + g)) / 2 + roundoff(Fraction(float(d + g)) / 2)


def area(p, q, r, t):
    return (cross(p, q, r) + cross(p, r, t)) / 2


def packet(mesh):
    data = bytearray(struct.pack("<Q", mesh.cells))
    for k in range(0, len(mesh.corner), 4):
        corners = mesh.corner[k:k+4]
        n = 3 if corners[0] == corners[3] else 4
        p, q, r, t = (mesh.points[j] for j in corners)
        d, g = cross(p, q, r), cross(p, r, t)
        if d <= 0 or (n == 4 and g <= 0) or (d + g) / 2 <= 0:
            raise ValueError(f"cell {k//4} has a nonpositive rounded determinant or area")
        data.extend(struct.pack("<Q", n))
        for j in corners[:n]:
            data.extend(struct.pack("<2d", *mesh.points[j]))
    return data


@dataclass
class Geometry:
    mesh: Mesh
    areas: list
    normals: list
    report: dict


def check_normals(i, vertices, row):
    residual = [Fraction(0), Fraction(0)]
    bounds = [Fraction(0), Fraction(0)]
    for j, a in enumerate(vertices):
        b = vertices[(j + 1) % 4]
        for k, exact in enumerate((b[1] - a[1], a[0] - b[0])):
            value = row[1 + 2*j + k]
            bound = roundoff(exact)
            if value != float(exact) or abs(Fraction(value) - exact) > bound:
                raise ValueError(f"cell {i} side {j} has an invalid normal")
            residual[k] += Fraction(value)
            bounds[k] += bound
    if any(abs(x) > limit for x, limit in zip(residual, bounds)):
        raise ValueError(f"cell {i} exceeds the closure bound")
    return max(map(abs, residual))


def geometry(source):
    mesh, raw, stored = read_zone(source)
    result = subprocess.run([BINARY, "run"], input=packet(mesh), stdout=subprocess.PIPE, check=True)
    if len(result.stdout) != ROW.size * mesh.cells:
        raise ValueError("unexpected geometry output length")
    areas = []
    normals = [None] * len(mesh.owner)
    conversion = error = closure = relative_bound = Fraction(0)
    open_cells = triangles = 0
    for i, row in enumerate(ROW.iter_unpack(result.stdout)):
        if not all(map(math.isfinite, row)):
            raise ValueError(f"cell {i} has nonfinite output")
        corners = mesh.corner[4*i:4*i+4]
        triangle = corners[0] == corners[3]
        triangles += triangle
        vertices = [stored[j] for j in corners]
        exact = area(*vertices)
        bound = area_bound(*vertices)
        computed = Fraction(row[0])
        if row[0] != area(*(mesh.points[j] for j in corners)) or abs(computed - exact) > bound:
            raise ValueError(f"cell {i} has an invalid area")
        if computed <= bound:
            raise ValueError(f"cell {i} area too small to certify its sign")
        areas.append(row[0])
        conversion = max(conversion, abs(exact - area(*(raw[j] for j in corners))))
        error = max(error, abs(computed - exact))
        relative_bound = max(relative_bound, bound / computed)
        defect = check_normals(i, vertices, row)
        closure = max(closure, defect)
        open_cells += defect != 0
        for j in range(3 if triangle else 4):
            side = 4*i + j
            face = mesh.face[side]
            x, y = row[1 + 2*j:3 + 2*j]
            # read_zone assigns ownership to the first occurrence in this traversal.
            if mesh.owner[face] == side:
                normals[face] = (x, y)
            elif normals[face] != (-x, -y):
                raise ValueError(f"face {face} has incompatible normals")
    report = dict(points=len(mesh.points), cells=mesh.cells, triangles=triangles, quads=mesh.cells - triangles,
                  faces=len(normals), boundary_edges=dict(Counter(mesh.tags.values())),
                  min_area=min(areas), max_area=max(areas), max_area_conversion_error=float(conversion),
                  max_area_roundoff=float(error), max_bound_over_area=float(relative_bound),
                  nonzero_closures=open_cells, max_closure_component=float(closure))
    return Geometry(mesh, areas, normals, report)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mesh", type=Path)
    args = parser.parse_args()
    try:
        with args.mesh.open(encoding="ascii") as source:
            print(json.dumps(geometry(source).report, indent=2))
    except (ValueError, OSError, subprocess.CalledProcessError) as error:
        parser.error(str(error))


if __name__ == "__main__":
    main()
