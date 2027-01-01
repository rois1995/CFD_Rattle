#!/usr/bin/env python3
"""Exercise one scalar Euler gas step on unscaled SU2 coordinates."""

import argparse
import json
import math
import struct
import subprocess
from fractions import Fraction
from pathlib import Path

from su2_geometry import geometry, roundoff
from su2_mixed import ROW

GAMMA = 1.4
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


def _packet(g, states, dt):
    """Use placeholder ratios only when the native march computes its own steps."""
    mesh = g.mesh
    if len(states) != mesh.cells or len(g.areas) != mesh.cells or len(g.normals) != len(mesh.owner):
        raise ValueError("inconsistent geometry or state counts")
    if dt is not None and not (math.isfinite(dt) and dt > 0):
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
        r = 1. if dt is None else dt / area
        if not 0 < r <= 1024:
            raise ValueError(f"dt/area out of range in cell {i}")
        ratios.append(r)
        data.extend(struct.pack("<2d", area, r))
    for i, state in enumerate(states):
        if len(state) != 4 or not all(map(math.isfinite, state)):
            raise ValueError(f"state {i} needs four finite components")
        data.extend(ROW.pack(*state))
    return data, ratios


def packet(g, states, dt):
    if dt is None:
        raise ValueError("expected a positive finite time step")
    return _packet(g, states, dt)


def sides(mesh, i):
    s = 4 * i
    return range(s, s + (3 if mesh.corner[s] == mesh.corner[s+3] else 4))


def pressure(state, gamma):
    rho, mx, my, e = state
    return (gamma - 1) * (e - (mx*mx + my*my) / (2*rho))


def check_states(states, gamma):
    for i, (rho, mx, my, e) in enumerate(states):
        if not (1/16 <= rho <= 16 and abs(mx) <= 64 and abs(my) <= 64 and 0 <= e <= 1024
                and 1/1024 <= pressure(states[i], gamma) <= 65536):
            raise ValueError(f"invalid gas output in cell {i}")


def check_result(mesh, data, ratios, gamma=2.):
    n = ROW.size * mesh.cells
    count = len(mesh.owner)
    if len(data) != n + 8 * count:
        raise ValueError("unexpected gas output length")
    states = list(ROW.iter_unpack(data[:n]))
    check_states(states, gamma)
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


def freestream(mach, aoa):
    """Nondimensional density and sound speed are both one. The angle is in degrees."""
    if not (math.isfinite(mach) and mach >= 0 and math.isfinite(aoa)):
        raise ValueError("expected finite Mach >= 0 and a finite incidence")
    angle = math.radians(aoa)
    u, v = mach * math.cos(angle), mach * math.sin(angle)
    return 1., u, v, (1/GAMMA)/(GAMMA-1) + .5*(u*u + v*v)


def face_codes(mesh, wall, farfield):
    rules = {}
    for code, tags in ((1, wall), (2, farfield)):
        for tag in tags:
            if tag in rules:
                raise ValueError(f"repeated boundary assignment for {tag!r}")
            rules[tag] = code
    expected = set(mesh.tags.values())
    if rules.keys() != expected:
        raise ValueError(f"missing markers {sorted(expected - rules.keys())}, "
                         f"extra markers {sorted(rules.keys() - expected)}")
    codes = [0]*len(mesh.owner)
    for f, tag in mesh.tags.items():
        codes[f] = rules[tag]
    return codes


def marked_packet(g, states, dt, wall, farfield, far):
    mesh = g.mesh
    codes = face_codes(mesh, wall, farfield)
    if len(far) != 4 or not all(map(math.isfinite, far)):
        raise ValueError("far state needs four finite components")
    data, ratios = _packet(g, states, dt)
    data.extend(ROW.pack(*far))
    data.extend(struct.pack(f"<{len(codes)}Q", *codes))
    return data, ratios, codes


def boundary_step(g, states, dt, *, wall, farfield, far):
    """Return candidate states, rates, maximum CFL and outward owner fluxes for gamma 1.4."""
    if dt is None:
        raise ValueError("expected a positive finite time step")
    mesh = g.mesh
    data, ratios, codes = marked_packet(g, states, dt, wall, farfield, far)
    result = subprocess.run([BINARY, "bcs"], input=data, stdout=subprocess.PIPE, check=True)
    split = ROW.size*mesh.cells + 8*len(codes)
    if len(result.stdout) != split + ROW.size*len(codes):
        raise ValueError("unexpected boundary output length")
    rows, rates, cfl = check_result(mesh, result.stdout[:split], ratios, GAMMA)
    fluxes = list(ROW.iter_unpack(result.stdout[split:]))
    for f, flux in enumerate(fluxes):
        if not all(abs(v) <= 2**60 for v in flux):
            raise ValueError(f"invalid flux on face {f}")
        if codes[f] == 1:
            p = pressure(states[mesh.owner[f]//4], GAMMA)
            x, y, m = direction(*g.normals[f])
            if flux != (0., (p*x)*m, (p*y)*m, 0.):
                raise ValueError(f"invalid wall flux on face {f}")
    return rows, rates, cfl, fluxes


def marked_diagnostic(g, dt, wall, farfield, mach, aoa):
    far = freestream(mach, aoa)
    rows, _, cfl, fluxes = boundary_step(g, [far]*g.mesh.cells, dt, wall=wall, farfield=farfield, far=far)
    wall_tags = set(wall)
    walls = [f for f, tag in g.mesh.tags.items() if tag in wall_tags]
    p0 = pressure(far, GAMMA)
    pressures = [pressure(row, GAMMA) for row in rows]
    return dict(g.report, dt=dt, wall=wall, farfield=farfield, gamma=GAMMA, mach=mach, aoa_degrees=aoa,
                max_cfl=cfl, changed_cells=sum(row != far for row in rows),
                min_density=min(row[0] for row in rows), min_pressure=min(pressures),
                max_pressure_change=max(abs(p-p0) for p in pressures),
                max_wall_mass_flux=max((abs(fluxes[f][0]) for f in walls), default=0.),
                max_wall_energy_flux=max((abs(fluxes[f][3]) for f in walls), default=0.))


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
    parser.add_argument("--all-outflow", action="store_true",
                        help="copy the owner state outside every boundary, including any profile")
    parser.add_argument("--wall", action="append", default=[], metavar="TAG", help="impermeable slip wall")
    parser.add_argument("--farfield", action="append", default=[], metavar="TAG", help="prescribed exterior state")
    parser.add_argument("--mach", type=float, help="free-stream Mach number (default 0.8)")
    parser.add_argument("--aoa", type=float, help="free-stream angle in degrees (default 1.25)")
    parser.add_argument("--dt", type=float, default=2**-20)
    args = parser.parse_args()
    if args.all_outflow:
        if args.wall or args.farfield or args.mach is not None or args.aoa is not None:
            parser.error("--all-outflow cannot be combined with marker or free-stream options")
    elif not (args.wall or args.farfield):
        parser.error("assign each marker with --wall or --farfield, or select --all-outflow")
    try:
        with args.mesh.open(encoding="ascii") as source:
            g = geometry(source)
        if args.all_outflow:
            report = diagnostic(g, args.dt, all_outflow=True)
        else:
            report = marked_diagnostic(g, args.dt, args.wall, args.farfield,
                                       .8 if args.mach is None else args.mach,
                                       1.25 if args.aoa is None else args.aoa)
        print(json.dumps(report, indent=2))
    except (ValueError, OSError, subprocess.CalledProcessError) as error:
        parser.error(str(error))


if __name__ == "__main__":
    main()
