"""Steady runs on meshes that split.py made from each other. Each mesh starts from the result of the one before.

steady.py OUT.json MESH [MESH ...] --wall TAG --farfield TAG --mach M --aoa DEGREES [--residual-tol T] [--steps N] [--chunk N] [--set NAME=VALUE]
--set gives one option of su2_march.march, for example order=2 or smooth=True. It can be repeated."""
import argparse
import ast
import json
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2]/"scripts"))
import su2_march
from su2_gas import freestream
from su2_geometry import geometry


def option(text):
    name, _, value = text.partition("=")
    try:
        return name, ast.literal_eval(value)
    except (ValueError, SyntaxError):
        return name, value


def cached(function):
    """The weights depend only on the mesh. Keep them between two chunks."""
    store = {}

    def call(data, mesh):
        if id(mesh) not in store:
            part = bytearray()
            function(part, mesh)
            store.clear()
            store[id(mesh)] = part
        data.extend(store[id(mesh)])
    return call


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("out", type=Path)
    parser.add_argument("meshes", nargs="+")
    parser.add_argument("--wall", action="append", default=[])
    parser.add_argument("--farfield", action="append", default=[])
    parser.add_argument("--mach", type=float, required=True)
    parser.add_argument("--aoa", type=float, required=True)
    parser.add_argument("--residual-tol", type=float, default=1e-6, help="end residual, as a part of that of uniform flow")
    parser.add_argument("--steps", type=int, default=400000, help="largest number of steps on one mesh")
    parser.add_argument("--chunk", type=int, default=5000)
    parser.add_argument("--set", action="append", type=option, default=[], metavar="NAME=VALUE")
    args = parser.parse_args()
    su2_march.add_projections = cached(su2_march.add_projections)
    far = freestream(args.mach, args.aoa)
    run = dict(wall=args.wall, farfield=args.farfield, far=far, characteristic=True, local=True, **dict(args.set))
    rows, results = None, []
    for path in args.meshes:
        with open(path) as file:
            g = geometry(file)
        uniform = [far]*g.mesh.cells
        top = max(su2_march.march(g, uniform, 1, **run)[2][0].residual)
        if rows is None:
            rows = uniform
        elif g.mesh.cells == 4*len(rows):
            rows = [row for row in rows for _ in range(4)]
        else:
            raise SystemExit("each mesh must have four cells for each one of the mesh before")
        start, done, history = time.time(), 0, []
        while done < args.steps:
            rows, _, samples, *_ = su2_march.march(g, rows, args.chunk, **run)
            done += args.chunk
            last = samples[-1]
            history.append([done, max(last.residual), last.cl, last.cd])
            print(Path(path).name, *history[-1], flush=True)
            if history[-1][1] < args.residual_tol*top:
                break
        results.append(dict(mesh=Path(path).name, cells=g.mesh.cells, steps=done, seconds=round(time.time()-start, 1),
                            uniform_residual=top, residual=history[-1][1], cl=history[-1][2], cd=history[-1][3],
                            converged=history[-1][1] < args.residual_tol*top, history=history))
        args.out.write_text(json.dumps(dict(mach=args.mach, aoa=args.aoa, options=dict(args.set), results=results), indent=1)+"\n")


if __name__ == "__main__":
    main()
