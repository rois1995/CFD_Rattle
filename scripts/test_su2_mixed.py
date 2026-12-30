"""Run with python3 -B scripts/test_su2_mixed.py after building blocks_mixed_gas."""

import math
import struct
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

from su2_mixed import BINARY, ROW, UNIT, WALL_X, WALL_Y, convert, execute

# A trapezoid and four triangles. The centre has area 3/4 and centroid (3/2, 13/9).
PATCH = """% Reversed winding on the first triangle
NDIME=2
NELEM=5
9 0 1 2 3 0
5 1 4 0 1
5 2 1 5 2
5 3 2 6 3
5 0 3 7 4
NPOIN=8
1 1 0
2 1 1
1.75 2 2
1.25 2 3
1.5 0 4
2.75 1.5 5
1.5 3 6
.25 1.5 7
NMARK=1
MARKER_TAG=outer
MARKER_ELEMS=8
3 0 4
3 1 4
3 1 5
3 2 5
3 2 6
3 3 6
3 3 7
3 0 7
"""
OPEN = ["outer=outflow"]
UNIFORM = (1., 0., 0., 2.)

TRIANGLE = """NDIME=2
NELEM=4
5 0 1 2
9 1 0 3 4
5 2 1 5
9 0 2 6 7
NPOIN=8
0 0
1 0
0 1
0 -1
1 -1
1 1
-1 1
-1 0
NMARK=1
MARKER_TAG=outer
MARKER_ELEMS=8
3 0 3
3 3 4
3 4 1
3 1 5
3 5 2
3 2 6
3 6 7
3 7 0
"""

STRIP = """NDIME=2
NELEM=2
9 0 1 4 3
9 1 2 5 4
NPOIN=6
0 0
1 0
2 0
0 1
1 1
2 1
NMARK=3
MARKER_TAG=east
MARKER_ELEMS=1
3 2 5
MARKER_TAG=south
MARKER_ELEMS=2
3 0 1
3 1 2
MARKER_TAG=open
MARKER_ELEMS=3
3 3 4
3 4 5
3 0 3
"""
WALLS = ["east=wall", "south=wall", "open=outflow"]


def words(*values):
    return struct.pack(f"<{len(values)}Q", *values)


def hand_packet(states):
    return (words(8, 5, 12)
            + words(786432, 1835008, 1572864, 1048576, 1310720, 2621440, 1310720, 0)
            + words(1048576, 1048576, 2097152, 2097152, 0, 1572864, 3145728, 1572864)
            + words(0, 1, 2, 3, 1, 0, 4, 1, 2, 1, 5, 2, 3, 2, 6, 3, 0, 3, 7, 0)
            + words(0, 1, 2, 3, 0, 4, 5, 20, 1, 6, 7, 20, 2, 8, 9, 20, 3, 10, 11, 20)
            + words(0, 1, 2, 3, 5, 6, 9, 10, 13, 14, 17, 18)
            + words(4, 8, 12, 16, 20, 20, 20, 20, 20, 20, 20, 20)
            + b"".join(ROW.pack(*u) for u in states))


def density(values):
    return [(v, 0., 0., 2.) for v in values]


def invoke(data, *modes):
    return subprocess.run([BINARY, *modes], input=data, stdout=subprocess.PIPE, timeout=10)


class Mixed(unittest.TestCase):
    def setUp(self):
        self.mesh = convert(PATCH.splitlines(), OPEN)

    def test_import(self):
        self.assertEqual(self.mesh.tags, {f: "outer" for f in range(4, 12)})
        steady = [UNIFORM] * 5
        self.assertEqual(execute(self.mesh, steady), steady)
        states = density([2, 2, 1, 2, 2.25])
        manual = hand_packet(states)
        self.assertEqual(self.mesh.packet(states), manual)
        answer = invoke(manual, "run")
        self.assertEqual(answer.returncode, 0)
        self.assertNotEqual(answer.stdout, manual[-5 * ROW.size:])
        self.assertEqual(b"".join(ROW.pack(*r) for r in execute(self.mesh, states)), answer.stdout)
        # Reversing the central cell must keep the first vertex and recover the same side order.
        reverse = convert(PATCH.replace("9 0 1 2 3", "9 0 3 2 1").splitlines(), OPEN)
        self.assertEqual(reverse.packet(states), manual)

    def test_affine(self):
        # The extrema at the neighbour centres bracket the face values, so the factor is one.
        def field(x, y):
            return 2 + (x - 1.5) / 2 + (y - 1.5) / 4

        centres = [(1.5, 13/9), (1.5, 2/3), (13/6, 1.5), (1.5, 7/3), (5/6, 1.5)]
        sides = [(1.5, 1), (1.875, 1.5), (1.5, 2), (1.125, 1.5)]
        states = density(field(*p) for p in centres)
        pairs = execute(self.mesh, states, "faces")
        for j, p in enumerate(sides):
            expect = field(*p)
            self.assertAlmostEqual(pairs[2*j][0], expect, delta=16 * math.ulp(expect))
            self.assertEqual(pairs[2*j+1], states[j+1])
        # Moving the patch close to the coordinate limit preserves all arm differences.
        self.mesh.points = [(x + (1 << 40) - 3*UNIT, y + (1 << 40) - 3*UNIT) for x, y in self.mesh.points]
        self.assertEqual(execute(self.mesh, states, "faces"), pairs)

    def test_triangle(self):
        # First cell has two quad neighbours. The field is 2 + x + y.
        mesh = convert(TRIANGLE.splitlines(), OPEN)
        pairs = execute(mesh, density([8/3, 2, 10/3, 2]), "faces")
        for j, expect in enumerate([2.5, 3., 2.5]):
            self.assertAlmostEqual(pairs[2*j][0], expect, delta=16 * math.ulp(expect))

    def test_limiter(self):
        # The unlimited fourth rise is 45/128. Its cap 1/4 also limits the second side.
        states = density([2, 2, 1, 2, 2.25])
        self.assertEqual(execute(self.mesh, states, "faces")[:8:2], density([2, 1.75, 2, 2.25]))

    def test_fourth_guard(self):
        # Flat E=9 exposes the momenta before the guard. Lowering E on the vertical stencil
        # keeps the E slope zero and gives p = 1/2, 7/32, 1/2, -137/32.
        high = [(1., m, 0., 9.) for m in (1, 1, -4, 1, 4)]
        candidates = execute(self.mesh, high, "faces")[:8:2]
        self.assertEqual([u[1] for u in candidates], [1., -1.25, 1., 3.25])
        low = [(1., m, 0., 1. if m == 1 else 9.) for _, m, _, _ in high]
        self.assertEqual(execute(self.mesh, low, "faces")[:8:2], [low[0]] * 4)

    def test_boundaries(self):
        mesh = convert(STRIP.splitlines(), WALLS)
        self.assertEqual(mesh.tags, {0: "south", 2: "open", 3: "open", 4: "south", 5: "east", 6: "open"})
        self.assertEqual(mesh.other, [WALL_Y, 7, 8, 8, WALL_Y, WALL_X, 8])
        states = [(2., 1., .25, 4.), (2., .5, .25, 4.)]
        pairs = execute(mesh, states, "faces")
        self.assertEqual(pairs[10], (2., .125, .25, 4.))
        self.assertEqual(pairs[11], (2., -.125, .25, 4.))
        self.assertEqual(pairs[1], (2., 1., -.25, 4.))
        self.assertEqual(pairs[5], states[0])
        self.assertEqual(pairs[13], states[1])
        self.assertNotEqual(execute(mesh, states), states)
        data = bytearray(mesh.packet(states))
        # Change the south side to an x wall, then to an unknown code.
        for value in (WALL_X, WALL_Y + 1):
            struct.pack_into("<Q", data, 8 * (3 + 12 + 16 + 7), value)
            self.assert_rejected(data)

    def assert_rejected(self, data, *modes):
        r = invoke(data, *(modes or ("run",)))
        self.assertEqual((r.returncode, r.stdout), (2, b""))

    def test_validation(self):
        data = hand_packet([UNIFORM] * 5)
        for bad in (b"", data[:-1], data + b"x", words(262145, 1, 4), words(1, 1, 5), words(1, 0, 4)):
            self.assert_rejected(bad)
        self.assert_rejected(data, "other")
        self.assert_rejected(data, "run", "extra")
        for state in ((-1, 0, 0, 2), (1, 4, 0, 1), (math.nan, 0, 0, 2), (1, 0, 0, math.inf)):
            for mode in ("run", "faces"):
                self.assert_rejected(data[:-ROW.size] + ROW.pack(*state), mode)
        # A = -1/4 and B = 1/2. The total alone passes the width test.
        prefix = words(4, 1, 4)
        suffix = words(0, 1, 2, 3) * 3 + words(4, 4, 4, 4) + ROW.pack(*UNIFORM)
        valid = prefix + words(0, UNIT, UNIT, 0, 0, 0, UNIT, UNIT) + suffix
        self.assertEqual(invoke(valid, "run").returncode, 0)
        self.assert_rejected(prefix + words(0, UNIT//4, UNIT, UNIT//2, 0, UNIT//2, 0, UNIT) + suffix)

    def test_su2_errors(self):
        for old, new in [
            ("NDIME=2", "NDIME=3"), ("NELEM=5", "NELEM=-1"), ("NELEM=5", "NELEM=262145"),
            ("9 0 1 2 3 0", "7 0 1 2 3 0"), ("9 0 1 2 3 0", "9 0 1 2 3 1"),
            ("5 1 4 0 1", "5 1 4 8 1"), ("5 1 4 0 1", "5 1 4 4 1"),
            ("5 2 1 5 2", "5 0 1 4 2"), ("5 2 1 5 2", "5 0 1 5 2"),
            ("1 1 0", "nan 1 0"), ("1 1 0", "1 1 2"), ("1 1 0", "2 1 0"),
            ("1 1 0", "2.0000001 1 0"), ("1.75 2 2", "1.5 0.9 2"),
            ("3 0 4", "3 0 1"), ("3 0 4", "3 3 5"), ("3 0 4", "3 7 0"),
            ("3 0 4", "4 0 4"), ("3 0 7", ""), ("MARKER_ELEMS=8", "MARKER_ELEMS=7"),
            ("3 0 7", "3 0 7\nTRAILING"), ("3 0 7", "3 0 7\n3 0 7"),
        ]:
            with self.subTest(new=new), self.assertRaises(ValueError):
                convert(PATCH.replace(old, new, 1).splitlines(), OPEN)
        for rules in ([], OPEN*2, OPEN + ["extra=wall"], ["outer=wall"], ["outer=periodic"]):
            with self.subTest(rules=rules), self.assertRaises(ValueError):
                convert(PATCH.splitlines(), rules)
        for scale in ("0", "0.001", "-1", "2", "1e10", "1e999999", "inf"):
            with self.subTest(scale=scale), self.assertRaises(ValueError):
                convert(PATCH.splitlines(), OPEN, scale)
        for states in ([UNIFORM], [(1.,)] * 5, [(math.nan, 0., 0., 1.)] * 5):
            with self.assertRaises(ValueError):
                self.mesh.packet(states)

    def test_connectivity_errors(self):
        # A third cell on an already shared edge.
        bad = PATCH.replace("NELEM=5", "NELEM=6").replace("NPOIN=8", "5 0 1 2\nNPOIN=8")
        with self.assertRaisesRegex(ValueError, "nonmanifold"):
            convert(bad.splitlines(), OPEN)
        missing = PATCH.replace("MARKER_ELEMS=8", "MARKER_ELEMS=7").replace("3 0 7", "")
        with self.assertRaisesRegex(ValueError, "missing boundary"):
            convert(missing.splitlines(), OPEN)
        # A very small positive turn becomes collinear without collapsing any vertices.
        flat = STRIP.replace("\n1 0\n", "\n.5 .4999999\n")
        with self.assertRaisesRegex(ValueError, "strictly convex"):
            convert(flat.splitlines(), WALLS)

    def test_cli(self):
        script = Path(__file__).with_name("su2_mixed.py")
        cmd = [sys.executable, "-B", script, "/dev/stdin", "--scale", "0.5", "--bc", OPEN[0]]
        r = subprocess.run(cmd, input=PATCH, text=True, capture_output=True, timeout=15, check=True)
        self.assertIn("scale=1/2", r.stderr)
        self.assertEqual([tuple(map(float, s.split())) for s in r.stdout.splitlines()], [UNIFORM]*5)
        states = density([2, 2, 1, 2, 2.25])
        with tempfile.TemporaryDirectory() as work:
            initial = Path(work) / "states.dat"
            initial.write_text("".join(f"{r} 0 0 2\n" for r, *_ in states), encoding="ascii")
            cmd.extend(["--states", initial])
            r = subprocess.run(cmd, input=PATCH, text=True, capture_output=True, timeout=15, check=True)
            result = [tuple(map(float, s.split())) for s in r.stdout.splitlines()]
            self.assertEqual(result, execute(convert(PATCH.splitlines(), OPEN, ".5"), states))


if __name__ == "__main__":
    if not BINARY.is_file():
        raise SystemExit(f"missing executable {BINARY}")
    unittest.main(verbosity=2)
