# Phase 2G — Geometry in the original SU2 units

[G2-1](../reviews/G2-1.md) computes the area of each triangle or
quadrilateral and one outward area vector per face, oriented from
the owner. It accepts signed binary64 coordinates directly. There is
no shift of the origin, scale parameter or rounding to a lattice.

## Run locally

From the repository root, build and test in order. The official build
reserves both CPUs. Import and numerical validation use one.

```bash
bash scripts/mount_toolchain.sh --check
~/.local/bin/agent-cpu --two env -u JAVA_HOME -u TR_SIGS JOBS=2 timeout --verbose -k 30 43200 bash scripts/blocks_check.sh G2-1 --warm
~/.local/bin/agent-cpu python3 -B scripts/test_su2_geometry.py
~/.local/bin/agent-cpu python3 -B scripts/su2_geometry.py mesh.su2
```

The last command prints JSON after validating the entire zone. To
use the geometry in Python, run from `scripts/` or put that directory
on the import path and pass a text stream to `geometry`.

```python
from su2_geometry import geometry

with open("mesh.su2", encoding="ascii") as source:
    g = geometry(source)
print(g.areas[0], g.normals[0], g.mesh.owner[0])
```

The [shared reader](../scripts/su2_mixed.py) expects one planar ASCII
zone. In order, supply NDIME=2, NELEM with linear elements 5 or 9,
NPOIN with pairs of decimal coordinates, then NMARK with MARKER_TAG,
MARKER_ELEMS and type 3 edges per group. Indices start at zero.
Optional trailing row numbers on cells and points must be sequential.
Percent starts a comment. Limits are 2^18 cells and points each, at
most four times the cell count for marker groups and edges per group,
4096 characters per line, 64 per coordinate and three exponent digits.
The magnitude of each stored coordinate must be at most 2^64. This
bound leaves room for products of differences. It imposes no minimum
area or unit-length cap.

Cell and point order are preserved. The reader reverses clockwise
cells around their first vertex. It checks strict convexity in exact
decimal and exact stored coordinates, distinct vertices, compatible
edge orientations and complete, unique boundary tags. It assumes
conforming cells without overlaps or hanging nodes. The first use
of each edge owns it. Slots are numbered `4*i + j` for cell i, local
side j in counterclockwise order. `mesh.face[slot]` gives a face index,
`mesh.owner[f]` gives its owner slot and `mesh.other[f]` its neighbour
slot or `4*len(g.areas)` for a boundary. The last corner of a triangle
repeats the first. Its padding slot has no face. `mesh.tags[f]` holds
the original marker on each boundary, including oblique sides.

## Arithmetic and checks

For corners p,q,r,t take t=p on triangles. Compute

```text
D(p,q,r) = (qx-px)(ry-py) - (rx-px)(qy-py)
area     = 0.5 * (D(p,q,r) + D(p,r,t))
normal   = (by-ay, ax-bx) on a directed side a to b
```

The vector length is the edge length. The internal diagonal contributes
only to the area. Each binary64 operation rounds separately. The
[kernels](../blocks/meshes/float64/src/lib.rt) meet their IEEE
contracts. The [error proofs](../blocks/meshes/float64/specs/Error.antt)
compare these formulas with their real values at the stored coordinates.
They apply to any four points within the coordinate bound. The geometric
interpretation needs an oriented simple cell. Convexity, connectivity
and file interpretation are checked outside these theorems.

For one operation whose exact result on computed inputs is z, the
absolute rounding allowance is R(z) = 2^-53 |z| + 2^-1075. A product
of rounded differences x,y with exact values X,Y incurs at most
|x|R(Y) + |Y|R(X) + R(xy). Add both product bounds and R of the
difference of the computed products for each determinant. Add both
determinant bounds and R of the sum of the computed determinants.
Halve this bound and add R of half the rounded sum. The formula
includes subnormal values and the padded triangle term.

The [front end](../scripts/su2_geometry.py) uses rational arithmetic
to check these absolute bounds on every cell. It rejects nonpositive
active determinants, nonpositive area, an area no larger than its
bound, disagreement with the specified arithmetic, nonfinite output
and mismatched shared normals. It compares normal components up to
signed zero. It checks the exact sum of rounded components against
the sum of local subtraction allowances, retaining the actual defect.
The closure and opposite-normal checks are defensive. Once every
component matches its oriented endpoints within the proved bound
and connectivity is valid, both checks follow. No tolerance is
chosen from the mesh.

The report gives two separate maximum absolute differences in area.
`max_area_conversion_error` compares exact areas before and after
conversion of the coordinates to binary64. `max_area_roundoff`
compares the computed area with the exact area after conversion.
`max_bound_over_area` divides the arithmetic bound by the computed
area of the same cell before taking the maximum. `nonzero_closures`
counts cells with any nonzero component of the sum.
`max_closure_component` is the maximum absolute component in input
length units. Summary numbers are rounded to binary64 for display,
so a positive error smaller than half the least subnormal can display
as zero. The determinant and area sign checks use binary64 results.
The error-bound comparisons use exact fractions.

## Local QuickStart result

```bash
~/.local/bin/agent-cpu /usr/bin/time -f 'WALL=%e CPU=%U+%S RSS_KB=%M' python3 -B scripts/su2_geometry.py ../SU2_Base/QuickStart/mesh_NACA0012_inv.su2
```

The [local run](../reviews/G2-1.naca.log) used 5,233 original points,
10,216 triangles and 15,449 faces. It kept 200 `airfoil` and 50
`farfield` edges. Areas ranged from 4.140438085621157e-8 to
4.102672015670207. The maximum absolute change from coordinate
conversion was 3.064e-15 and the maximum arithmetic error was
5.266e-16 or less. The largest arithmetic bound divided by its
computed area was 1.102e-15 or less. In 645 cells the vector sum
had a nonzero component, with maximum magnitude 2.220446049250313e-16.

An independent check summed (ax·by − ay·bx)/2 on each directed
edge a→b using the exact stored coordinates. The sum over all
triangles agreed exactly with the sum over the boundary alone.
The outer boundary contributed 1253.3321924947306 and the profile
−0.08169250790641326, giving 1253.2504999868243 (values rounded for
display). The largest relative arithmetic error in an individual
area was 2.748e-16 or less, at zero-based cell 1158. The sum of
the computed areas differed from the exact sum by 5.501e-15 or less.

The [reproduction command](../reviews/G2-1.md#supplementary-geometry-checks)
and [log](../reviews/G2-1.supplement.log) cover these measurements
and the additional mixed meshes below. The checkout supplying the
three input files is optional. The
[portable tests](../scripts/test_su2_geometry.py) build their own
mixed zone.

### Additional mixed meshes

The two [2E examples](PHASE2E_REPORT.md#local-geometry-trials)
in the sibling `SU2_Base/TestCases` checkout passed with their input
coordinates. For each file, check the original and a copy in memory
with every even-indexed quad (counting from zero) split into triangles
0–1–2 and 0–2–3. Omit trailing element numbers after splitting and
update NELEM. Leave all points and boundary markers unchanged.

| Input | Original quads | Triangles after split | Quads after split | Triangle–quad interfaces | Total area |
|---|---:|---:|---:|---:|---:|
| `navierstokes/periodic2D/sector.su2` | 1521 | 1522 | 760 | 2964 | 0.07362610100176621 |
| `fea_topology/quick_start/mesh.su2` | 1600 | 1600 | 800 | 1580 | 0.25 |

For each pair the exact shoelace sums on stored vertices agreed.
The total areas in the table are shown rounded to binary64. For
all four meshes the absolute difference between the exact sum of
the computed areas and the shoelace sum was within the sum of
the local error bounds. These were geometry checks only.

## What remains for the solver

The common solver's `Mesh` laws require exact closure of the vectors
represented by `area_ieee`. Its `AreaOk` limits component magnitudes
to one. The update also needs a bound for division by a small measure.
The next coupling needs separate exact and rounded geometry, a bound
on the effect of closure error and scale-aware bounds for fluxes and
updates. This geometry path supplies no gas state, time step, wall
condition or aerodynamic coefficients. The [2E gas command](PHASE2E_REPORT.md)
continues to use its original lattice and physical assumptions.
