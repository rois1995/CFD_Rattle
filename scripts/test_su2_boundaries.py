"""Run with python3 -B scripts/test_su2_boundaries.py after building blocks_geometry and blocks_physical_gas."""

import json
import math
import struct
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from su2_gas import BINARY, boundary_step, check_result, face_codes, freestream, packet
from su2_geometry import geometry
from test_su2_gas import DT, VARYING, ZONE, encoded
from test_su2_geometry import triangle

FAR = (1.2, 1.6, -.2, 3.8)
BC = dict(wall=["profile"], farfield=["outside"], far=FAR)


def physical(state, x, y):
    rho, mx, my, e = state
    p = (1.4-1)*(e - (mx*mx + my*my)/(2*rho))
    mass = mx*x + my*y
    v = mass/rho
    length = max(math.sqrt(x*x+y*y), .4*(abs(x)+abs(y)+max(abs(x), abs(y))))
    return (mass, mx*v+p*x, my*v+p*y, (e+p)*v), abs(v)+math.sqrt(1.4*p/rho)*length, p


def reference(g, states, dt, wall, far):
    """Derive each directed edge from its vertices, scatter both signs and sum in slot order."""
    mesh = g.mesh
    fluxes, rates, slots = [], [], {}
    for f, (s, t) in enumerate(zip(mesh.owner, mesh.other)):
        a = mesh.points[mesh.corner[s]]
        b = mesh.points[mesh.corner[4*(s//4)+(s+1)%4]]
        x, y = b[1]-a[1], a[0]-b[0]
        m = 1 << (math.ceil(max(abs(x), abs(y))) - 1).bit_length()
        x, y = x/m, y/m
        left = states[s//4]
        fl, speed, p = physical(left, x, y)
        if mesh.tags.get(f) in wall:
            flux = (0., (p*x)*m, (p*y)*m, 0.)
        else:
            right = far if f in mesh.tags else states[t//4]
            fr, sr, _ = physical(right, x, y)
            speed = max(speed, sr)
            flux = tuple(m*(.5*(l+r) - (.5*speed)*(v-u)) for l, r, u, v in zip(fl, fr, left, right))
        fluxes.append(flux)
        rates.append(speed*m)
        slots[s] = flux
        if f not in mesh.tags:
            slots[t] = tuple(-z for z in flux)
    output = []
    for i, state in enumerate(states):
        total = [0.]*4
        for s in range(4*i, 4*i+4):
            if s in slots:
                total = [u+v for u, v in zip(total, slots[s])]
        output.append(tuple(u-(dt/g.areas[i])*v for u, v in zip(state, total)))
    return encoded(output, rates) + encoded(fluxes, [])


class Boundaries(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.g = geometry(ZONE.splitlines())
        cls.single = geometry(triangle("0 0", "3 0", "0 4").splitlines())

    def test_bits(self):
        for wall, farfield in [(["profile"], ["outside"]), (["outside"], ["profile"]),
                               ([], ["profile", "outside"]), (["profile", "outside"], [])]:
            rows, rates, cfl, fluxes = boundary_step(self.g, VARYING, DT, wall=wall, farfield=farfield, far=FAR)
            self.assertEqual(encoded(rows, rates) + encoded(fluxes, []), reference(self.g, VARYING, DT, wall, FAR))
            self.assertTrue(0 < cfl <= .5)
            self.assertNotEqual(rows, VARYING)

    def test_oblique_wall(self):
        g = self.single
        state = [(1., 1., -1., 3.)]
        args = dict(wall=["edge"], farfield=[])
        result = boundary_step(g, state, DT, far=FAR, **args)
        self.assertEqual(result, boundary_step(g, state, DT, far=(1., 3., 1., 50.), **args))
        p = (1.4-1)*2
        self.assertEqual(result[3], [(0., 0., -3*p, 0.), (0., 4*p, 3*p, 0.), (0., -4*p, 0., 0.)])
        self.assertEqual(result[0], state)

    def test_stationary_and_cfl(self):
        far = freestream(0., 45.)
        state = [far]
        for wall, farfield in [(["edge"], []), ([], ["edge"])]:
            args = dict(wall=wall, farfield=farfield, far=far)
            rows, _, _, _ = boundary_step(self.single, state, DT, **args)
            self.assertEqual(rows, state)
            with self.assertRaisesRegex(ValueError, "CFL"):
                boundary_step(self.single, state, .3, **args)

    def test_markers_and_far(self):
        for wall, farfield in [([], []), (["profile"], []), (["profile"], ["outside", "extra"]),
                               (["profile", "profile"], ["outside"]), (["profile"], ["outside", "profile"])]:
            with self.assertRaises(ValueError):
                face_codes(self.g.mesh, wall, farfield)
        for far in [(), (1., 0., math.nan, 2.)]:
            with self.assertRaisesRegex(ValueError, "far state"):
                boundary_step(self.single, [FAR], DT, wall=["edge"], farfield=[], far=far)
        for mach, angle in [(-1., 0.), (math.nan, 0.), (0., math.inf)]:
            with self.assertRaises(ValueError):
                freestream(mach, angle)

    def test_packet(self):
        data, _ = packet(self.g, VARYING, DT)
        codes = [0, 0, 2, 2, 1, 1, 2, 2]
        buf = data + struct.pack("<4d8Q", *FAR, *codes)
        good = subprocess.run([BINARY, "bcs"], input=buf, capture_output=True, check=True)
        self.assertEqual(good.stdout, reference(self.g, VARYING, DT, BC["wall"], FAR))

        def run(b, *args):
            result = subprocess.run([BINARY, "bcs", *args], input=b, capture_output=True)
            self.assertEqual((result.returncode, result.stdout), (2, b""))
        run(buf, "extra")
        run(buf[:-1])
        run(buf+b"x")
        run(data)
        for i, code in [(0, 1), (1, 2), (2, 0), (4, 3), (7, 2**64-1)]:
            bad = codes.copy()
            bad[i] = code
            run(data+struct.pack("<4d8Q", *FAR, *bad))
        for far in [(0., 0., 0., 1.), (1., 2., 0., 1.), (1., 0., 0., math.inf), (1., 0., 0., .002)]:
            run(data+struct.pack("<4d8Q", *far, 0, 0, *([1]*6)))

    def test_bad_output(self):
        data = reference(self.g, VARYING, DT, BC["wall"], FAR)
        with patch("su2_gas.subprocess.run") as run:
            run.return_value.stdout = data[:-1]
            with self.assertRaisesRegex(ValueError, "length"):
                boundary_step(self.g, VARYING, DT, **BC)
            for f, k, v in [(0, 0, math.nan), (2, 3, 2.**61), (4, 0, .1), (4, 1, .1), (5, 3, .1)]:
                bad = bytearray(data)
                struct.pack_into("<d", bad, 32*(f-8)+8*k, v)
                run.return_value.stdout = bad
                with self.assertRaisesRegex(ValueError, "flux"):
                    boundary_step(self.g, VARYING, DT, **BC)
        with self.assertRaisesRegex(ValueError, "gas output"):
            check_result(self.single.mesh, encoded([(1., 0., 0., .002)], [1.]*3), [DT], 1.4)

    def test_cli(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "mixed.su2"
            path.write_text(ZONE, encoding="ascii")
            cmd = [sys.executable, "-B", str(Path(__file__).with_name("su2_gas.py")), str(path),
                   "--wall", "profile", "--farfield", "outside"]
            report = json.loads(subprocess.run(cmd, check=True, capture_output=True).stdout)
            self.assertEqual((report["gamma"], report["mach"], report["aoa_degrees"]), (1.4, .8, 1.25))
            self.assertEqual((report["max_wall_mass_flux"], report["max_wall_energy_flux"]), (0., 0.))
            self.assertGreater(report["changed_cells"], 0)
            zero = cmd[:4] + ["--wall", "outside", "--wall", "profile", "--mach", "0", "--aoa", "-3"]
            closed = json.loads(subprocess.run(zero, check=True, capture_output=True).stdout)
            self.assertEqual((closed["mach"], closed["aoa_degrees"], closed["farfield"]), (0., -3., []))
            self.assertEqual(closed["max_pressure_change"], 0.)
            for opts in [["--all-outflow"], ["--wall", "outside"], ["--mach", "100"], ["--aoa", "nan"]]:
                result = subprocess.run(cmd + opts, capture_output=True)
                self.assertEqual((result.returncode, result.stdout), (2, b""))


if __name__ == "__main__":
    unittest.main()
