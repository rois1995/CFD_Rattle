"""Independent scalar checks of the physical MUSCL stages and the published rk2 binary."""
import json
import math
import struct
import subprocess
import sys
import tempfile
import unittest
from dataclasses import replace
from fractions import Fraction
from pathlib import Path
from unittest.mock import patch

from su2_gas import BINARY, ROW, check_states, freestream, marked_packet, pressure, sides
from su2_geometry import geometry
from su2_march import add_projections, march, projections, unpack
from test_su2_boundaries import BC, FAR, physical
from test_su2_gas import VARYING, ZONE, encoded
from test_su2_geometry import triangle
from test_su2_march import diagnostics


def coefficients(mesh):
    """Use shoelace centroids and pairwise determinants instead of forming the normal matrix."""
    points = [tuple(map(Fraction, p)) for p in mesh.points]

    def det(p, q):
        return p[0]*q[1]-p[1]*q[0]

    def edges(i):
        points_i = [points[mesh.corner[s]] for s in sides(mesh, i)]
        return list(zip(points_i, points_i[1:]+points_i[:1]))

    centers = []
    for i in range(mesh.cells):
        pairs = edges(i)
        den = 3*sum(det(a, b) for a, b in pairs)
        centers.append(tuple(sum((a[k]+b[k])*det(a, b) for a, b in pairs)/den for k in (0, 1)))
    rows = []
    for i, c in enumerate(centers):
        arms, d = [], []
        for s, (a, b) in zip(sides(mesh, i), edges(i)):
            f = mesh.face[s]
            t = mesh.owner[f] if mesh.other[f] == s else mesh.other[f]
            arm = tuple((a[k]+b[k])/2-c[k] for k in (0, 1))
            arms.append(arm)
            d.append(tuple(2*arm[k] if f in mesh.tags else centers[t//4][k]-c[k] for k in (0, 1)))
        den = sum(det(p, q)**2 for j, p in enumerate(d) for q in d[j+1:])
        for arm in arms:
            row = [sum(det(arm, v)*det(u, v) for v in d)/den for u in d]
            rows.append(row+[0]*(4-len(row)))
        if len(arms) == 3:
            rows.append([0]*4)
    return rows


def traces(mesh, w, states, wall, far):
    slots = {}
    factors = []
    for i, u in enumerate(states):
        active = sides(mesh, i)
        samples = []
        for s in active:
            f = mesh.face[s]
            if f in mesh.tags:
                samples.append(u if mesh.tags[f] in wall else far)
            else:
                t = mesh.other[f] if mesh.owner[f] == s else mesh.owner[f]
                samples.append(states[t//4])
            slots[s] = []
        for v, column in zip(u, zip(*samples)):
            d = [x-v for x in column]
            low, high = min([0.]+d), max([0.]+d)
            alpha = 1.
            slopes = []
            for s in active:
                z = 0.
                for k, x in enumerate(d):
                    z += w[s][k]*x
                slopes.append(z)
                if z > high:
                    alpha = min(alpha, high/z)
                elif z < low:
                    alpha = min(alpha, low/z)
            factors.append(alpha)
            for s, z in zip(active, slopes):
                slots[s].append(v+alpha*z)
    return slots, factors


def faces(g, slots, wall, far):
    fluxes, rates = [], []
    m = g.mesh
    for f, (s, t) in enumerate(zip(m.owner, m.other)):
        a, b = g.normals[f]
        weight = 1 << (math.ceil(max(abs(a), abs(b)))-1).bit_length()
        x, y = a/weight, b/weight
        left = slots[s]
        fl, speed, p = physical(left, x, y)
        if m.tags.get(f) in wall:
            flux = (0., p*x*weight, p*y*weight, 0.)
        else:
            right = far if f in m.tags else slots[t]
            fr, sr, _ = physical(right, x, y)
            speed = max(speed, sr)
            flux = tuple(weight*(.5*(l+r)-(.5*speed)*(v-u)) for l, r, u, v in zip(fl, fr, left, right))
        rates.append(speed*weight)
        fluxes.append(flux)
    return rates, fluxes


def update(g, states, fluxes, dt):
    result = []
    m = g.mesh
    for i, row in enumerate(states):
        sums = [0.]*4
        for s in sides(m, i):
            f = m.face[s]
            sign = 1 if s == m.owner[f] else -1
            sums = [x+sign*y for x, y in zip(sums, fluxes[f])]
        result.append(tuple(v-(dt/g.areas[i])*z for v, z in zip(row, sums)))
    return result


def bound(g, rates, dt):
    peak = 0.
    for i, area in enumerate(g.areas):
        u, exact = 0., Fraction(0)
        for s in sides(g.mesh, i):
            v = rates[g.mesh.face[s]]
            u = math.nextafter(u+v, math.inf)
            exact += Fraction(v)
        estimate = math.nextafter(dt/area*u, math.inf)
        if Fraction(dt/area)*exact > estimate:
            raise AssertionError("CFL underestimated")
        peak = max(peak, estimate)
    return peak


def reference(g, states, steps, target, wall, far):
    w = [list(map(float, r)) for r in coefficients(g.mesh)]
    history = []
    retries = 0
    for _ in range(steps):
        slots, _ = traces(g.mesh, w, states, wall, far)
        rates, fluxes = faces(g, slots, wall, far)
        limit, _, norm = diagnostics(g, rates, fluxes, target)
        for dt in (limit, limit/2):
            a = update(g, states, fluxes, dt)
            second, _ = traces(g.mesh, w, a, wall, far)
            rates2, fluxes2 = faces(g, second, wall, far)
            peak = max(bound(g, rates, dt), bound(g, rates2, dt))
            if peak <= target:
                break
            retries += 1
        else:
            raise ValueError("retry failed")
        b = update(g, a, fluxes2, dt)
        states = [tuple(.5*x+.5*y for x, y in zip(u, v)) for u, v in zip(states, b)]
        history.append((dt, peak, norm))
    return states, history, retries


def square(n):
    """Unit square with n by n quads, tagged on the outer perimeter."""
    stride = n+1
    lines = ["NDIME=2", f"NELEM={n*n}"]
    for j in range(n):
        for i in range(n):
            p = stride*j+i
            lines.append(f"9 {p} {p+1} {p+1+stride} {p+stride}")
    lines.append(f"NPOIN={stride**2}")
    lines.extend(f"{i/n} {j/n}" for j in range(stride) for i in range(stride))
    lines.extend(["NMARK=1", "MARKER_TAG=outer", f"MARKER_ELEMS={4*n}"])
    for i in range(n):
        for p, d in ((i, 1), (stride*n+i, 1), (stride*i, stride), (stride*i+n, stride)):
            lines.append(f"3 {p} {p+d}")
    return lines


def packed(rows, history):
    return encoded(rows, [v for dt, cfl, _ in history for v in (dt, cfl)]) + encoded([h[2] for h in history], [])


class Muscl(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.g = geometry(ZONE.splitlines())
        cls.w = [list(map(float, r)) for r in coefficients(cls.g.mesh)]

    def test_geometry(self):
        mesh = self.g.mesh
        expected = coefficients(mesh)
        self.assertEqual(list(projections(mesh)), expected)
        buf = bytearray()
        add_projections(buf, mesh)
        self.assertEqual(buf, encoded(self.w, []))
        # Central cell of a dyadic 4 x 4 grid, field 2x - 3y + 1 in side order.
        grid = geometry(square(4)).mesh
        rows = list(projections(grid))[20:24]
        d = [Fraction(k, 4) for k in (3, 2, -3, -2)]
        for row, value in zip(rows, d):
            self.assertEqual(sum(a*b for a, b in zip(row, d)), value/2)
            self.assertEqual(sum(float(a)*float(b) for a, b in zip(row, d)), float(value/2))

    def test_bad_geometry(self):
        mesh = geometry(triangle("0 0", "1 0", "0 1").splitlines()).mesh
        with self.assertRaisesRegex(ValueError, "determinant"):
            list(projections(replace(mesh, points=[(0., 0.)]*3)))
        with self.assertRaisesRegex(ValueError, "singular"):
            list(projections(replace(mesh, other=list(mesh.owner))))
        for bad in (math.inf, Fraction(2**1024)):
            with patch("su2_march.projections", return_value=[[bad, 0, 0, 0]]):
                with self.assertRaisesRegex(ValueError, "weight"):
                    add_projections(bytearray(), mesh)

    def test_inadmissible_face(self):
        states = [(1., 0., 0., .01), (1., 0., 0., .01), (1., 1., 0., .51)]
        far = (1., -1., 0., .51)
        check_states(states+[far], 1.4)
        slots, _ = traces(self.g.mesh, self.w, states, ["profile"], far)
        self.assertLess(pressure(slots[0], 1.4), 0.)
        with self.assertRaises(subprocess.CalledProcessError) as error:
            march(self.g, states, 1, order=2, wall=["profile"], farfield=["outside"], far=far)
        self.assertEqual((error.exception.returncode, error.exception.stdout), (2, b""))

    def test_bits_and_limiter(self):
        slots, factors = traces(self.g.mesh, self.w, VARYING, BC["wall"], FAR)
        self.assertTrue(any(0 < f < 1 for f in factors))
        self.assertNotEqual(slots[8], list(VARYING[2]))
        for target in (.5, .2):
            rows, history, _ = reference(self.g, VARYING, 6, target, BC["wall"], FAR)
            actual = march(self.g, VARYING, 6, order=2, cfl=target, **BC)
            self.assertEqual(packed(*actual), packed(rows, history))
            self.assertNotEqual(actual[0], march(self.g, VARYING, 6, cfl=target, **BC)[0])

    def test_retry_and_fourth_wall(self):
        states = [(1., 0., 0., e) for e in (2., 1., 3.)]
        far = states[1]
        wall = ["outside"]
        slots, _ = traces(self.g.mesh, self.w, states, wall, far)
        rates, fluxes = faces(self.g, slots, wall, far)
        self.assertEqual(self.g.mesh.tags[self.g.mesh.face[3]], "outside")
        self.assertNotEqual(slots[3][3], states[0][3])
        limit = diagnostics(self.g, rates, fluxes, .4)[0]
        rows, history, retries = reference(self.g, states, 1, .4, wall, far)
        self.assertEqual(retries, 1)
        self.assertEqual(history[0][0], limit/2)
        actual = march(self.g, states, 1, wall=wall, farfield=["profile"], far=far, order=2)
        self.assertEqual(packed(*actual), packed(rows, history))

    def test_stationary(self):
        g = geometry(triangle("0 0", "3 0", "0 4").splitlines())
        far = freestream(0., 0.)
        rows, history = march(g, [far], 5, order=2, wall=["edge"], farfield=[], far=far)
        self.assertEqual(rows, [far])
        self.assertTrue(all(h.residual == (0.,)*4 for h in history))

    def test_packet(self):
        buf, _, _ = marked_packet(self.g, VARYING, None, BC["wall"], BC["farfield"], FAR)
        buf.extend(struct.pack("<Qd", 3, .4))
        start = len(buf)
        buf.extend(encoded(self.w, []))
        cmd = [BINARY, "rk2"]
        result = subprocess.run(cmd, input=buf, capture_output=True, check=True)
        self.assertEqual(unpack(result.stdout, 3, 3, .4), march(self.g, VARYING, 3, order=2, **BC))

        def reject(packet, *extra):
            result = subprocess.run(cmd+list(extra), input=packet, capture_output=True)
            self.assertEqual((result.returncode, result.stdout), (2, b""))

        reject(buf[:-1])
        reject(buf+b"x")
        reject(buf, "extra")
        for j, k, v in [(4, 3, 1.), (7, 0, 1.), (0, 0, math.nan), (0, 2, math.inf)]:
            bad = buf.copy()
            struct.pack_into("<d", bad, start+32*j+8*k, v)
            reject(bad)
        with self.assertRaises(subprocess.CalledProcessError) as error:
            march(self.g, [(1., 0., 0., -1.)]*3, 1, order=2, **BC)
        self.assertEqual((error.exception.returncode, error.exception.stdout), (2, b""))
        with self.assertRaises(ValueError):
            march(self.g, VARYING, 1, order=3, **BC)

    def test_cli(self):
        with tempfile.TemporaryDirectory() as tmp:
            mesh = Path(tmp)/"mixed.su2"
            mesh.write_text(ZONE, encoding="ascii")
            cmd = [sys.executable, "-B", str(Path(__file__).with_name("su2_march.py")), str(mesh),
                   "--wall", "profile", "--farfield", "outside", "--steps", "4", "--order", "2"]
            report = json.loads(subprocess.run(cmd, capture_output=True, check=True).stdout)
            self.assertEqual((report["steps"], report["order"]), (4, 2))
            self.assertLessEqual(report["max_cfl_upper"], .4)


if __name__ == "__main__":
    unittest.main()
