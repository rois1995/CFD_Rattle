"""Cross-check characteristic packets, wall forces and smooth advection with both real binaries."""
import json
import math
import struct
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

from su2_gas import BINARY, freestream, marked_packet, sides
from su2_geometry import geometry
from su2_march import Sample, convergence, march, normalization, unpack
from test_su2_boundaries import BC, FAR, physical
from test_su2_gas import VARYING, ZONE, encoded
from test_su2_geometry import triangle
from test_su2_march import diagnostics
from test_su2_muscl import bound, coefficients, square, traces, update


def exterior(inside, far, x, y, regimes):
    scale = max(abs(x), abs(y))
    x, y = x/scale, y/scale
    length = math.sqrt(x*x+y*y)
    nx, ny = x/length, y/length

    def gas(row):
        rho, mx, my, _ = row
        vx, vy = mx/rho, my/rho
        p = physical(row, nx, ny)[2]
        return rho, vx, vy, vx*nx+vy*ny, math.sqrt(1.4*p/rho)

    if tuple(inside) == tuple(far):
        return inside
    i, f = gas(inside), gas(far)
    if abs(i[3]) >= i[4]:
        regimes.add("supersonic out" if i[3] > 0 else "supersonic in")
        return inside if i[3] > 0 else far
    plus, minus = i[3]+5*i[4], f[3]-5*f[4]
    q, a = (plus+minus)/2, (plus-minus)/10
    regimes.add("subsonic out" if q >= 0 else "subsonic in")
    rho, vx, vy, old, c = i if q >= 0 else f
    r = a/c
    rho *= ((r*r)*(r*r))*r
    p = rho*(a*a)/1.4
    mx, my = rho*(vx+(q-old)*nx), rho*(vy+(q-old)*ny)
    return rho, mx, my, p/(1.4-1)+(mx*mx+my*my)/(2*rho)


def reference(g, states, order, wall, far, steps, regimes):
    m = g.mesh
    w = [list(map(float, r)) for r in coefficients(m)]
    pf = physical(far, 1., 0.)[2]

    def stage(rows):
        if order == 2:
            slots, _ = traces(m, w, rows, wall, far)
        else:
            slots = {s: u for i, u in enumerate(rows) for s in sides(m, i)}
        rates, fluxes = [], []
        fx, fy = 0., 0.
        for f, (s, t) in enumerate(zip(m.owner, m.other)):
            a, b = g.normals[f]
            weight = 1 << (math.ceil(max(abs(a), abs(b)))-1).bit_length()
            x, y = a/weight, b/weight
            left = slots[s]
            fl, speed, p = physical(left, x, y)
            if m.tags.get(f) in wall:
                flux = (0., p*x*weight, p*y*weight, 0.)
                fx += flux[1]-pf*x*weight
                fy += flux[2]-pf*y*weight
            else:
                right = slots[t] if f not in m.tags else exterior(left, far, x, y, regimes)
                fr, sr, _ = physical(right, x, y)
                speed = max(speed, sr)
                flux = tuple(weight*(.5*(l+r)-.5*speed*(v-u)) for l, r, u, v in zip(fl, fr, left, right))
            rates.append(speed*weight)
            fluxes.append(flux)
        return rates, fluxes, (fx, fy)

    history, norms = [], []
    for j in range(steps+1):
        rates, fluxes, force = stage(states)
        limit, peak, norm = diagnostics(g, rates, fluxes, .4)
        norms.append(norm)
        if j == steps:
            history.extend(force)
            break
        dt = limit
        if order == 2:
            for dt in (limit, limit/2):
                first = update(g, states, fluxes, dt)
                rates2, fluxes2, _ = stage(first)
                peak = max(bound(g, rates, dt), bound(g, rates2, dt))
                if peak <= .4:
                    break
            else:
                raise AssertionError("CFL retry failed")
            second = update(g, first, fluxes2, dt)
            states = [tuple(.5*x+.5*y for x, y in zip(u, v)) for u, v in zip(states, second)]
        else:
            states = update(g, states, fluxes, dt)
        history.extend((dt, peak, *force))
    return encoded(states, history)+encoded(norms, [])


def pack(rows, history, samples):
    raw = [v for h, s in zip(history, samples) for v in (h.dt, h.cfl_upper, s.fx, s.fy)]
    return encoded(rows, raw+[samples[-1].fx, samples[-1].fy])+encoded([s.residual for s in samples], [])


def bump(n, t):
    """Five-point Gauss-Legendre on each axis. Cut cells straddle the compact support."""
    rule = [(0., .5688888888888889), (-.5384693101056831, .47862867049936647),
            (.5384693101056831, .47862867049936647), (-.906179845938664, .23692688505618908),
            (.906179845938664, .23692688505618908)]

    def value(x, y):
        r2 = (x-.375-.5*t)**2 + (y-.5)**2
        return max(0., 1-16*r2)**4

    return [1+.05*math.fsum(a*b*value((i+.5+.5*x)/n, (j+.5+.5*y)/n) for x, a in rule for y, b in rule)
            for j in range(n) for i in range(n)]


class Characteristic(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.g = geometry(ZONE.splitlines())
        cls.tri = geometry(triangle("0 0", "3 0", "0 4").splitlines())

    def test_mixed_and_endpoint_bits(self):
        for order in (1, 2):
            rows, history, samples = march(self.g, VARYING, 4, order=order, characteristic=True, **BC)
            expected = reference(self.g, VARYING, order, BC["wall"], FAR, 4, set())
            self.assertEqual(pack(rows, history, samples), expected)
            self.assertEqual([s.residual for s in samples[:-1]], [h.residual for h in history])
            self.assertNotEqual(samples[-1], samples[-2])
            self.assertNotEqual(rows, march(self.g, VARYING, 4, order=order, **BC)[0])

    def test_regimes(self):
        for order in (1, 2):
            regimes = set()
            for vx, vy in ((2., 1.8), (-2., -1.8), (.2, .4), (-.3, -.25)):
                row = (1., vx, vy, 2.+.5*(vx*vx+vy*vy))
                far = (1.1, .23, .36, 2.4)
                actual = march(self.tri, [row], 1, order=order, characteristic=True,
                               wall=[], farfield=["edge"], far=far)
                self.assertEqual(pack(*actual), reference(self.tri, [row], order, [], far, 1, regimes))
                self.assertTrue(all(s.cl is None and s.cd is None for s in actual[-1]))
            self.assertEqual(regimes, {"subsonic in", "subsonic out", "supersonic in", "supersonic out"})

    def test_pressure_force(self):
        text = triangle("0 0", "3 0", "0 4").replace("NMARK=1", "NMARK=2").replace(
            "MARKER_ELEMS=3", "MARKER_ELEMS=2").replace("3 1 2\n3 2 0", "3 2 0\nMARKER_TAG=slant\nMARKER_ELEMS=1\n3 1 2")
        g = geometry(text.splitlines())
        row = (1., 0., 0., 4.)
        far = (2., .6, .8, 3.)
        dp = (1.4-1)*(4.-(3.-.25))
        for chord in (1., 2.):
            _, _, samples = march(g, [row], 1, wall=["slant"], farfield=["edge"], far=far,
                                  characteristic=True, chord=chord)
            s = samples[0]
            self.assertAlmostEqual(s.fx, 4*dp)
            self.assertAlmostEqual(s.fy, 3*dp)
            self.assertAlmostEqual(s.cl, (-.8*4+.6*3)*dp/(.25*chord))
            self.assertAlmostEqual(s.cd, (.6*4+.8*3)*dp/(.25*chord))

    def test_equilibrium(self):
        for order in (1, 2):
            for mach in (0., .5):
                far = freestream(mach, 0.)
                g = geometry(square(2))
                rows, _, samples = march(g, [far]*4, 3, wall=[], farfield=["outer"], far=far,
                                         order=order, characteristic=True)
                self.assertEqual(rows, [far]*4)
                self.assertEqual(samples, [Sample((0.,)*4, 0., 0., None, None)]*4)
            rest = freestream(0., 0.)
            _, _, samples = march(self.tri, [rest], 3, wall=["edge"], farfield=[], far=rest,
                                  order=order, characteristic=True)
            self.assertEqual(samples, [Sample((0.,)*4, 0., 0., None, None)]*4)
            with self.assertRaises(ValueError):
                convergence(samples, 2, .1, .1)

    def test_rejected_states(self):
        for order in (1, 2):
            for inside, far in [(freestream(0., 0.), freestream(20., 0.)),
                                (freestream(0., 0.), freestream(8., 0.)),
                                ((1., 0., 0., -1.), FAR)]:
                with self.assertRaises(subprocess.CalledProcessError) as err:
                    march(self.tri, [inside], 1, order=order, characteristic=True,
                          wall=[], farfield=["edge"], far=far)
                self.assertEqual((err.exception.returncode, err.exception.stdout), (2, b""))
            bad = (1., 0., 0., -1.)
            with self.assertRaises(ValueError):
                march(self.tri, [bad], 1, order=order, characteristic=True, wall=[], farfield=["edge"], far=bad)
            data, _, _ = marked_packet(self.tri, [bad], None, [], ["edge"], bad)
            data.extend(struct.pack("<Qd", 1, .4))
            if order == 2:
                data.extend(encoded(coefficients(self.tri.mesh), []))
            result = subprocess.run([BINARY, "char" if order == 1 else "rk2-char"], input=data, capture_output=True)
            self.assertEqual((result.returncode, result.stdout), (2, b""))
        states = [(1., 0., 0., .01), (1., 0., 0., .01), (1., 1., 0., .51)]
        with self.assertRaises(subprocess.CalledProcessError):
            march(self.g, states, 1, order=2, characteristic=True, wall=["profile"],
                  farfield=["outside"], far=(1., -1., 0., .51))
        for chord in (0., -1., math.inf, math.nan, math.ulp(0.)):
            with self.assertRaises(ValueError):
                normalization(freestream(.5, 0.), chord, True)

    def test_packet(self):
        for order, mode in enumerate(("char", "rk2-char"), 1):
            buf, _, _ = marked_packet(self.g, VARYING, None, BC["wall"], BC["farfield"], FAR)
            buf.extend(struct.pack("<Qd", 3, .4))
            if order == 2:
                buf.extend(encoded(coefficients(self.g.mesh), []))
            raw = subprocess.run([BINARY, mode], input=buf, capture_output=True, check=True).stdout
            self.assertEqual(raw, reference(self.g, VARYING, order, BC["wall"], FAR, 3, set()))
            for packet, args in [(buf[:-1], [mode]), (buf+b"x", [mode]), (buf, [mode, "extra"]), (buf, [mode+"x"])]:
                result = subprocess.run([BINARY]+args, input=packet, capture_output=True)
                self.assertEqual((result.returncode, result.stdout), (2, b""))
            with self.assertRaises(ValueError):
                unpack(raw[:-1], 3, 3, .4, characteristic=True)
            for offset, value in [(0, 0.), (96, 0.), (104, .5), (112, math.inf), (192, math.nan), (-8, -1.)]:
                bad = bytearray(raw)
                struct.pack_into("<d", bad, offset, value)
                with self.assertRaises(ValueError):
                    unpack(bad, 3, 3, .4, characteristic=True)

    def test_convergence(self):
        def s(r, cl=0., cd=0.):
            return Sample((0., 0., r, 0.), 0., 0., cl, cd)
        series = [s(4.), s(1.), s(.5, .125, -.125)]
        self.assertTrue(convergence(series, 2, .25, .125)["converged"])
        self.assertFalse(convergence(series, 3, .25, .125)["residual_ok"])
        for last in (s(0., .25), s(0., 0., .25)):
            result = convergence(series[:2]+[last], 2, .25, .125)
            self.assertTrue(result["residual_ok"])
            self.assertFalse(result["force_ok"] or result["converged"])
        self.assertTrue(convergence([s(0.)]*2, 2, .5, .125)["converged"])
        self.assertFalse(convergence([s(0.), s(0.), s(math.ulp(0.))], 2, .5, .125)["converged"])
        # Rounded 3*0.1 equals the peak, but its exact product is smaller.
        self.assertFalse(convergence([s(3.), s(0.), s(3*.1)], 2, .1, 1.)["residual_ok"])
        self.assertFalse(convergence([s(0., -math.ulp(0.)), s(0., 1.)], 2, .1, 1.)["force_ok"])
        for w, tau, eps in [(1, .1, .1), (4, .1, .1), (2., .1, .1), (2, 0, .1), (2, 1, .1),
                            (2, .1, 0), (2, math.nan, .1), (2, .1, math.inf)]:
            with self.assertRaises(ValueError):
                convergence(series, w, tau, eps)

    def test_cli(self):
        with tempfile.TemporaryDirectory() as folder:
            mesh = Path(folder)/"test.su2"
            mesh.write_text(ZONE, encoding="ascii")
            cmd = [sys.executable, "-B", str(Path(__file__).with_name("su2_march.py")), str(mesh),
                   "--wall", "profile", "--farfield", "outside", "--steps", "3", "--order", "2"]
            monitor = ["--window", "3", "--residual-tol", ".001", "--force-tol", ".0001"]
            report = json.loads(subprocess.check_output(cmd+["--characteristic", "--history"]+monitor))
            self.assertEqual(len(report["history"]), 3)
            self.assertEqual(report["history"][0]["fx"], 0.)
            self.assertFalse(report["convergence"]["converged"])
            self.assertIsNotNone(report["final"]["cl"])
            zero = json.loads(subprocess.check_output(cmd+["--characteristic", "--mach", "0"]))
            self.assertIsNone(zero["final"]["cl"])
            self.assertIsNone(zero["final"]["cd"])
            for args in (["--chord", "1"], monitor, ["--characteristic", "--window", "2"],
                         ["--characteristic", "--mach", "0"]+monitor, ["--characteristic", "--chord", "nan"]):
                bad = subprocess.run(cmd+args, capture_output=True)
                self.assertEqual((bad.returncode, bad.stdout), (2, b""))

    def test_refinement(self):
        far = freestream(.5, 0.)
        previous = {}
        for n in (32, 64, 128):
            g = geometry(square(n))
            initial = [(r, .5*r, 0., (1/1.4)/(1.4-1)+.125*r) for r in bump(n, 0.)]
            for order in (1, 2):
                # Allow for the observed RK2 retries on the finest grid and verify the actual time.
                steps = n+4 if (order, n) == (2, 128) else n
                rows, history, _ = march(g, initial, steps, order=order, wall=[], farfield=["outer"],
                                         far=far, characteristic=True)
                t = math.fsum(h.dt for h in history)
                self.assertAlmostEqual(t, .08, delta=1e-8)
                self.assertLess(.375+.5*t+.25, 1.)
                error = math.fsum(abs(u[0]-r)*a for u, r, a in zip(rows, bump(n, t), g.areas))
                self.assertGreater(error, 0.)
                rate = None
                if order in previous:
                    self.assertLess(error, previous[order])
                    rate = math.log2(previous[order]/error)
                print("REFINEMENT", json.dumps(dict(n=n, order=order, steps=steps, time=t, error=error, rate=rate)))
                previous[order] = error


if __name__ == "__main__":
    unittest.main()
