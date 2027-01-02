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


class Sample(NamedTuple):
    residual: tuple
    fx: float
    fy: float
    cl: float | None
    cd: float | None
# The second argument of the program. The first one is its default.
FLUXES = ("rusanov", "hll")


def normalization(far, chord, has_wall):
    if not (math.isfinite(chord) and chord > 0):
        raise ValueError("expected a positive finite chord")
    check_states([far], GAMMA)
    rho, mx, my, _ = far
    if not has_wall or (mx == 0 and my == 0):
        return None
    u, v = mx/rho, my/rho
    speed = math.hypot(u, v)
    scale = .5*rho*(speed*speed)*chord
    if not 0 < scale < math.inf:
        raise ValueError("invalid dynamic pressure or force scale")
    return u/speed, v/speed, scale


def sample(norm, fx, fy, reference):
    if not (math.isfinite(fx) and math.isfinite(fy)):
        raise ValueError("invalid pressure force")
    if reference is None:
        return Sample(norm, fx, fy, None, None)
    x, y, scale = reference
    cl, cd = (fy*x-fx*y)/scale, (fx*x+fy*y)/scale
    if not (math.isfinite(cl) and math.isfinite(cd)):
        raise ValueError("invalid force coefficient")
    return Sample(norm, fx, fy, cl, cd)


def check_criteria(count, window, residual_tol, force_tol):
    if type(window) is not int or not 2 <= window <= count:
        raise ValueError("expected 2 <= window <= steps + 1")
    if not (0 < residual_tol < 1 and 0 < force_tol < math.inf):
        raise ValueError("expected 0 < residual tolerance < 1 and a positive finite force tolerance")


def convergence(samples, window, residual_tol, force_tol):
    """Test the trailing window through the final state, using exact comparisons of stored values."""
    check_criteria(len(samples), window, residual_tol, force_tol)
    tail = samples[-window:]
    if any(s.cl is None or s.cd is None for s in tail):
        raise ValueError("convergence requires wall faces and nonzero free-stream velocity")
    initial = max(samples[0].residual)
    peak = max(max(s.residual) for s in tail)
    residual_ok = Fraction(peak) <= Fraction(residual_tol)*Fraction(initial)

    def span(values):
        return Fraction(max(values))-Fraction(min(values))

    lift, drag = span([s.cl for s in tail]), span([s.cd for s in tail])
    force_ok = max(lift, drag) <= Fraction(force_tol)
    return dict(window=window, residual_tol=residual_tol, force_tol=force_tol,
                initial_max=initial, window_max=peak, cl_range=float(lift), cd_range=float(drag),
                residual_ok=residual_ok, force_ok=force_ok, converged=residual_ok and force_ok)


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


def unpack(data, cells, steps, cfl, *, characteristic=False, reference=None, guard=False):
    end = ROW.size*cells
    record = ROW if characteristic else PAIR
    split = end + record.size*steps
    marks = split + (PAIR.size if characteristic else 0)
    offset = marks + (8*(steps+1) if guard else 0)
    if len(data) != offset + ROW.size*(steps+int(characteristic)):
        raise ValueError("unexpected march output length")
    rows = list(ROW.iter_unpack(data[:end]))
    check_states(rows, GAMMA)
    history, samples = [], []
    norms = ROW.iter_unpack(data[offset:])
    for dt, peak, *force in record.iter_unpack(data[end:split]):
        if not (math.isfinite(dt) and dt > 0 and 0 < peak <= cfl):
            raise ValueError("invalid step or CFL bound")
        norm = next(norms)
        history.append(Step(dt, peak, norm))
        if characteristic:
            samples.append(sample(norm, *force, reference))
    if characteristic:
        samples.append(sample(next(norms), *PAIR.unpack_from(data, split), reference))
    if any(not (0 <= x < math.inf) for s in (samples or history) for x in s.residual):
        raise ValueError("invalid residual")
    if guard:
        counts = struct.unpack_from(f"<{steps+1}d", data, marks)
        if any(not (0 <= n <= 2*cells and n == int(n)) for n in counts) or counts[-1] > cells:
            raise ValueError("invalid count of guarded cells")
        return rows, history, samples, [int(n) for n in counts]
    if characteristic:
        return rows, history, samples
    return rows, history


def march(g, states, steps, *, wall, farfield, far, cfl=.4, order=1, characteristic=False, chord=1.,
          local=False, guard=False, smooth=False, flux="rusanov"):
    """Return states and step history. Characteristic runs also return samples through the endpoint.

    With local=True each cell has its own increment. The states have no common time and each dt is the least of its step.
    With guard=True a cell with a bad side state uses its average on all its sides for that stage. The reply then also has
    the number of such cells for each step (both stages) and for the endpoint.
    With smooth=True the smooth limiter takes the place of that of Barth and Jespersen.
    flux is one of FLUXES."""
    if flux not in FLUXES:
        raise ValueError(f"expected a flux of {FLUXES}")
    if guard and not (characteristic and order == 2):
        raise ValueError("the guard requires order 2 and the characteristic far field")
    if smooth and not (characteristic and order == 2):
        raise ValueError("the smooth limiter requires order 2 and the characteristic far field")
    if local and not characteristic:
        raise ValueError("local time steps require the characteristic far field")
    if type(order) is not int or order not in (1, 2):
        raise ValueError("expected order 1 or 2")
    if type(steps) is not int or not 1 <= steps <= 1_000_000:
        raise ValueError("expected 1 to 1000000 steps")
    if not 0 < cfl <= .5:
        raise ValueError("expected 0 < CFL <= 0.5")
    data, _, codes = marked_packet(g, states, None, wall, farfield, far)
    reference = normalization(far, chord, 1 in codes) if characteristic else None
    data.extend(struct.pack("<Qd", steps, cfl))
    if order == 2:
        add_projections(data, g.mesh)
    mode = ("char", "rk2-char") if characteristic else ("march", "rk2")
    name = mode[order-1] + ("-local" if local else "") + ("-smooth" if smooth else "") + ("-guard" if guard else "")
    ceiling = .5 if local and order == 2 else cfl
    result = subprocess.run([BINARY, name] + ([flux] if flux != FLUXES[0] else []), input=data, stdout=subprocess.PIPE, check=True)
    return unpack(result.stdout, g.mesh.cells, steps, ceiling, characteristic=characteristic, reference=reference, guard=guard)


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
    parser.add_argument("--characteristic", action="store_true", help="use normal characteristics and report forces")
    parser.add_argument("--local-time", action="store_true", help="use one increment per cell, for steady flow only")
    parser.add_argument("--guard", action="store_true", help="use the average in a cell with a bad reconstructed state")
    parser.add_argument("--chord", type=float, help="reference chord in mesh units (default 1)")
    parser.add_argument("--window", type=int, help="trailing sample count including the endpoint")
    parser.add_argument("--residual-tol", type=float, help="fraction of the initial maximum residual")
    parser.add_argument("--force-tol", type=float, help="maximum range of each force coefficient")
    parser.add_argument("--smooth", action="store_true", help="use the smooth limiter, so that the residual can fall in steady flow")
    parser.add_argument("--flux", choices=FLUXES, default=FLUXES[0], help="the flux between two cells")
    args = parser.parse_args()
    criteria = (args.window, args.residual_tol, args.force_tol)
    monitor = any(x is not None for x in criteria)
    if not args.characteristic and (monitor or args.chord is not None or args.local_time):
        parser.error("chord, convergence and local time options require --characteristic")
    if args.smooth and not (args.characteristic and args.order == 2):
        parser.error("--smooth requires --characteristic and --order 2")
    if args.guard and not (args.characteristic and args.order == 2):
        parser.error("--guard requires --characteristic and --order 2")
    if monitor and None in criteria:
        parser.error("set --window, --residual-tol and --force-tol together")
    chord = 1. if args.chord is None else args.chord
    try:
        far = freestream(args.mach, args.aoa)
        if monitor:
            check_criteria(args.steps+1, *criteria)
            if not args.wall or args.mach == 0:
                raise ValueError("convergence requires wall faces and nonzero free-stream velocity")
        with args.mesh.open(encoding="ascii") as source:
            g = geometry(source)
        rows, history, *extra = march(g, [far]*g.mesh.cells, args.steps, wall=args.wall, farfield=args.farfield,
                                      far=far, cfl=args.cfl, order=args.order,
                                      characteristic=args.characteristic, chord=chord, local=args.local_time, guard=args.guard, smooth=args.smooth, flux=args.flux)
        dt = [h.dt for h in history]
        report = dict(g.report, wall=args.wall, farfield=args.farfield, gamma=GAMMA, mach=args.mach,
                      aoa_degrees=args.aoa, steps=len(history), time=math.fsum(dt), cfl_target=args.cfl,
                      min_dt=min(dt), max_dt=max(dt), max_cfl_upper=max(h.cfl_upper for h in history),
                      initial_residual=history[0].residual, last_pre_step_residual=history[-1].residual,
                      min_density=min(row[0] for row in rows), min_pressure=min(pressure(row, GAMMA) for row in rows),
                      changed_cells=sum(row != far for row in rows))
        if args.local_time:
            report.update(local_time=True, time=None)
        if args.guard:
            counts = extra[1]
            report["guard"] = dict(cells=sum(counts[:-1]), steps=sum(n > 0 for n in counts[:-1]), final=counts[-1])
        if args.order == 2:
            report["order"] = 2
        if args.smooth:
            report["smooth"] = True
        if args.flux != FLUXES[0]:
            report["flux"] = args.flux
        if args.history:
            report["history"] = [h._asdict() for h in history]
        if args.characteristic:
            samples = extra[0]
            report.update(characteristic=True, chord=chord, initial=samples[0]._asdict(), final=samples[-1]._asdict())
            if monitor:
                report["convergence"] = convergence(samples, *criteria)
            if args.history:
                for h, s in zip(report["history"], samples):
                    h.update(s._asdict())
                if args.guard:
                    for h, n in zip(report["history"], counts):
                        h["guarded_cells"] = n
        print(json.dumps(report, indent=2, allow_nan=False))
    except (ValueError, OverflowError, OSError, subprocess.CalledProcessError) as error:
        parser.error(str(error))


if __name__ == "__main__":
    main()
