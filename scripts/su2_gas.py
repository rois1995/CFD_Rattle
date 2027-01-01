#!/usr/bin/env python3
"""Exercise one scalar Euler gas step in the original SU2 units, treating all markers as outflow."""

import argparse
import json
import math
import struct
import subprocess
from fractions import Fraction
from pathlib import Path

from su2_geometry import geometry, roundoff
from su2_mixed import ROW

BINARY = Path(__file__).resolve().parents[1] / "bazel-bin/blocks/programs/physical_gas/blocks_physical_gas"


def direction(x, y):
    """Factor a normal into an exactly recoverable direction and a power of two."""
    size = max(abs(x), abs(y))
    if not (math.isfinite(x) and math.isfinite(y) and 0 < size <= 1024):
        raise ValueError("invalid or oversized normal")
    m = 1.0
    while m < size:
        m *= 2
    a, b = x / m, y / m
    if a * m != x or b * m != y:
        raise ValueError("lossy normal factorisation")
    return a, b, m


def packet(g, states, dt):
    mesh = g.mesh
    if len(states) != mesh.cells or len(g.areas) != mesh.cells or len(g.normals) != len(mesh.owner):
        raise ValueError("inconsistent geometry or state counts")
    if not (math.isfinite(dt) and dt > 0):
        raise ValueError("expected a positive finite time step")
    data = bytearray(struct.pack("<3Q", len(mesh.points), mesh.cells, len(mesh.owner)))
    for column in zip(*mesh.points):
        data.extend(struct.pack(f"<{len(column)}d", *column))
    for values in (mesh.corner, mesh.face, mesh.owner, mesh.other):
        data.extend(struct.pack(f"<{len(values)}Q", *values))
    for normal in g.normals:
        data.extend(struct.pack("<3d", *direction(*normal)))
    ratios = []
    for i, area in enumerate(g.areas):
        if not (area > 0 and math.isfinite(area)):
            raise ValueError(f"invalid area in cell {i}")
        r = dt / area
        if not 0 < r <= 1024:
            raise ValueError(f"dt/area out of range in cell {i}")
        ratios.append(r)
        data.extend(struct.pack("<2d", area, r))
    for i, state in enumerate(states):
        if len(state) != 4 or not all(map(math.isfinite, state)):
            raise ValueError(f"state {i} needs four finite components")
        data.extend(ROW.pack(*state))
    return data, ratios


def sides(mesh, i):
    s = 4 * i
    return range(s, s + (3 if mesh.corner[s] == mesh.corner[s+3] else 4))


def check_result(mesh, data, ratios):
    n = ROW.size * mesh.cells
    count = len(mesh.owner)
    if len(data) != n + 8 * count:
        raise ValueError("unexpected gas output length")
    states = list(ROW.iter_unpack(data[:n]))
    for i, (rho, mx, my, e) in enumerate(states):
        if not (1/16 <= rho <= 16 and abs(mx) <= 64 and abs(my) <= 64 and 0 <= e <= 1024
                and 1/1024 <= e - (mx*mx + my*my) / (2*rho) <= 65536):
            raise ValueError(f"invalid gas output in cell {i}")
    rates = struct.unpack_from(f"<{count}d", data, n)
    if not all(0 <= speed <= 2**52 for speed in rates):
        raise ValueError("invalid wave speed")
    exact = list(map(Fraction, rates))
    maximum = Fraction(0)
    for i, r in enumerate(ratios):
        cfl = Fraction(r) * sum(exact[mesh.face[s]] for s in sides(mesh, i))
        if 2 * cfl > 1:
            raise ValueError(f"CFL exceeds 1/2 in cell {i}")
        maximum = max(maximum, cfl)
    return states, rates, float(maximum)


def step(g, states, dt, *, all_outflow):
    """Use a Geometry returned by geometry() and return states, rates and maximum CFL."""
    if all_outflow is not True:
        raise ValueError("all boundary markers must be explicitly assigned outflow")
    data, ratios = packet(g, states, dt)
    result = subprocess.run([BINARY, "run"], input=data, stdout=subprocess.PIPE, check=True)
    return check_result(g.mesh, result.stdout, ratios)


def closure_effect(g, dt, state):
    """Geometry-only update from the exact constant-state Cartesian fluxes, gamma = 2."""
    rho, mx, my, e = map(Fraction, state)
    p = e - (mx*mx + my*my) / (2*rho)
    fx = mx, mx*mx/rho + p, my*mx/rho, (e+p)*mx/rho
    fy = my, mx*my/rho, my*my/rho + p, (e+p)*my/rho
    mesh = g.mesh
    vertices = [tuple(map(Fraction, point)) for point in mesh.points]
    effect = limit = Fraction(0)
    for i, area in enumerate(g.areas):
        r = Fraction(dt / area)
        dx = dy = ex = ey = Fraction(0)
        for s in sides(mesh, i):
            f = mesh.face[s]
            a, b = g.normals[f]
            sign = 1 if mesh.owner[f] == s else -1
            dx += sign * Fraction(a)
            dy += sign * Fraction(b)
            x, y = vertices[mesh.corner[s]]
            u, v = vertices[mesh.corner[4*i + (s+1) % 4]]
            ex += roundoff(v-y)
            ey += roundoff(x-u)
        for x, y in zip(fx, fy):
            change = r * abs(x*dx + y*dy)
            bound = r * (abs(x)*ex + abs(y)*ey)
            if change > bound:
                raise ValueError(f"closure contribution exceeds bound in cell {i}")
            effect = max(effect, change)
            limit = max(limit, bound)
    return float(effect), float(limit)


def initial(rho):
    # Constant velocity (1/4, -1/8) and pressure 2.
    return rho, rho/4, -rho/8, 2 + 5*rho/128


def diagnostic(g, dt, *, all_outflow):
    steady = [initial(1.)] * g.mesh.cells
    varying = [initial(1. + (i % 2)/4) for i in range(g.mesh.cells)]
    u, _, uniform_cfl = step(g, steady, dt, all_outflow=all_outflow)
    v, _, varying_cfl = step(g, varying, dt, all_outflow=all_outflow)
    effect, bound = closure_effect(g, dt, steady[0])
    return dict(g.report, dt=dt, boundaries="all outflow", uniform_cfl=uniform_cfl,
                max_closure_update=effect, max_closure_update_bound=bound,
                max_uniform_drift=max(abs(x-y) for row in u for x, y in zip(row, steady[0])),
                varying_cfl=varying_cfl, changed_cells=sum(a != b for a, b in zip(v, varying)),
                max_density_change=max(abs(a[0]-b[0]) for a, b in zip(v, varying)))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mesh", type=Path)
    parser.add_argument("--all-outflow", action="store_true", required=True,
                        help="copy the owner state outside every boundary, including any profile")
    parser.add_argument("--dt", type=float, default=2**-20)
    args = parser.parse_args()
    try:
        with args.mesh.open(encoding="ascii") as source:
            g = geometry(source)
        print(json.dumps(diagnostic(g, args.dt, all_outflow=args.all_outflow), indent=2))
    except (ValueError, OSError, subprocess.CalledProcessError) as error:
        parser.error(str(error))


if __name__ == "__main__":
    main()
