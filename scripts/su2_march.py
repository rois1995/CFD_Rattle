#!/usr/bin/env python3
"""March the ideal gas on unscaled SU2 triangles and quadrilaterals."""

import argparse
import json
import math
import struct
import subprocess
from fractions import Fraction
from pathlib import Path
from typing import NamedTuple

from su2_gas import BINARY, GAMMA, ROW, check_states, freestream, marked_packet, pressure, sides
from su2_geometry import geometry
from su2_mixed import cross

PAIR = struct.Struct("<2d")


class Step(NamedTuple):
    dt: float
    cfl_upper: float
    residual: tuple


def centroid(points, corners):
    """Area centroid of a convex quad or a triangle padded by its first corner."""
    p, q, r, t = (points[k] for k in corners)
    a, b = cross(p, q, r), cross(p, r, t)
    if a <= 0 or b < 0 or (corners[0] != corners[3] and b == 0):
        raise ValueError("invalid cell determinant")
    return tuple((p[k]+q[k]+r[k]+b/(a+b)*(t[k]-q[k]))/3 for k in (0, 1))


def projections(mesh):
    """Exact least-squares midpoint weights for the stored binary64 vertices."""
    points = [tuple(map(Fraction, p)) for p in mesh.points]
    centers = [centroid(points, mesh.corner[s:s+4]) for s in range(0, len(mesh.corner), 4)]
    for i, center in enumerate(centers):
        arms, samples = [], []
        for s in sides(mesh, i):
            f = mesh.face[s]
            t = mesh.other[f] if mesh.owner[f] == s else mesh.owner[f]
            a = points[mesh.corner[s]]
            b = points[mesh.corner[4*i+(s+1)%4]]
            e = tuple((a[k]+b[k])/2-center[k] for k in (0, 1))
            arms.append(e)
            if t == len(mesh.corner):
                samples.append((2*e[0], 2*e[1]))
            else:
                x, y = centers[t//4]
                samples.append((x-center[0], y-center[1]))
        xx = sum(x*x for x, y in samples)
        xy = sum(x*y for x, y in samples)
        yy = sum(y*y for x, y in samples)
        det = xx*yy - xy*xy
        if det <= 0:
            raise ValueError(f"singular least-squares matrix in cell {i}")
        for u, v in arms:
            a, b = (u*yy-v*xy)/det, (v*xx-u*xy)/det
            row = [a*x+b*y for x, y in samples]
            yield row + [0]*(4-len(row))
        if len(arms) == 3:
            yield [0]*4


def add_projections(data, mesh):
    try:
        for weights in projections(mesh):
            row = tuple(map(float, weights))
            if not all(map(math.isfinite, row)):
                raise ValueError("nonfinite least-squares weight")
            data.extend(ROW.pack(*row))
    except OverflowError as error:
        raise ValueError("least-squares weight exceeds binary64 range") from error


def unpack(data, cells, steps, cfl):
    end = ROW.size*cells
    split = end + PAIR.size*steps
    if len(data) != split + ROW.size*steps:
        raise ValueError("unexpected march output length")
    rows = list(ROW.iter_unpack(data[:end]))
    check_states(rows, GAMMA)
    history = []
    for (dt, peak), norm in zip(PAIR.iter_unpack(data[end:split]), ROW.iter_unpack(data[split:])):
        if not (math.isfinite(dt) and dt > 0 and 0 < peak <= cfl):
            raise ValueError("invalid step or CFL bound")
        if not all(math.isfinite(x) and x >= 0 for x in norm):
            raise ValueError("invalid residual")
        history.append(Step(dt, peak, norm))
    return rows, history


def march(g, states, steps, *, wall, farfield, far, cfl=.4, order=1):
    """Return final conservative states and the diagnostics at the start of each step."""
    if type(order) is not int or order not in (1, 2):
        raise ValueError("expected order 1 or 2")
    if type(steps) is not int or not 1 <= steps <= 1_000_000:
        raise ValueError("expected 1 to 1000000 steps")
    if not 0 < cfl <= .5:
        raise ValueError("expected 0 < CFL <= 0.5")
    data, _, _ = marked_packet(g, states, None, wall, farfield, far)
    data.extend(struct.pack("<Qd", steps, cfl))
    if order == 2:
        add_projections(data, g.mesh)
    result = subprocess.run([BINARY, "rk2" if order == 2 else "march"], input=data, stdout=subprocess.PIPE, check=True)
    return unpack(result.stdout, g.mesh.cells, steps, cfl)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mesh", type=Path)
    parser.add_argument("--wall", action="append", default=[], metavar="TAG")
    parser.add_argument("--farfield", action="append", default=[], metavar="TAG")
    parser.add_argument("--mach", type=float, default=.8)
    parser.add_argument("--aoa", type=float, default=1.25, help="angle of attack in degrees")
    parser.add_argument("--order", type=int, choices=(1, 2), default=1, help="1 for Euler or 2 for MUSCL and SSP-RK2")
    parser.add_argument("--steps", type=int, required=True)
    parser.add_argument("--cfl", type=float, default=.4, help="global CFL ceiling up to 0.5")
    parser.add_argument("--history", action="store_true", help="include every dt, CFL bound and residual in JSON")
    args = parser.parse_args()
    try:
        far = freestream(args.mach, args.aoa)
        with args.mesh.open(encoding="ascii") as source:
            g = geometry(source)
        rows, history = march(g, [far]*g.mesh.cells, args.steps, wall=args.wall, farfield=args.farfield,
                              far=far, cfl=args.cfl, order=args.order)
        dt = [h.dt for h in history]
        report = dict(g.report, wall=args.wall, farfield=args.farfield, gamma=GAMMA, mach=args.mach,
                      aoa_degrees=args.aoa, steps=len(history), time=math.fsum(dt), cfl_target=args.cfl,
                      min_dt=min(dt), max_dt=max(dt), max_cfl_upper=max(h.cfl_upper for h in history),
                      initial_residual=history[0].residual, last_pre_step_residual=history[-1].residual,
                      min_density=min(row[0] for row in rows), min_pressure=min(pressure(row, GAMMA) for row in rows),
                      changed_cells=sum(row != far for row in rows))
        if args.order == 2:
            report["order"] = 2
        if args.history:
            report["history"] = [h._asdict() for h in history]
        print(json.dumps(report, indent=2, allow_nan=False))
    except (ValueError, OSError, subprocess.CalledProcessError) as error:
        parser.error(str(error))


if __name__ == "__main__":
    main()
