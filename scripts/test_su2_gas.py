"""Run with python3 -B scripts/test_su2_gas.py after building blocks_geometry and blocks_physical_gas."""

import json
import math
import struct
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

from su2_gas import BINARY, check_result, closure_effect, direction, initial, packet, step
from su2_geometry import geometry
from test_su2_geometry import MIXED, triangle

ZONE = MIXED.replace("2200", "8.9").replace("-.2000000001", "-.2001")
DT = 2**-20
UNIFORM = [initial(1.)] * 3
VARYING = [(1., -.4, .2, 1.7), (1.3, .01, -.6, 2.), (1.1, -.25, -.1, 2.4)]


def physical(state, x, y):
    rho, mx, my, energy = state
    pressure = energy - (mx*mx + my*my)/(2*rho)
    mass = mx*x + my*y
    velocity = mass / rho
    flux = mass, mx*velocity + pressure*x, my*velocity + pressure*y, (energy+pressure)*velocity
    length = max(math.sqrt(x*x+y*y), .4*(abs(x)+abs(y)+max(abs(x), abs(y))))
    return flux, abs(velocity) + math.sqrt(2*pressure/rho)*length


def reference(mesh, states, dt):
    """Derive measures and directions from vertices. Scatter faces in local side order."""
    cells = []
    uses = {}
    for i in range(mesh.cells):
        corners = mesh.corner[4*i:4*i+4]
        if corners[0] == corners[-1]:
            corners.pop()
        cells.append(corners)
        for j, a in enumerate(corners):
            b = corners[(j+1) % len(corners)]
            uses[a, b] = i
    fluxes, rates = {}, []
    for (a, b), owner in uses.items():
        if (b, a) in fluxes:
            continue
        p, q = mesh.points[a], mesh.points[b]
        x, y = q[1]-p[1], p[0]-q[0]
        m = 1 << (math.ceil(max(abs(x), abs(y))) - 1).bit_length()
        left, right = states[owner], states[uses.get((b, a), owner)]
        fl, sl = physical(left, x/m, y/m)
        fr, sr = physical(right, x/m, y/m)
        s = max(sl, sr)
        rates.append(m*s)
        fluxes[a, b] = [m*(.5*(f+g) - (.5*s)*(r-l)) for f, g, l, r in zip(fl, fr, left, right)]
    output = []
    for i, corners in enumerate(cells):
        p = mesh.points[corners[0]]
        twice = 0.
        for j in range(1, len(corners)-1):
            q, r = mesh.points[corners[j]], mesh.points[corners[j+1]]
            twice += (q[0]-p[0])*(r[1]-p[1]) - (q[1]-p[1])*(r[0]-p[0])
        total = [0.]*4
        for j, a in enumerate(corners):
            b = corners[(j+1) % len(corners)]
            if (a, b) in fluxes:
                total = [v+f for v, f in zip(total, fluxes[a, b])]
            else:
                total = [v-f for v, f in zip(total, fluxes[b, a])]
        output.append(tuple(u-(dt/(.5*twice))*v for u, v in zip(states[i], total)))
    return output, tuple(rates)


def encoded(rows, rates):
    return b"".join(struct.pack("<4d", *row) for row in rows) + struct.pack(f"<{len(rates)}d", *rates)


class Gas(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.g = geometry(ZONE.splitlines())

    def test_bits(self):
        g = self.g
        self.assertEqual((g.report["triangles"], g.report["quads"]), (2, 1))
        self.assertGreater(g.report["nonzero_closures"], 0)
        self.assertLess(min(g.areas), 1/1024)
        self.assertEqual(direction(*g.normals[0]), (0., -3.7/4, 4.))
        for states in (UNIFORM, VARYING):
            rows, rates, cfl = step(g, states, DT, all_outflow=True)
            self.assertEqual(encoded(rows, rates), encoded(*reference(g.mesh, states, DT)))
            self.assertTrue(0 < cfl <= .5)
        self.assertTrue(all(a != b for a, b in zip(rows, VARYING)))
        effect, bound = closure_effect(g, DT, UNIFORM[0])
        self.assertTrue(0 < effect <= bound)

    def test_original_file_cli(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "mixed.su2"
            path.write_text(ZONE, encoding="ascii")
            cmd = [sys.executable, "-B", str(Path(__file__).with_name("su2_gas.py")), str(path)]
            self.assertEqual(subprocess.run(cmd, capture_output=True).returncode, 2)
            result = subprocess.run(cmd + ["--all-outflow"], capture_output=True, check=True)
            report = json.loads(result.stdout)
            self.assertEqual(report["boundary_edges"], {"outside": 4, "profile": 2})
            self.assertEqual(report["boundaries"], "all outflow")
            self.assertGreater(report["changed_cells"], 0)
            self.assertLessEqual(report["max_closure_update"], report["max_closure_update_bound"])

    def test_limits(self):
        tiny = math.ulp(0.)
        self.assertEqual(direction(-1024., 1.), (-1., 1/1024, 1024.))
        self.assertEqual(direction(tiny, 1.), (tiny, 1., 1.))
        with self.assertRaisesRegex(ValueError, "lossy"):
            direction(tiny, 2.)
        with self.assertRaisesRegex(ValueError, "oversized"):
            packet(geometry(MIXED.splitlines()), UNIFORM, DT)
        with self.assertRaisesRegex(ValueError, "explicitly"):
            step(self.g, UNIFORM, DT, all_outflow=False)
        for dt in (0., -1., math.inf, math.nan):
            with self.assertRaisesRegex(ValueError, "time step"):
                packet(self.g, UNIFORM, dt)
        for dt in (tiny, 1.):
            with self.assertRaisesRegex(ValueError, "dt/area"):
                packet(self.g, UNIFORM, dt)
        with self.assertRaisesRegex(ValueError, "counts"):
            packet(self.g, UNIFORM[:2], DT)
        with self.assertRaisesRegex(ValueError, "state 0"):
            packet(self.g, [(math.nan, 0., 0., 1.)] * 3, DT)

    def test_cfl(self):
        g = geometry(triangle("0 0", "1 0", "0 1").splitlines())
        with self.assertRaisesRegex(ValueError, "CFL"):
            step(g, UNIFORM[:1], .1, all_outflow=True)
        # Exact rate sum just above the limit, even though its rounded sum is 1/2.
        self.assertEqual(check_result(g.mesh, encoded(UNIFORM[:1], [.25, .25, 0.]), [1.])[2], .5)
        with self.assertRaisesRegex(ValueError, "CFL"):
            check_result(g.mesh, encoded(UNIFORM[:1], [.25, .25, 2**-56]), [1.])

    def test_corrupt_output(self):
        mesh = self.g.mesh
        rates = [1.]*len(mesh.owner)
        for msg, data in (("length", b""), ("wave speed", encoded(UNIFORM, [math.inf]*len(rates))),
                          ("wave speed", encoded(UNIFORM, [-1.]*len(rates))),
                          ("gas output", encoded([(1., 0., 0., -1.)]*3, rates)),
                          ("gas output", encoded([(1., math.nan, 0., 2.)]*3, rates))):
            with self.assertRaisesRegex(ValueError, msg):
                check_result(mesh, data, [DT]*3)

    def test_point_cap(self):
        # Pad both coordinate columns with unused points. The rest of the valid packet stays intact.
        data, _ = packet(self.g, VARYING, DT)
        expected = encoded(*reference(self.g.mesh, VARYING, DT))
        start = 24
        middle = start + 8*len(self.g.mesh.points)
        end = middle + 8*len(self.g.mesh.points)
        for count, code in ((262144, 0), (262145, 2)):
            pad = bytes(8*(count - len(self.g.mesh.points)))
            buf = struct.pack("<Q", count) + data[8:middle] + pad + data[middle:end] + pad + data[end:]
            with self.subTest(count=count):
                result = subprocess.run([BINARY, "run"], input=buf, capture_output=True)
                self.assertEqual((result.returncode, result.stdout), (code, expected if code == 0 else b""))

    def test_packet(self):
        g = self.g
        data, _ = packet(g, VARYING, DT)
        def run(buf, *args):
            result = subprocess.run([BINARY, *args], input=buf, capture_output=True)
            self.assertEqual((result.returncode, result.stdout), (2, b""))
        run(data, "bad")
        run(data, "run", "extra")
        run(data[:-1], "run")
        run(data+b"x", "run")
        n, c, f = 6, 3, 8
        self.assertEqual(struct.unpack_from("<3Q", data), (n, c, f))
        self.assertEqual(struct.unpack_from("<6d", data, 24), tuple(x for x, _ in g.mesh.points))
        corner = 3 + 2*n
        face = corner + 4*c
        owner = face + 4*c
        other = owner + f
        normal = other + f
        volume = normal + 3*f
        state = volume + 2*c
        self.assertEqual(struct.unpack_from("<2d", data, volume*8), (g.areas[0], DT/g.areas[0]))
        # Count-only corruptions also give inconsistent lengths. test_point_cap isolates the point limit.
        for i, value in [(0, 0), (1, 262145), (2, 13), (3, math.inf), (3, 2.**65), (corner, n),
                         (corner+7, 5), (face, f), (owner, 12), (other, 0), (other, 13),
                         (normal, math.nan), (normal, 1.01), (normal+1, 0.), (normal+2, .5),
                         (normal+2, 3.), (normal+2, 2048.), (volume, 0.), (volume+1, 0.),
                         (volume+1, 1025.), (state, -1.), (state+3, -1.), (state+3, math.inf)]:
            with self.subTest(word=i, value=value):
                bad = data.copy()
                struct.pack_into("<Q" if isinstance(value, int) else "<d", bad, 8*i, value)
                run(bad, "run")

    def test_candidate_state_guard(self):
        # The input is admissible. A large prepared step would drive one density negative.
        states = [(1., 0., 0., 2.), (16., 0., 0., 2.), (1., 0., 0., 2.)]
        dt = .001
        self.assertLess(reference(self.g.mesh, states, dt)[0][1][0], 0)
        data, _ = packet(self.g, states, dt)
        result = subprocess.run([BINARY, "run"], input=data, capture_output=True)
        self.assertEqual((result.returncode, result.stdout), (2, b""))


if __name__ == "__main__":
    unittest.main()
