"""Check the local time steps of the published binary against a separate scalar calculation."""
import json
import math
import struct
import subprocess
import sys
import tempfile
import unittest
from fractions import Fraction
from pathlib import Path

from su2_gas import BINARY, freestream, marked_packet, sides
from su2_geometry import geometry
from su2_march import march
from test_su2_boundaries import BC, FAR, physical
from test_su2_characteristic import exterior, pack
from test_su2_gas import VARYING, ZONE, encoded
from test_su2_geometry import triangle
from test_su2_march import diagnostics
from test_su2_muscl import coefficients, square, traces


def operator(g, w, rows, wall, far):
    """Face speeds, fluxes and gauge force. A nonempty w selects the reconstruction."""
    m = g.mesh
    slots = traces(m, w, rows, wall, far)[0] if w else {s: u for i, u in enumerate(rows) for s in sides(m, i)}
    pf = physical(far, 1., 0.)[2]
    speeds, fluxes, force = [], [], [0., 0.]
    for f, (s, t) in enumerate(zip(m.owner, m.other)):
        a, b = g.normals[f]
        weight = 1 << (math.ceil(max(abs(a), abs(b)))-1).bit_length()
        x, y = a/weight, b/weight
        fl, speed, p = physical(slots[s], x, y)
        if m.tags.get(f) in wall:
            flux = (0., p*x*weight, p*y*weight, 0.)
            force = [force[0]+(flux[1]-pf*x*weight), force[1]+(flux[2]-pf*y*weight)]
        else:
            right = slots[t] if f not in m.tags else exterior(slots[s], far, x, y, set())
            fr, sr, _ = physical(right, x, y)
            speed = max(speed, sr)
            flux = tuple(weight*(.5*(l+r)-.5*speed*(v-u)) for l, r, u, v in zip(fl, fr, slots[s], right))
        speeds.append(speed*weight)
        fluxes.append(flux)
    return speeds, fluxes, force


def sums(g, speeds):
    total = []
    for i in range(g.mesh.cells):
        u = 0.
        for s in sides(g.mesh, i):
            u = math.nextafter(u+speeds[g.mesh.face[s]], math.inf)
        total.append(u)
    return total


def peak(g, ratios, speeds):
    top = max(math.nextafter(r*u, math.inf) for r, u in zip(ratios, sums(g, speeds)))
    exact = max(Fraction(r)*sum(Fraction(speeds[g.mesh.face[s]]) for s in sides(g.mesh, i)) for i, r in enumerate(ratios))
    if not exact <= top:
        raise AssertionError((exact, top))
    return top


def update(g, rows, fluxes, ratios):
    m, out = g.mesh, []
    for i, (u, r) in enumerate(zip(rows, ratios)):
        total = [0.]*4
        for s in sides(m, i):
            f = m.face[s]
            total = [a+b if m.owner[f] == s else a-b for a, b in zip(total, fluxes[f])]
        out.append(tuple(a-1.*r*b for a, b in zip(u, total)))
    return out


def reference(g, rows, order, wall, far, steps, target=.4):
    """Return the reply of the binary, and for each step the increments and whether it was halved."""
    w = [list(map(float, r)) for r in coefficients(g.mesh)] if order == 2 else []
    history, norms, used = [], [], []
    for _ in range(steps):
        speeds, fluxes, force = operator(g, w, rows, wall, far)
        norms.append(diagnostics(g, speeds, fluxes, target)[2])
        full = [a*(min(1024., target/u)*(1.-2**-48)) for a, u in zip(g.areas, sums(g, speeds))]
        for half in (False, True):
            dt = [x/2. for x in full] if half else full
            ratios = [x/a for x, a in zip(dt, g.areas)]
            top = peak(g, ratios, speeds)
            new = update(g, rows, fluxes, ratios)
            if order == 1:
                break
            speeds2, fluxes2, _ = operator(g, w, new, wall, far)
            second = peak(g, ratios, speeds2)
            if second <= .5:
                top = max(top, second)
                new = [tuple(.5*x+.5*y for x, y in zip(u, v)) for u, v in zip(rows, update(g, new, fluxes2, ratios))]
                break
        else:
            raise AssertionError("CFL retry failed")
        rows = new
        used.append((dt, half))
        history.extend((min(dt), top, *force))
    speeds, fluxes, force = operator(g, w, rows, wall, far)
    norms.append(diagnostics(g, speeds, fluxes, target)[2])
    return encoded(rows, history+force)+encoded(norms, []), used


class Local(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.g = geometry(ZONE.splitlines())

    def test_mixed_bits(self):
        for order in (1, 2):
            for target in (.4, .25):
                actual = march(self.g, VARYING, 5, cfl=target, order=order, characteristic=True, local=True, **BC)
                expected, used = reference(self.g, VARYING, order, BC["wall"], FAR, 5, target)
                self.assertEqual(pack(*actual), expected)
                self.assertTrue(all(len(set(dt)) > 1 for dt, _ in used))
                self.assertNotEqual(actual[0], march(self.g, VARYING, 5, cfl=target, order=order,
                                                     characteristic=True, **BC)[0])

    def test_halved_step(self):
        for target, halved in ((.5, True), (.25, False)):
            actual = march(self.g, VARYING, 3, cfl=target, order=2, characteristic=True, local=True, **BC)
            expected, used = reference(self.g, VARYING, 2, BC["wall"], FAR, 3, target)
            self.assertEqual(pack(*actual), expected)
            self.assertEqual(any(h for _, h in used), halved)
            self.assertLessEqual(max(h.cfl_upper for h in actual[1]), .5)

    def test_second_violation(self):
        """Both tries exceed 1/2 at stage two. The reference and the binary refuse."""
        states = [(.25, 1., -.125, 52.03125), (.25, 0., 0., .625), (.25, -.125, .5, .65625)]
        with self.assertRaisesRegex(AssertionError, "CFL retry failed"):
            reference(self.g, states, 2, BC["wall"], states[0], 1, .5)
        args = dict(BC, far=states[0])
        with self.assertRaises(subprocess.CalledProcessError) as err:
            march(self.g, states, 1, cfl=.5, order=2, characteristic=True, local=True, **args)
        self.assertEqual((err.exception.returncode, err.exception.stdout), (2, b""))

    def test_one_cell_is_global(self):
        g = geometry(triangle("0 0", "3 0", "0 4").splitlines())
        # Order two has another ceiling for its second stage, so only order one must agree.
        args = dict(wall=[], farfield=["edge"], far=FAR, characteristic=True)
        self.assertEqual(march(g, [VARYING[0]], 4, local=True, **args), march(g, [VARYING[0]], 4, **args))

    def test_steady_state(self):
        """The smallest cell slows the global run. The state that the local run reaches stays under global steps."""
        far = freestream(.3, 10.)
        args = dict(wall=["profile"], farfield=["outside"], far=far, characteristic=True)
        start = [far]*self.g.mesh.cells
        rest, _, local = march(self.g, start, 1000, local=True, **args)
        _, _, slow = march(self.g, start, 1000, **args)
        self.assertLess(max(local[-1].residual), 1e-10)
        self.assertGreater(max(slow[-1].residual), 1e-2)
        rows, _, samples = march(self.g, rest, 1000, **args)
        self.assertLess(max(max(s.residual) for s in samples), 1e-10)
        for u, v in zip(rest, rows):
            for x, y in zip(u, v):
                self.assertAlmostEqual(x, y, delta=1e-10)

    def test_equilibrium(self):
        far = freestream(.5, 0.)
        g = geometry(square(2))
        for order in (1, 2):
            rows, _, samples = march(g, [far]*4, 3, wall=[], farfield=["outer"], far=far, order=order,
                                     characteristic=True, local=True)
            self.assertEqual(rows, [far]*4)
            self.assertTrue(all(s.residual == (0.,)*4 for s in samples))

    def test_packet(self):
        with self.assertRaises(ValueError):
            march(self.g, VARYING, 1, local=True, **BC)
        for order, mode in enumerate(("char-local", "rk2-char-local"), 1):
            buf, _, _ = marked_packet(self.g, VARYING, None, BC["wall"], BC["farfield"], FAR)
            buf.extend(struct.pack("<Qd", 2, .4))
            if order == 2:
                buf.extend(encoded(coefficients(self.g.mesh), []))
            raw = subprocess.run([BINARY, mode], input=buf, capture_output=True, check=True).stdout
            self.assertEqual(raw, reference(self.g, VARYING, order, BC["wall"], FAR, 2)[0])
            for packet, args in [(buf[:-1], [mode]), (buf+b"x", [mode]), (buf, [mode, "extra"]), (buf, [mode+"x"])]:
                result = subprocess.run([BINARY]+args, input=packet, capture_output=True)
                self.assertEqual((result.returncode, result.stdout), (2, b""))
            with self.assertRaises(subprocess.CalledProcessError) as err:
                march(self.g, VARYING, 1, order=order, characteristic=True, local=True, wall=["profile"],
                      farfield=["outside"], far=freestream(20., 0.))
            self.assertEqual((err.exception.returncode, err.exception.stdout), (2, b""))

    def test_cli(self):
        with tempfile.TemporaryDirectory() as folder:
            mesh = Path(folder)/"test.su2"
            mesh.write_text(ZONE, encoding="ascii")
            cmd = [sys.executable, "-B", str(Path(__file__).with_name("su2_march.py")), str(mesh),
                   "--wall", "profile", "--farfield", "outside", "--steps", "3", "--order", "2", "--local-time"]
            report = json.loads(subprocess.check_output(cmd+["--characteristic"]))
            self.assertIs(report["local_time"], True)
            self.assertIsNone(report["time"])
            self.assertIsNotNone(report["final"]["cl"])
            bad = subprocess.run(cmd, capture_output=True)
            self.assertEqual((bad.returncode, bad.stdout), (2, b""))


if __name__ == "__main__":
    unittest.main()
