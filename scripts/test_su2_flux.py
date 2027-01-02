"""Check every flux that the published binary offers against a separate scalar calculation."""
import json
import math
import random
import struct
import subprocess
import sys
import tempfile
import unittest
from collections import Counter
from pathlib import Path
from unittest.mock import patch

import test_su2_guard as guarded
import test_su2_local as local
import test_su2_muscl as muscl
import test_su2_smooth as gentle
from su2_gas import BINARY, GAMMA, freestream, marked_packet, pressure, sides
from su2_geometry import geometry
from su2_march import FLUXES, march
from test_su2_boundaries import BC, FAR, physical
from test_su2_characteristic import exterior, pack
from test_su2_gas import DT, VARYING, ZONE, encoded
from test_su2_march import diagnostics

seen = Counter()


def rusanov(left, right, x, y):
    fl, sl, _ = physical(left, x, y)
    fr, sr, _ = physical(right, x, y)
    speed = max(sl, sr)
    return tuple(.5*(a+b)-.5*speed*(v-u) for a, b, u, v in zip(fl, fr, left, right)), speed


def ends(row, x, y):
    """Normal velocity minus and plus the speed of sound, times the length of (x, y)."""
    velocity = (row[1]*x+row[2]*y)/row[0]
    _, speed, _ = physical(row, x, y)
    length = max(math.sqrt(x*x+y*y), .4*(abs(x)+abs(y)+max(abs(x), abs(y))))
    sound = math.sqrt(GAMMA*pressure(row, GAMMA)/row[0])*length
    if abs(velocity)+sound != speed:
        raise RuntimeError("two forms of the speed differ")
    return velocity-sound, velocity+sound


def hll(left, right, x, y):
    low, high = zip(ends(left, x, y), ends(right, x, y))
    low, high = min(0., *low), max(0., *high)
    fl, fr = physical(left, x, y)[0], physical(right, x, y)[0]
    seen["left" if low == 0 else "right" if high == 0 else "fan"] += 1
    flux = tuple((high*a-low*b+low*high*(v-u))/(high-low) for a, b, u, v in zip(fl, fr, left, right))
    return flux, max(-low, high)


SCALAR = {"rusanov": rusanov, "hll": hll}


def operator(flux, g, slots, wall, far, characteristic=True):
    """Speeds, fluxes and gauge force from the two states at each face."""
    m, pf = g.mesh, physical(far, 1., 0.)[2]
    speeds, fluxes, force = [], [], [0., 0.]
    for f, (s, t) in enumerate(zip(m.owner, m.other)):
        a, b = g.normals[f]
        weight = 1 << (math.ceil(max(abs(a), abs(b)))-1).bit_length()
        x, y = a/weight, b/weight
        if m.tags.get(f) in wall:
            p, speed = physical(slots[s], x, y)[2], flux(slots[s], slots[s], x, y)[1]
            row = (0., p*x*weight, p*y*weight, 0.)
            force = [force[0]+(row[1]-pf*x*weight), force[1]+(row[2]-pf*y*weight)]
        else:
            outside = slots[t] if f not in m.tags else exterior(slots[s], far, x, y, set()) if characteristic else far
            if not guarded.good(outside):
                raise guarded.BadState
            row, speed = flux(slots[s], outside, x, y)
            row = tuple(weight*v for v in row)
        speeds.append(speed*weight)
        fluxes.append(row)
    return speeds, fluxes, force


def reference(name, g, states, steps, order, step, *, smooth=False, guard=False, characteristic=True, wall, farfield, far):
    """The bytes of the reply without the counts, or None if a state or the CFL rule is refused."""
    m = g.mesh
    w = [list(map(float, r)) for r in muscl.coefficients(m)] if order == 2 else []
    limited = gentle.traces if smooth else muscl.traces

    def stage(_, __, rows, wall, far):
        slots = limited(m, w, rows, wall, far)[0] if w else {s: u for i, u in enumerate(rows) for s in sides(m, i)}
        if w:
            for i, u in enumerate(rows):
                if not all(guarded.good(slots[s]) for s in sides(m, i)):
                    if not guard:
                        raise guarded.BadState
                    slots.update((s, u) for s in sides(m, i))
        return operator(SCALAR[name], g, slots, wall, far, characteristic)

    def checked(rows):
        if not all(map(guarded.good, rows)):
            raise guarded.BadState
        return rows

    try:
        if step:
            with patch.multiple(local, operator=stage, update=guarded.checked(local.update)):
                return local.reference(g, states, order, wall, far, steps)[0]
        rows, history, norms = states, [], []
        for _ in range(steps):
            rates, fluxes, force = stage(None, None, rows, wall, far)
            limit, top, norm = diagnostics(g, rates, fluxes, .4)
            norms.append(norm)
            for dt in (limit, limit/2):
                new = checked(muscl.update(g, rows, fluxes, dt))
                if order == 1:
                    break
                rates2, fluxes2, _ = stage(None, None, new, wall, far)
                top = max(muscl.bound(g, rates, dt), muscl.bound(g, rates2, dt))
                if top <= .4:
                    second = checked(muscl.update(g, new, fluxes2, dt))
                    new = checked([tuple(.5*a+.5*b for a, b in zip(u, v)) for u, v in zip(rows, second)])
                    break
            else:
                return None
            rows = new
            history.extend((dt, top, *force) if characteristic else (dt, top))
        if not characteristic:
            return encoded(rows, history)+encoded(norms, [])
        rates, fluxes, force = stage(None, None, rows, wall, far)
        norms.append(diagnostics(g, rates, fluxes, .4)[2])
        return encoded(rows, history+list(force))+encoded(norms, [])
    except (AssertionError, guarded.BadState):
        return None


OPTIONS = [dict(order=1), dict(order=2), dict(order=2, smooth=True), dict(order=2, guard=True), dict(order=2, smooth=True, guard=True)]


class Flux(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.g = geometry(ZONE.splitlines())

    def equal(self, states, steps, name, step, options, **bc):
        want = reference(name, self.g, states, steps, step=step, **options, **bc)
        run = dict(characteristic=True, local=step, flux=name, **options, **bc)
        if want is None:
            with self.assertRaises(subprocess.CalledProcessError) as err:
                march(self.g, states, steps, **run)
            self.assertEqual((err.exception.returncode, err.exception.stdout), (2, b""))
            return False
        self.assertEqual(pack(*march(self.g, states, steps, **run)[:3]), want)
        return True

    def test_list(self):
        self.assertEqual(set(FLUXES), set(SCALAR))

    def test_bytes(self):
        """Every flux with both time step rules, both orders, both limiters and the guard."""
        for name in FLUXES:
            for step in (False, True):
                for options in OPTIONS:
                    with self.subTest(flux=name, local=step, **options):
                        self.assertTrue(self.equal(VARYING, 4, name, step, options, **BC))

    def test_random(self):
        """Random jumps, also supersonic. Each side of the fan occurs."""
        rng = random.Random(5)
        for name in FLUXES:
            seen.clear()
            runs = 0
            for k in range(150):
                states = []
                for _ in range(self.g.mesh.cells):
                    rho, u, v = rng.choice([.5, 1., 2.]), rng.choice([0., .5, -.5, 3., -3.]), rng.choice([0., .5, -3.])
                    states.append((rho, rho*u, rho*v, rng.choice([.5, 1., 2.])/.4+.5*rho*(u*u+v*v)))
                runs += self.equal(states, 1, name, bool(k % 2), OPTIONS[k % 5], wall=["profile"], farfield=["outside"], far=rng.choice(states))
            self.assertGreater(runs, 50)
            if name == "hll":
                self.assertEqual(set(seen), {"left", "right", "fan"})

    def test_older_modes(self):
        """The modes without the characteristic far field also take the flux."""
        for name in FLUXES:
            for order in (1, 2):
                rows, history = march(self.g, VARYING, 3, order=order, flux=name, **BC)
                got = encoded(rows, [v for h in history for v in (h.dt, h.cfl_upper)])+encoded([h.residual for h in history], [])
                self.assertEqual(got, reference(name, self.g, VARYING, 3, order, False, characteristic=False, **BC))
        far = freestream(.3, 2.)
        for name in FLUXES:
            rows, _ = march(self.g, [far]*self.g.mesh.cells, 3, flux=name, wall=[], farfield=["profile", "outside"], far=far)
            for row in rows:
                for a, b in zip(row, far):
                    self.assertAlmostEqual(a, b, delta=1e-14)

    def test_single_step(self):
        """The mode bcs at gamma 1.4: states, speeds and fluxes."""
        g = self.g
        dt = DT
        buf, _, _ = marked_packet(g, VARYING, dt, BC["wall"], BC["farfield"], FAR)
        slots = {s: u for i, u in enumerate(VARYING) for s in sides(g.mesh, i)}
        for name in FLUXES:
            speeds, fluxes, _ = operator(SCALAR[name], g, slots, BC["wall"], FAR, False)
            want = encoded(local.update(g, VARYING, fluxes, [dt/a for a in g.areas]), speeds)+encoded(fluxes, [])
            got = subprocess.run([BINARY, "bcs"]+([name] if name != FLUXES[0] else []), input=buf, capture_output=True, check=True).stdout
            self.assertEqual(got, want)

    def test_driver(self):
        """Only the list in main and the self-check name a flux."""
        text = (Path(__file__).resolve().parents[1]/"blocks/programs/physical_gas/src/main.rt").read_text()
        for part in text.split("\nfn ")[1:]:
            name = part.split("(")[0].split("<")[0]
            if name not in ("main", "checks"):
                self.assertNotIn("Rusanov", part, name)
                self.assertNotIn("Hll", part, name)

    def test_packet(self):
        buf, _, _ = marked_packet(self.g, VARYING, None, BC["wall"], BC["farfield"], FAR)
        buf.extend(struct.pack("<Qd", 1, .4))
        for name in FLUXES[1:]:
            subprocess.run([BINARY, "char", name], input=buf, capture_output=True, check=True)
            for args in (["char", name, name], ["char", name.upper()], ["char", name+"x"], [name], [name, "char"], ["char", ""]):
                result = subprocess.run([BINARY]+args, input=buf, capture_output=True)
                self.assertEqual((result.returncode, result.stdout), (2, b""))
        with self.assertRaises(ValueError):
            march(self.g, VARYING, 1, flux="none", **BC)

    def test_cli(self):
        with tempfile.TemporaryDirectory() as folder:
            mesh = Path(folder)/"test.su2"
            mesh.write_text(ZONE, encoding="ascii")
            cmd = [sys.executable, "-B", str(Path(__file__).with_name("su2_march.py")), str(mesh),
                   "--wall", "profile", "--farfield", "outside", "--steps", "3"]
            self.assertNotIn("flux", json.loads(subprocess.check_output(cmd)))
            for name in FLUXES[1:]:
                self.assertEqual(json.loads(subprocess.check_output(cmd+["--flux", name]))["flux"], name)
            bad = subprocess.run(cmd+["--flux", "none"], capture_output=True)
            self.assertEqual((bad.returncode, bad.stdout), (2, b""))


if __name__ == "__main__":
    unittest.main()
