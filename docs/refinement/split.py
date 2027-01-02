"""Cut each triangle of an SU2 mesh into four. New boundary points go on the curve of their tag.

split.py IN OUT --curve TAG=naca:THICKNESS --curve TAG=circle:X,Y,RADIUS
naca is the symmetric four-digit section with a closed trailing edge and chord from 0 to 1. A tag without a curve keeps straight edges.
Every old point of a tag must lie on its curve."""
import argparse
import math


class Naca:
    def __init__(self, thickness):
        self.scale = 5*float(thickness)

    def height(self, x):
        return self.scale*(.2969*math.sqrt(x)-.126*x-.3516*x*x+.2843*x**3-.1036*x**4)

    def middle(self, a, b):
        """The mean of sqrt(x) keeps the points dense at the nose."""
        x = ((math.sqrt(a[0])+math.sqrt(b[0]))/2)**2
        return x, math.copysign(self.height(x), a[1]+b[1])

    def distance(self, p):
        return abs(abs(p[1])-self.height(p[0]))


class Circle:
    def __init__(self, text):
        self.x, self.y, self.r = map(float, text.split(","))

    def middle(self, a, b):
        x, y = (a[0]+b[0])/2-self.x, (a[1]+b[1])/2-self.y
        k = self.r/math.hypot(x, y)
        return self.x+k*x, self.y+k*y

    def distance(self, p):
        return abs(math.hypot(p[0]-self.x, p[1]-self.y)-self.r)


CURVES = {"naca": Naca, "circle": Circle}


def curve(text):
    tag, _, shape = text.partition("=")
    name, _, value = shape.partition(":")
    return tag, CURVES[name](value)


def read(path):
    lines = [line.split("%")[0].strip() for line in open(path)]
    lines, i = [line for line in lines if line], 0
    cells, points, tags = [], [], {}
    while i < len(lines):
        key, _, value = lines[i].partition("=")
        n = value.split()[0] if value.split() else ""
        if key.strip() == "NELEM":
            cells = [tuple(map(int, s.split()[:4])) for s in lines[i+1:i+1+int(n)]]
        elif key.strip() == "NPOIN":
            points = [tuple(map(float, s.split()[:2])) for s in lines[i+1:i+1+int(n)]]
        elif key.strip() == "MARKER_TAG":
            count = int(lines[i+1].partition("=")[2])
            tags[n] = [tuple(map(int, s.split()[1:3])) for s in lines[i+2:i+2+count]]
        i += 1
    if any(c[0] != 5 for c in cells):
        raise SystemExit("triangles only")
    return [c[1:] for c in cells], points, tags


def main(source, target, curves, tolerance):
    cells, points, tags = read(source)
    for tag, shape in curves.items():
        worst = max(shape.distance(points[i]) for e in tags[tag] for i in e)
        if worst > tolerance:
            raise SystemExit(f"{tag}: a point is {worst} away from its curve")
    kind = {frozenset(e): t for t, edges in tags.items() for e in edges}
    middle = {}

    def mid(a, b):
        key = frozenset((a, b))
        if key not in middle:
            p, q = points[a], points[b]
            shape = curves.get(kind.get(key))
            new = shape.middle(p, q) if shape else ((p[0]+q[0])/2, (p[1]+q[1])/2)
            middle[key] = len(points)
            points.append(new)
        return middle[key]

    fine = []
    for a, b, c in cells:
        p, q, r = mid(a, b), mid(b, c), mid(c, a)
        fine += [(a, p, r), (p, b, q), (r, q, c), (p, q, r)]
    for a, b, c in fine:
        (x0, y0), (x1, y1), (x2, y2) = points[a], points[b], points[c]
        if not (x1-x0)*(y2-y0)-(x2-x0)*(y1-y0) > 0:
            raise SystemExit("a triangle has no positive area")
    with open(target, "w") as out:
        out.write(f"NDIME= 2\nNELEM= {len(fine)}\n")
        out.writelines(f"5 {a} {b} {c} {i}\n" for i, (a, b, c) in enumerate(fine))
        out.write(f"NPOIN= {len(points)}\n")
        out.writelines(f"{x!r} {y!r} {i}\n" for i, (x, y) in enumerate(points))
        out.write(f"NMARK= {len(tags)}\n")
        for t, edges in tags.items():
            out.write(f"MARKER_TAG= {t}\nMARKER_ELEMS= {2*len(edges)}\n")
            for a, b in edges:
                m = mid(a, b)
                out.write(f"3 {a} {m}\n3 {m} {b}\n")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("source")
    parser.add_argument("target")
    parser.add_argument("--curve", action="append", type=curve, default=[], metavar="TAG=SHAPE")
    parser.add_argument("--tolerance", type=float, default=1e-6, help="largest distance of an old point from its curve")
    args = parser.parse_args()
    main(args.source, args.target, dict(args.curve), args.tolerance)
