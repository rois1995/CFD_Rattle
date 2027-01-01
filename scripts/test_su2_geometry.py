"""Run with python3 -B scripts/test_su2_geometry.py after building blocks_geometry."""

import json
import math
import struct
import subprocess
import sys
import tempfile
import unittest
from fractions import Fraction
from pathlib import Path
from unittest.mock import patch

from su2_geometry import BINARY, ROW, area_bound, geometry, packet
from su2_mixed import convert, read_zone

# The small triangle is clockwise. Both triangles share sides with the skew quad.
MIXED = """NDIME=2
NELEM=3
9 0 1 2 3
5 0 1 4
5 1 5 2
NPOIN=6
-.1 -.2
3.6 -.2
3.15 1.3
-.1 1
-.1 -.2000000001
2200 3.8
NMARK=2
MARKER_TAG=profile
MARKER_ELEMS=2
3 4 0
3 4 1
MARKER_TAG=outside
MARKER_ELEMS=4
3 1 5
3 5 2
3 2 3
3 3 0
"""


def triangle(a, b, c):
    return f"""NDIME=2
NELEM=1
5 0 1 2
NPOIN=3
{a}
{b}
{c}
NMARK=1
MARKER_TAG=edge
MARKER_ELEMS=3
3 0 1
3 1 2
3 2 0
"""


def run(text):
    return geometry(text.splitlines())


class GeometryTest(unittest.TestCase):
    def test_mixed(self):
        g = run(MIXED)
        m = g.mesh
        self.assertEqual(m.points, [(-.1, -.2), (3.6, -.2), (3.15, 1.3), (-.1, 1.), (-.1, -.2000000001), (2200., 3.8)])
        self.assertEqual(m.corner, [0, 1, 2, 3, 0, 4, 1, 0, 1, 5, 2, 1])
        self.assertEqual(m.tags, {4: "profile", 5: "profile", 6: "outside", 7: "outside", 2: "outside", 3: "outside"})
        self.assertEqual(g.report["boundary_edges"], {"outside": 4, "profile": 2})
        self.assertEqual(len(g.normals), 8)
        self.assertLess(g.areas[1], 1/1024)
        self.assertGreater(g.areas[2], 1024)
        self.assertGreater(g.report["nonzero_closures"], 0)
        self.assertGreater(g.report["max_area_conversion_error"], 0)
        self.assertGreater(g.report["max_area_roundoff"], 0)
        self.assertEqual(run(MIXED.replace("9 0 1 2 3", "9 0 3 2 1")), g)
        with self.assertRaises(ValueError):
            m.packet([(1., 0., 0., 2.)] * 3)
        with self.assertRaises(ValueError):
            convert(MIXED.splitlines(), ["profile=outflow", "outside=outflow"])

        for i, ids in enumerate(((0, 1, 2, 3), (0, 4, 1), (1, 5, 2))):
            points = [tuple(map(Fraction, m.points[j])) for j in ids]
            exact = 0
            for j, (a, b) in enumerate(zip(points, points[1:] + points[:1])):
                exact += a[0]*b[1] - a[1]*b[0]
                s = 4*i + j
                f = m.face[s]
                sign = 1 if m.owner[f] == s else -1
                self.assertEqual(g.normals[f], (sign * float(b[1]-a[1]), sign * float(a[0]-b[0])))
            # Compare to the shoelace sum, independent of the p-r split.
            ring = points if len(points) == 4 else points + points[:1]
            self.assertLessEqual(abs(Fraction(g.areas[i]) - exact/2), area_bound(*ring))

    def test_bound(self):
        p = (Fraction(0), Fraction(0))
        q = (Fraction(1), Fraction(0))
        r = (Fraction(0), Fraction(1))
        # The two determinant bounds are 4u + 5h and 4h, including triangle padding.
        self.assertEqual(area_bound(p, q, r, p), Fraction(3, 1 << 53) + Fraction(6, 1 << 1075))

    def test_binary64(self):
        v = run(triangle("1e12 1e12", "1000000000000.25 1e12", "1e12 1000000000000.5"))
        self.assertEqual(v.areas, [0.0625])
        self.assertEqual(v.normals, [(0., -.25), (.5, .25), (-.5, 0.)])
        self.assertEqual(v.report["max_area_conversion_error"], 0)
        self.assertEqual(v.report["max_area_roundoff"], 0)
        self.assertEqual(v.report["max_closure_component"], 0)
        v = run(triangle("-0 0", "1e-155 0", "0 1e-155"))
        self.assertEqual(math.copysign(1, v.mesh.points[0][0]), -1)
        self.assertEqual(v.areas, [0.5 * (1e-155 * 1e-155)])
        self.assertGreater(v.areas[0], 0)
        self.assertEqual(run(triangle("0 0", f"{1<<64} 0", "0 1")).areas, [2.**63])

    def test_zone_rejection(self):
        cases = (
            ("NDIME=2", "NDIME=3", "only NDIME=2"),
            ("NELEM=3", "NELEM=0", "NELEM must be in"),
            ("3.6 -.2", "nan -.2", "invalid decimal"),
            ("3.6 -.2", "1e999 -.2", "point 1 outside Float64"),
            ("3.6 -.2", "1e20 -.2", "point 1 outside Float64"),
            ("3.15 1.3", ".25 .01", "cell 0 must stay strictly convex"),
            ("5 1 5 2", "5 1 6 2", "cell 2 has invalid vertices"),
            ("5 1 5 2", "5 1 0 4", "duplicate cell 2"),
            ("5 1 5 2", "5 0 1 2", "same direction or nonmanifold edge 0 1"),
            ("3 4 0", "3 0 1", "interior or duplicate marker edge 0 1"),
            ("3 4 0", "3 4 1", "duplicate marker edge 4 1"),
            ("outside", "profile", "repeated marker 'profile'"),
            ("MARKER_ELEMS=4", "MARKER_ELEMS=3", "missing boundary marker"),
            ("3 3 0", "3 3 0\nEXTRA=1", "extra SU2 data"),
        )
        for old, new, message in cases:
            with self.subTest(old=old, new=new), self.assertRaisesRegex(ValueError, message):
                run(MIXED.replace(old, new))
        with self.assertRaisesRegex(ValueError, "missing boundary"):
            run(MIXED.replace("MARKER_ELEMS=4", "MARKER_ELEMS=3").replace("3 3 0\n", ""))
        with self.assertRaisesRegex(ValueError, "collapsed vertices"):
            run(triangle("1 0", "1.00000000000000001 0", "0 1"))
        with self.assertRaisesRegex(ValueError, "strictly convex"):
            run(triangle("0 0", "1 1", "2 2.00000000000000001"))
        with self.assertRaisesRegex(ValueError, "cell 0 area too small"):
            run(triangle("0 0", "1 1", "1 1.0000000000000002"))
        with self.assertRaisesRegex(ValueError, "nonpositive rounded"):
            run(triangle("0 0", "1e-200 0", "0 1e-200"))

    def test_header_rejected_before_eof(self):
        for words in ((0,), (262145,), (1, 2), (1, 5)):
            with self.subTest(header=words), subprocess.Popen(
                [BINARY, "run"], stdin=subprocess.PIPE, stdout=subprocess.PIPE
            ) as child:
                # A missing guard would block on the next read while stdin stays open.
                child.stdin.write(struct.pack(f"<{len(words)}Q", *words))
                child.stdin.flush()
                try:
                    code = child.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    child.kill()
                    self.fail("invalid header did not stop the reader before EOF")
                self.assertEqual((code, child.stdout.read()), (2, b""))

    def test_packet(self):
        data = struct.pack("<QQ6d", 1, 3, 0, 0, 2, 0, 0, 1)
        ok = subprocess.run([BINARY, "run"], input=data, capture_output=True, check=True)
        self.assertEqual(ok.stdout, ROW.pack(1, 0, -2, 1, 2, -1, 0, 0, 0))
        for bad in (b"", data[:-1], data+b"x", struct.pack("<QQ6d", 1, 3, 0, 0, 0, 1, 2, 0),
                    struct.pack("<QQ8d", 1, 4, 0, 0, 1, 0, 1, 1, 1, .5),
                    struct.pack("<QQ8d", 1, 4, 0, 0, 0, 1, 1, 0, 0, 2),
                    struct.pack("<QQ6d", 1, 3, 0, 0, 5e-324, 0, 0, 1),
                    *(struct.pack("<QQ6d", 1, 3, 0, 0, x, 0, 0, 1) for x in (math.nan, math.inf, 2.**65))):
            with self.subTest(packet=bad):
                result = subprocess.run([BINARY, "run"], input=bad, capture_output=True)
                self.assertEqual((result.returncode, result.stdout), (2, b""))
        for args in (["other"], ["run", "extra"]):
            self.assertEqual(subprocess.run([BINARY, *args], input=data, capture_output=True).returncode, 2)

    def test_corrupted_output(self):
        mesh, _, _ = read_zone(MIXED.splitlines())
        data = subprocess.run([BINARY, "run"], input=packet(mesh), capture_output=True, check=True).stdout
        for offset, value, message in ((0, 0., "invalid area"), (8, .25, "invalid normal"),
                                       (72, math.inf, "nonfinite"), (None, None, "output length")):
            altered = bytearray(data)
            if offset is None:
                altered.pop()
            else:
                struct.pack_into("<d", altered, offset, value)
            with self.subTest(offset=offset), patch("su2_geometry.subprocess.run") as child:
                child.return_value.stdout = altered
                with self.assertRaisesRegex(ValueError, message):
                    run(MIXED)

    def test_cli(self):
        with tempfile.TemporaryDirectory() as work:
            path = Path(work) / "mixed.su2"
            path.write_text(MIXED)
            cmd = [sys.executable, "-B", str(Path(__file__).with_name("su2_geometry.py")), str(path)]
            result = subprocess.run(cmd, check=True, capture_output=True)
            self.assertEqual(json.loads(result.stdout), run(MIXED).report)
            self.assertEqual(subprocess.run([*cmd, "--scale", "2"], capture_output=True).returncode, 2)


if __name__ == "__main__":
    unittest.main()
