#!/usr/bin/env python3
"""March the ideal gas on unscaled SU2 triangles and quadrilaterals."""

import argparse
import json
import math
import struct
import subprocess
from pathlib import Path
from typing import NamedTuple

from su2_gas import BINARY, GAMMA, ROW, check_states, freestream, marked_packet, pressure
from su2_geometry import geometry

PAIR = struct.Struct("<2d")


class Step(NamedTuple):
    dt: float
    cfl_upper: float
    residual: tuple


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


def march(g, states, steps, *, wall, farfield, far, cfl=.4):
    """Return final conservative states and the diagnostics at the start of each step."""
    if type(steps) is not int or not 1 <= steps <= 1_000_000:
        raise ValueError("expected 1 to 1000000 steps")
    if not 0 < cfl <= .5:
        raise ValueError("expected 0 < CFL <= 0.5")
    data, _, _ = marked_packet(g, states, None, wall, farfield, far)
    data.extend(struct.pack("<Qd", steps, cfl))
    result = subprocess.run([BINARY, "march"], input=data, stdout=subprocess.PIPE, check=True)
    return unpack(result.stdout, g.mesh.cells, steps, cfl)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mesh", type=Path)
    parser.add_argument("--wall", action="append", default=[], metavar="TAG")
    parser.add_argument("--farfield", action="append", default=[], metavar="TAG")
    parser.add_argument("--mach", type=float, default=.8)
    parser.add_argument("--aoa", type=float, default=1.25, help="angle of attack in degrees")
    parser.add_argument("--steps", type=int, required=True)
    parser.add_argument("--cfl", type=float, default=.4, help="global CFL ceiling up to 0.5")
    parser.add_argument("--history", action="store_true", help="include every dt, CFL bound and residual in JSON")
    args = parser.parse_args()
    try:
        far = freestream(args.mach, args.aoa)
        with args.mesh.open(encoding="ascii") as source:
            g = geometry(source)
        rows, history = march(g, [far]*g.mesh.cells, args.steps, wall=args.wall, farfield=args.farfield,
                              far=far, cfl=args.cfl)
        dt = [h.dt for h in history]
        report = dict(g.report, wall=args.wall, farfield=args.farfield, gamma=GAMMA, mach=args.mach,
                      aoa_degrees=args.aoa, steps=len(history), time=math.fsum(dt), cfl_target=args.cfl,
                      min_dt=min(dt), max_dt=max(dt), max_cfl_upper=max(h.cfl_upper for h in history),
                      initial_residual=history[0].residual, last_pre_step_residual=history[-1].residual,
                      min_density=min(row[0] for row in rows), min_pressure=min(pressure(row, GAMMA) for row in rows),
                      changed_cells=sum(row != far for row in rows))
        if args.history:
            report["history"] = [h._asdict() for h in history]
        print(json.dumps(report, indent=2, allow_nan=False))
    except (ValueError, OSError, subprocess.CalledProcessError) as error:
        parser.error(str(error))


if __name__ == "__main__":
    main()
