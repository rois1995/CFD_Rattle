"""Exercise the published adaptive binary with the real geometry reader."""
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

from su2_gas import BINARY, ROW, boundary_step, freestream, marked_packet, sides
from su2_geometry import geometry
from su2_march import march, unpack
from test_su2_boundaries import BC, FAR, reference
from test_su2_gas import VARYING, ZONE, encoded
from test_su2_geometry import triangle


def diagnostics(g, speeds, fluxes, target):
    limits, sums, norm = [], [], [0.]*4
    m = g.mesh
    for i, area in enumerate(g.areas):
        u, total = 0., [0.]*4
        for s in sides(m, i):
            f = m.face[s]
            u = math.nextafter(u+speeds[f], math.inf)
            sign = 1 if s == m.owner[f] else -1
            total = [v+sign*x for v, x in zip(total, fluxes[f])]
        sums.append(u)
        limits.append(area*(min(1024., target/u)*(1.-2**-48)))
        norm = [max(a, abs(x/area)) for a, x in zip(norm, total)]
    dt = min(limits)
    peak = max(math.nextafter(dt/area*u, math.inf) for area, u in zip(g.areas, sums))
    exact = max(Fraction(dt/area)*sum(Fraction(speeds[m.face[s]]) for s in sides(m, i))
                for i, area in enumerate(g.areas))
    if not exact <= peak <= target:
        raise AssertionError((exact, peak, target))
    return dt, peak, tuple(norm)


def split_faces(g, buf):
    off = ROW.size*g.mesh.cells
    count = len(g.mesh.owner)
    return struct.unpack_from(f"<{count}d", buf, off), list(ROW.iter_unpack(buf[off+8*count:]))


class March(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.g = geometry(ZONE.splitlines())

    def test_reference(self):
        for target in (.5, .25):
            states = VARYING
            rows, history = march(self.g, states, 6, cfl=target, **BC)
            self.assertEqual(len(history), 6)
            self.assertGreater(len({h.dt for h in history}), 1)
            for h in history:
                raw = reference(self.g, states, 0., BC["wall"], FAR)
                speeds, fluxes = split_faces(self.g, raw)
                dt, peak, norm = diagnostics(self.g, speeds, fluxes, target)
                self.assertEqual(encoded([h.residual], h[:2]), encoded([norm], [dt, peak]))
                expected = reference(self.g, states, dt, BC["wall"], FAR)
                states, rates, _, faces = boundary_step(self.g, states, dt, **BC)
                self.assertEqual(encoded(states, rates)+encoded(faces, []), expected)
            self.assertEqual(encoded(rows, []), encoded(states, []))

    def test_stationary_and_cap(self):
        for size in ("3", "0.00001"):
            g = geometry(triangle("0 0", size+" 0", "0 "+size).splitlines())
            far = freestream(0., 0.)
            rows, history = march(g, [far], 5, wall=["edge"], farfield=[], far=far)
            self.assertEqual(rows, [far])
            self.assertTrue(all(h.residual == (0.,)*4 and h == history[0] for h in history))
            if size != "3":
                self.assertEqual(history[0].dt, g.areas[0]*(1024.*(1.-2**-48)))
                self.assertLess(history[0].cfl_upper, .4)

    def test_invalid_controls(self):
        for n, c in [(0, .4), (1.5, .1), (1000001, .4), (1, math.nan), (1, .5001), (1, 0.)]:
            with self.assertRaises(ValueError):
                march(self.g, VARYING, n, cfl=c, **BC)
        with self.assertRaises(subprocess.CalledProcessError):
            march(self.g, VARYING, 1, cfl=math.ulp(0.), **BC)

    def test_packet(self):
        data, _, _ = marked_packet(self.g, VARYING, None, BC["wall"], BC["farfield"], FAR)
        buf = data + struct.pack("<Qd", 3, .4)
        cmd = [BINARY, "march"]
        result = subprocess.run(cmd, input=buf, capture_output=True, check=True)
        self.assertEqual(unpack(result.stdout, 3, 3, .4), march(self.g, VARYING, 3, **BC))

        def reject(packet, *extra):
            result = subprocess.run(cmd+list(extra), input=packet, capture_output=True)
            self.assertEqual((result.returncode, result.stdout), (2, b""))

        reject(buf, "extra")
        reject(buf+b"x")
        reject(buf[:-1])
        for n, c in [(0, .4), (1000001, .4), (1, math.inf), (1, 0.), (2, .51)]:
            reject(data+struct.pack("<Qd", n, c))
        bad = buf.copy()
        p, c, f = struct.unpack_from("<3Q", bad)
        struct.pack_into("<d", bad, 8*(3+2*p+8*c+5*f+1), .5)
        reject(bad)
        bad = buf.copy()
        struct.pack_into("<Q", bad, -16-8*f, 1)
        reject(bad)

    def test_extreme_packets(self):
        # Deliberately decouple packet fields from vertices to exercise the numerical guards.
        tiny = math.ulp(0.)
        one = geometry(triangle("0 0", "1 0", "0 1").splitlines())
        far = freestream(0., 0.)
        for g in (replace(one, normals=[(tiny, 0.)]*3), replace(one, areas=[5*tiny]),
                  replace(self.g, areas=[2.**-1014, 2.**64, 2.**64])):
            data, _, _ = marked_packet(g, [far]*g.mesh.cells, None, set(g.mesh.tags.values()), [], far)
            result = subprocess.run([BINARY, "march"], input=data+struct.pack("<Qd", 1, .4), capture_output=True)
            self.assertEqual((result.returncode, result.stdout), (2, b""))

    def test_output(self):
        data = encoded([FAR], [.1, .3, 1., 2., 3., 4.])
        with self.assertRaisesRegex(ValueError, "length"):
            unpack(data[:-1], 1, 1, .4)
        for pos, x in [(0, 0.), (4, math.nan), (4, 0.), (5, .41), (5, 0.), (7, -1.), (9, math.inf)]:
            bad = bytearray(data)
            struct.pack_into("<d", bad, 8*pos, x)
            with self.assertRaises(ValueError):
                unpack(bad, 1, 1, .4)

    def test_cli(self):
        with tempfile.TemporaryDirectory() as tmp:
            mesh = Path(tmp)/"mixed.su2"
            mesh.write_text(ZONE, encoding="ascii")
            cmd = [sys.executable, "-B", str(Path(__file__).with_name("su2_march.py")), str(mesh),
                   "--wall", "profile", "--farfield", "outside", "--steps", "4", "--cfl", ".3", "--history"]
            report = json.loads(subprocess.run(cmd, capture_output=True, check=True).stdout)
            self.assertEqual(len(report["history"]), 4)
            self.assertLessEqual(report["max_cfl_upper"], .3)
            self.assertEqual(report["time"], math.fsum(h["dt"] for h in report["history"]))
            self.assertEqual(subprocess.run(cmd+["--wall", "outside"], capture_output=True).returncode, 2)


if __name__ == "__main__":
    unittest.main()
