"""Check the smooth limiter of the published binary against a separate scalar calculation."""
import json
import random
import struct
import subprocess
import sys
import tempfile
import unittest
from collections import Counter
from fractions import Fraction
from pathlib import Path
from unittest.mock import patch

import test_su2_characteristic as whole
import test_su2_guard as guarded
import test_su2_local as local
from su2_gas import BINARY, freestream, marked_packet, sides
from su2_geometry import geometry
from su2_march import march
from test_su2_boundaries import BC, FAR
from test_su2_gas import VARYING, ZONE, encoded
from test_su2_muscl import coefficients, square

seen = Counter()


def factor(z, low, high):
    """One side. The branch, and the distance from the exact quotient, are checked here."""
    if z == 0:
        seen["flat"] += 1
        return 1.
    y = (high if z > 0 else low)/z
    if y >= 2:
        seen["room"] += 1
        return 1.
    seen["up" if z > 0 else "down"] += 1
    value = y*(y+2.)/(y*(y+1.)+2.)
    d, e = Fraction(high if z > 0 else low), Fraction(z)
    if abs(Fraction(value)-(d*d+2*d*e)/(d*d+d*e+2*e*e)) > 2**-48:
        raise RuntimeError("the two forms of the factor differ")
    if value > min(1., y)*(1+2**-50):
        raise RuntimeError("the factor is above that of Barth and Jespersen")
    return value


def traces(mesh, w, states, wall, far):
    slots, factors = {}, []
    for i, u in enumerate(states):
        active = list(sides(mesh, i))
        samples = []
        for s in active:
            f = mesh.face[s]
            t = mesh.other[f] if mesh.owner[f] == s else mesh.owner[f]
            samples.append((u if mesh.tags[f] in wall else far) if f in mesh.tags else states[t//4])
        columns = []
        for k, v in enumerate(u):
            d = [x[k]-v for x in samples]
            low, high = min(0., *d), max(0., *d)
            slopes = []
            for s in active:
                z = 0.
                for a, x in zip(w[s], d):
                    z += a*x
                slopes.append(z)
            alpha = min(1., *(factor(z, low, high) for z in slopes))
            factors.append(alpha)
            column = [v+alpha*z for z in slopes]
            slack = 2**-48*(abs(v)+max(map(abs, slopes))+high-low)
            if not (0 <= alpha <= 1 and all(v+low-slack <= x <= v+high+slack for x in column)):
                raise RuntimeError("a limited state is outside its neighbours")
            columns.append(column)
        for s, row in zip(active, zip(*columns)):
            slots[s] = row
    return slots, factors


def expected(g, states, steps, *, wall, farfield, far, step):
    """Return the bytes of the reference, or None if it refuses."""
    module = local if step else whole
    check = guarded.checked
    try:
        with patch.multiple(module, traces=traces, exterior=check(module.exterior), update=check(module.update)):
            if step:
                return local.reference(g, states, 2, wall, far, steps)[0]
            return whole.reference(g, states, 2, wall, far, steps, set())
    except (AssertionError, guarded.BadState, ValueError, ZeroDivisionError):
        return None


class Smooth(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.g = geometry(ZONE.splitlines())
        cls.args = dict(order=2, characteristic=True, smooth=True)

    def test_bytes(self):
        for step in (False, True):
            want = expected(self.g, VARYING, 5, step=step, **BC)
            got = march(self.g, VARYING, 5, local=step, **self.args, **BC)
            self.assertEqual(whole.pack(*got), want)
            old = march(self.g, VARYING, 5, local=step, order=2, characteristic=True, **BC)
            self.assertNotEqual(whole.pack(*old), want)

    def test_random(self):
        """Small random jumps on triangles and quadrilaterals, and a mesh of triangles. Every branch of the factor occurs."""
        rng = random.Random(3)
        seen.clear()
        runs = 0
        mesh = geometry(square(2))
        for k in range(120):
            g, tags = (self.g, dict(wall=["profile"], farfield=["outside"])) if k % 3 else (mesh, dict(wall=[], farfield=["outer"]))
            states = []
            for _ in range(g.mesh.cells):
                rho, u, v = rng.choice([1., 1., 1.25]), rng.choice([0., .25, .5]), rng.choice([0., -.25])
                states.append((rho, rho*u, rho*v, rng.choice([1., 1.25])/.4+.5*rho*(u*u+v*v)))
            want = expected(g, states, 2, far=states[0], step=bool(k % 2), **tags)
            if want is None:
                with self.assertRaises(subprocess.CalledProcessError):
                    march(g, states, 2, far=states[0], local=bool(k % 2), **self.args, **tags)
                continue
            runs += 1
            got = march(g, states, 2, far=states[0], local=bool(k % 2), **self.args, **tags)
            self.assertEqual(whole.pack(*got), want)
        self.assertGreater(runs, 60)
        self.assertEqual(set(seen), {"flat", "room", "up", "down"})

    def test_guard(self):
        """The guard sees the states of the smooth limiter."""
        for step in (False, True):
            used = 0
            rng = random.Random(7)
            for _ in range(60):
                states = []
                for _ in range(self.g.mesh.cells):
                    rho, u, v = rng.choice([.25, 1., 4.]), rng.choice([0., .5, -.5, 1.5]), rng.choice([0., .5, -.5])
                    states.append((rho, rho*u, rho*v, rng.choice([.01, .1, 1.])/.4+.5*rho*(u*u+v*v)))
                with patch.object(guarded, "traces", traces), patch.object(guarded, "march", lambda *a, **b: march(*a, smooth=True, **b)):
                    record = guarded.compare(self, self.g, states, 1, wall=["profile"], farfield=["outside"], far=rng.choice(states), local=step)
                used += record is not None and max(record.counts) > 0
            self.assertGreater(used, 0)

    def test_overflow(self):
        """Changes so small that the quotient is infinite: the factor is one and no run is refused."""
        m = self.g.mesh
        weights = [[1e-310 if x else 0. for x in map(float, row)] for row in coefficients(m)]
        _, factors = traces(m, weights, VARYING, BC["wall"], BC["far"])
        self.assertEqual(set(factors), {1.})
        buf, _, _ = marked_packet(self.g, VARYING, None, BC["wall"], BC["farfield"], FAR)
        buf.extend(struct.pack("<Qd", 1, .4))
        buf.extend(encoded(weights, []))
        for mode in ("rk2-char", "rk2-char-local"):
            old, new = (subprocess.run([BINARY, name], input=buf, capture_output=True, check=True).stdout for name in (mode, mode+"-smooth"))
            self.assertEqual(old, new)

    def test_steady(self):
        """Uniform flow stays up to rounding. A disturbed start comes to rest."""
        g = geometry(square(4))
        far = freestream(.5, 1.)
        args = dict(wall=[], farfield=["outer"], far=far, local=True, **self.args)
        rows, _, _ = march(g, [far]*g.mesh.cells, 3, **args)
        for row in rows:
            for x, y in zip(row, far):
                self.assertAlmostEqual(x, y, delta=1e-14)
        start = [tuple(x*(1+.02*((i*7) % 5-2)) for x in far) for i in range(g.mesh.cells)]
        _, _, samples = march(g, start, 3000, **args)
        self.assertLess(max(samples[-1].residual), 1e-10*max(samples[0].residual))

    def test_packet(self):
        buf, _, _ = marked_packet(self.g, VARYING, None, BC["wall"], BC["farfield"], FAR)
        buf.extend(struct.pack("<Qd", 1, .4))
        buf.extend(encoded(coefficients(self.g.mesh), []))
        for mode in ("rk2-char-smooth", "rk2-char-local-smooth", "rk2-char-smooth-guard", "rk2-char-local-smooth-guard"):
            subprocess.run([BINARY, mode], input=buf, capture_output=True, check=True)
            for packet, args in [(buf[:-1], [mode]), (buf+b"x", [mode]), (buf, [mode, "extra"])]:
                result = subprocess.run([BINARY]+args, input=packet, capture_output=True)
                self.assertEqual((result.returncode, result.stdout), (2, b""))
        for mode in ("char-smooth", "rk2-smooth", "smooth"):
            result = subprocess.run([BINARY, mode], input=buf, capture_output=True)
            self.assertEqual((result.returncode, result.stdout), (2, b""))
        for args in (dict(order=1, characteristic=True), dict(order=2)):
            with self.assertRaises(ValueError):
                march(self.g, VARYING, 1, smooth=True, **args, **BC)

    def test_cli(self):
        with tempfile.TemporaryDirectory() as folder:
            mesh = Path(folder)/"test.su2"
            mesh.write_text(ZONE, encoding="ascii")
            cmd = [sys.executable, "-B", str(Path(__file__).with_name("su2_march.py")), str(mesh),
                   "--wall", "profile", "--farfield", "outside", "--steps", "3"]
            full = ["--order", "2", "--characteristic"]
            report = json.loads(subprocess.check_output(cmd+full+["--smooth"]))
            self.assertIs(report["smooth"], True)
            self.assertNotIn("smooth", json.loads(subprocess.check_output(cmd+full)))
            for args in (["--characteristic"], ["--order", "2"]):
                bad = subprocess.run(cmd+["--smooth"]+args, capture_output=True)
                self.assertEqual((bad.returncode, bad.stdout), (2, b""))


if __name__ == "__main__":
    unittest.main()
