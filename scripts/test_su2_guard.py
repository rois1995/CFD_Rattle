"""Check the gas guard on physical cells against a separate scalar calculation."""
import json
import random
import struct
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import test_su2_characteristic as whole
import test_su2_local as local
from su2_gas import BINARY, GAMMA, freestream, marked_packet, pressure, sides
from su2_geometry import geometry
from su2_march import march, unpack
from test_su2_boundaries import BC, FAR
from test_su2_gas import VARYING, ZONE, encoded
from test_su2_muscl import coefficients, square, traces

# Every average is good. The reconstruction makes a bad state at once.
HARD = [(1., -.5, -.5, .275), (4., 0., 2., 3.), (.25, .375, 0., .53125)]
HARD_FAR = HARD[2]


class BadState(Exception):
    pass


def good(row):
    rho, mx, my, e = row
    return (1/16 <= rho <= 16 and abs(mx) <= 64 and abs(my) <= 64 and 0 <= e <= 1024
            and 1/1024 <= pressure(row, GAMMA) <= 65536)


class Recorder:
    """The G2-5 reference traces, then one decision for each cell. Remember what was replaced."""

    def __init__(self):
        self.counts, self.places = [], set()

    def __call__(self, mesh, w, states, wall, far):
        slots, factors = traces(mesh, w, states, wall, far)
        count = 0
        for i, v in enumerate(states):
            active = list(sides(mesh, i))
            bad = [s for s in active if not good(slots[s])]
            if bad:
                count += any(encoded([slots[s]], []) != encoded([v], []) for s in active)
                self.places.update((len(active), s % 4) for s in bad)
                for s in active:
                    slots[s] = v
        self.counts.append(count)
        return slots, factors


def checked(function):
    """The binary tests every new average and every exterior state. Do the same in the reference."""
    def call(*args):
        out = function(*args)
        if not all(map(good, [out] if isinstance(out[0], float) else out)):
            raise BadState
        return out
    return call


def compare(case, g, states, steps, **args):
    """Return the recorder after an equal run, or None after both refuse."""
    record = Recorder()
    wall, far = args["wall"], args["far"]
    module = local if args.get("local") else whole
    run = dict(order=2, characteristic=True, guard=True, **args)
    try:
        with patch.multiple(module, traces=record, exterior=checked(module.exterior), update=checked(module.update)):
            if module is local:
                expected, _ = local.reference(g, states, 2, wall, far, steps)
            else:
                expected = whole.reference(g, states, 2, wall, far, steps, set())
    except (AssertionError, BadState):
        with case.assertRaises(subprocess.CalledProcessError) as err:
            march(g, states, steps, **run)
        case.assertEqual((err.exception.returncode, err.exception.stdout), (2, b""))
        return None
    rows, history, samples, counts = march(g, states, steps, **run)
    case.assertEqual(whole.pack(rows, history, samples), expected)
    if steps == 1:
        # Stage one, the last try of stage two, the endpoint. A refused try of stage two lies between and does not count.
        first, *tries, last = record.counts
        case.assertEqual(counts, [first+tries[-1], last])
        record.halved = len(tries) == 2
    return record


class Guard(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.g = geometry(ZONE.splitlines())

    def test_continues(self):
        for step in (False, True):
            args = dict(BC, far=HARD_FAR, local=step)
            with self.assertRaises(subprocess.CalledProcessError):
                march(self.g, HARD, 1, order=2, characteristic=True, **args)
            record = compare(self, self.g, HARD, 1, **args)
            self.assertIsNotNone(record)
            self.assertGreater(record.counts[0], 0)

    def test_idle(self):
        """Without a bad state the guard changes no bit."""
        for step in (False, True):
            plain = march(self.g, VARYING, 5, order=2, characteristic=True, local=step, **BC)
            *same, counts = march(self.g, VARYING, 5, order=2, characteristic=True, local=step, guard=True, **BC)
            self.assertEqual(whole.pack(*same), whole.pack(*plain))
            self.assertEqual(counts, [0]*6)

    def test_every_side(self):
        """Random jumps with good averages. A bad state occurs on each side of a triangle and of a quadrilateral."""
        rng = random.Random(7)
        places, runs, dropped = set(), 0, 0
        for k in range(400):
            states = []
            for _ in range(self.g.mesh.cells):
                rho = rng.choice([.25, 1., 4.])
                u, v = rng.choice([0., .5, -.5, 1.5]), rng.choice([0., .5, -.5])
                states.append((rho, rho*u, rho*v, rng.choice([.01, .1, 1.])/.4+.5*rho*(u*u+v*v)))
            record = compare(self, self.g, states, 1, wall=["profile"], farfield=["outside"],
                             far=rng.choice(states), local=bool(k % 2))
            if record is not None and max(record.counts):
                runs += 1
                places |= record.places
                dropped += record.halved and record.counts[1] != record.counts[2]
        self.assertGreater(runs, 20)
        self.assertGreater(dropped, 0)
        self.assertEqual(places, {(3, j) for j in range(3)} | {(4, j) for j in range(4)})

    def test_bad_average(self):
        args = dict(order=2, characteristic=True, guard=True, wall=["outer"], farfield=[], far=FAR)
        g = geometry(square(2))
        rest = freestream(0., 0.)
        rows, _, _, counts = march(g, [rest]*4, 2, **args)
        self.assertEqual((rows, counts), ([rest]*4, [0]*3))
        buf, _, _ = marked_packet(g, [rest]*3+[(1., 0., 0., -1.)], None, ["outer"], [], FAR)
        buf.extend(struct.pack("<Qd", 1, .4))
        buf.extend(encoded(coefficients(g.mesh), []))
        for mode in ("rk2-char-guard", "rk2-char-local-guard"):
            result = subprocess.run([BINARY, mode], input=buf, capture_output=True)
            self.assertEqual((result.returncode, result.stdout), (2, b""))

    def test_packet(self):
        buf, _, _ = marked_packet(self.g, HARD, None, BC["wall"], BC["farfield"], HARD_FAR)
        buf.extend(struct.pack("<Qd", 1, .4))
        buf.extend(encoded(coefficients(self.g.mesh), []))
        raw = subprocess.run([BINARY, "rk2-char-guard"], input=buf, capture_output=True, check=True).stdout
        unpack(raw, 3, 1, .4, characteristic=True, guard=True)
        for packet, args in [(buf[:-1], ["rk2-char-guard"]), (buf+b"x", ["rk2-char-guard"]),
                             (buf, ["rk2-char-guard", "extra"]), (buf, ["char-guard"]), (buf, ["rk2-guard"])]:
            result = subprocess.run([BINARY]+args, input=packet, capture_output=True)
            self.assertEqual((result.returncode, result.stdout), (2, b""))
        marks = 3*32+32+16
        for offset, value in [(marks, -1.), (marks, .5), (marks, 7.), (marks+8, 4.), (marks, float("nan"))]:
            bad = bytearray(raw)
            struct.pack_into("<d", bad, offset, value)
            with self.assertRaises(ValueError):
                unpack(bad, 3, 1, .4, characteristic=True, guard=True)
        for args in (dict(order=1, characteristic=True), dict(order=2)):
            with self.assertRaises(ValueError):
                march(self.g, VARYING, 1, guard=True, **args, **BC)

    def test_cli(self):
        with tempfile.TemporaryDirectory() as folder:
            mesh = Path(folder)/"test.su2"
            mesh.write_text(ZONE, encoding="ascii")
            cmd = [sys.executable, "-B", str(Path(__file__).with_name("su2_march.py")), str(mesh),
                   "--wall", "profile", "--farfield", "outside", "--steps", "3", "--guard"]
            report = json.loads(subprocess.check_output(cmd+["--order", "2", "--characteristic", "--history"]))
            self.assertEqual(report["guard"]["cells"], sum(h["guarded_cells"] for h in report["history"]))
            for args in (["--characteristic"], ["--order", "2"]):
                bad = subprocess.run(cmd+args, capture_output=True)
                self.assertEqual((bad.returncode, bad.stdout), (2, b""))


if __name__ == "__main__":
    unittest.main()
