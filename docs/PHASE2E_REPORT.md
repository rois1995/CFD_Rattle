# Phase 2E — Triangles and quadrilaterals in one finite-volume mesh

A triangular cell and a quadrilateral can now share a face in a single
2D run. Each has one average. A quadrilateral has four flux contributions
and no flux on the diagonal used to compute its area. The gas supports
piecewise constant and guarded MUSCL traces on this mesh. The Burgers
example uses first order. [E2-1](../reviews/E2-1.md) changed the mesh
interface and the solver loops. [E2-2](../reviews/E2-2.md) added the
reconstruction and a runnable SU2 front end on those loops.

## Run one step on a mesh

From the repository root, build and test in order. The official build
uses two CPUs. The converter and solver run together under one reservation.

```bash
bash scripts/mount_toolchain.sh --check
~/.local/bin/agent-cpu --two env -u JAVA_HOME -u TR_SIGS JOBS=2 timeout --verbose -k 30 43200 bash scripts/blocks_check.sh E2-2 --warm
~/.local/bin/agent-cpu timeout 300 python3 -B scripts/test_su2_mixed.py
```

This example uses the mixed patch in the test suite. It reads the mesh
from standard input and writes five final rows in cell order.

```bash
~/.local/bin/agent-cpu bash -euo pipefail <<'RUN'
cd scripts
python3 -B -c 'from test_su2_mixed import PATCH; print(PATCH)' |
  python3 -B su2_mixed.py /dev/stdin --bc outer=outflow
RUN
```

For a file with markers named `outer` and `floor`, use

```bash
~/.local/bin/agent-cpu python3 -B scripts/su2_mixed.py mesh.su2 --bc outer=outflow --bc floor=wall --states initial.dat
```

The [converter](../scripts/su2_mixed.py) accepts one whitespace-separated
`rho mx my E` row per cell, in element order. Omit `--states` for uniform
`1 0 0 2`. Standard output uses the same four columns. The run is a
single SSP-RK2 step of size 1/65536 for an ideal gas with gamma 2,
Rusanov, four SIMD lanes and a fresh table at each stage. The input
is a mesh and initial data. No SU2 configuration is read. A rejected
input or failed march produces a nonzero exit code.

### File format and units

* Use one ASCII SU2 zone with short lines (up to 4096 characters),
  optional blank lines and `%` comments. In order, supply `NDIME=2`,
  `NELEM` and its cells, `NPOIN` and its points, then `NMARK` and
  its groups of `MARKER_TAG` and `MARKER_ELEMS`. Each count is positive.
  Use up to 262144 cells and 262144 points. The limit for faces, groups and edges per group is four times the cell count.
* Use linear triangles (5) or quadrilaterals (9) in perimeter order
  and line markers (3). Point indices start at zero. Point and cell
  rows may end with their sequential zero-based index. Coordinates and
  scale accept decimal and scientific notation with at most 64 characters
  and up to three exponent digits.
* Every exterior edge needs one marker. Assign every tag once with
  `--bc TAG=outflow` or `--bc TAG=wall`. Marker names carry no implicit
  physics. Free outflow uses the owner average outside. Slip walls must
  be horizontal or vertical before and after rounding. They reflect the
  average when building the slope and the guarded interior face state
  when evaluating the flux. Oblique walls, inlet data and periodic
  pairing are outside this version.
* The converter subtracts the minima by axis, applies `--scale`
  (positive, default 1), then rounds to the nearest multiple of 2^-20
  with ties to even. Standard error shows the original minimum, scale,
  grid size and time parameters. A change of scale changes the geometry
  seen by the solver. State values and the time step stay as given.
* In the transformed units each coordinate must lie in [0,2^20].
  Each component of every edge and of the 0–2 diagonal has magnitude
  at most 1. Cell area must lie in [1/1024,1024]. A single scale may
  be insufficient for a highly graded mesh. The importer requires
  distinct points and strictly convex cells before and after snapping,
  normalises winding to counterclockwise and checks edge multiplicity,
  orientation and boundary coverage. Supply a conforming planar mesh.
  Global overlap and hanging nodes are outside the checks.

### Binary boundary

[The Rattle program](../blocks/programs/mixed_gas/src/main.rt) runs its
self-tests with no arguments. `run` consumes a packet and writes final
rows. `faces` checks prepared against direct reconstruction and writes
the initial left and right states in face order. Exit codes are 0 for
success, 1 for a failed self-test and 2 for a handled input, computation
or I/O failure. The [packet writer](../scripts/su2_mixed.py) uses little
endian. It writes the three unsigned 64-bit counts for points, cells and
faces, then x and y in ticks, corner and face indices, owner and other
slots, all as unsigned 64-bit integers. The last part contains four
binary64 values per cell. Trailing and missing bytes are errors.

## What changed in the solver

The source interface changed from `sides()` to `sides(c)`. The generic
limit is eight. Existing line, Cartesian and triangle meshes still
return 2, 4 and 3. The exact cell and balance sums, CFL tests, splitting
weights, update bounds and solver now use the local count. The change
to the side count is independent of dimension. The new
[Mixed](../blocks/meshes/mixed/src/lib.rt) layout is specific to 2D.

Slot `4*c+j` holds the start vertex and global face for side j. In a
triangle the fourth vertex repeats the first and the fourth face is
out of range. The last active side closes the cell. The incidence
checks exclude padding from both owner and neighbour roles. For
m = 4 times the cell count, exterior slots use m for free outflow,
2^42 for x reflection and 2^42+1 for y reflection. The driver checks
these values and wall alignment after validating the received lists.

[Staged MUSCL](../blocks/mixed_traces/src/lib.rt) uses the area centroid,
including on skew quadrilaterals. For corners p, q, r, t and areas
A = area(pqr), B = area(prt), the centroid C obeys

```text
3C = p + q + r + B/(A+B) (t−q).
```

The code subtracts the integer part of this expression before applying
the fractional correction. Each side samples the cell across the face
or a boundary state at a mirrored location. The plane uses the two
opposing differences of the four samples. On triangles, the first
sample is reused so that the equations involve the three real sides.
The C2-2 determinant test gives zero slope below 1 in the scaled
lattice coordinates used by `plane`. The Barth–Jespersen factor for
each component is the minimum over the sides. If one gas candidate
fails, all sides of that cell use its average.

The stage evaluates one gradient and one limiter per component and
one joint gas decision per cell. It stores four rows of four binary64
values per cell, 128 bytes excluding allocation overhead. Even on
triangles the table has four rows. The fourth repeats the first.
Every flux still uses a single pair per face with the original
orientation convention. No external performance comparisons were run.

## Evidence and limits

* E2-1 proves `MeshContract`, `SidesCount` and the three `NearMesh` laws
  on lists passing validation. The measure is the real value of the
  computed area sum. The exact closure law is for oriented area vectors.
* E2-2 proves that the stored rows and direct and prepared face values
  equal the specified IEEE operations for a valid mesh and finite
  input components of magnitude at most 1024. The gas checks still run.
  Use the same gamma in the reconstruction and the flux.
* The Rattle executables received whole-program verdicts with zero
  axioms. The Python converter is tested. The I/O driver proves panic
  safety under the [TCB assumptions](TCB.md). Blocking I/O may wait
  indefinitely and resource exhaustion can still abort execution.
  No theorem asserts that every input passes the gas checks, that a run
  succeeds, that the mixed method has a particular convergence rate or
  that the final values have an end-to-end error bound.

### Numerical tests

On the first-order patch a jump crosses the fourth side of the square.
The densities after one Euler step are 19/16, 29/8 and 4. All twelve
components matched the independent reference in scalar and four-lane
runs. The [mixed tests](../scripts/test_su2_mixed.py) cover an affine
field on a triangle and on a trapezoid, translation to near the coordinate
limit, limiting by the fourth side, both wall normals and a negative
pressure on the fourth side alone. The E2-2 record gives the reference
values. Packet and converter tests include invalid orientation, a
negative first area despite positive total, bad marker assignments,
malformed counts, nonfinite states and incomplete input.

### Local geometry trials

Two additional SU2 files were available alongside this checkout. Each
original was all quadrilaterals. For a second trial, split elements
with even zero-based indices along the 0–2 diagonal in memory. Keep
the other cells and all boundary edges. These are derived test meshes.
The source files stayed unchanged and are outside the automated suite.

| SU2 example | Original quads | Derived triangles | Remaining quads | Triangle–quad interfaces |
|---|---:|---:|---:|---:|
| `navierstokes/periodic2D/sector.su2` | 1521 | 1522 | 760 | 2964 |
| `fea_topology/quick_start/mesh.su2` | 1600 | 1600 | 800 | 1580 |

Use scale 8 and assign every marker to outflow. These trials check
the geometry and assembly only. They do not reproduce the original
periodic or structural boundary problems. All four grids preserved
the uniform state. Setting the density at index floor(n/2) to 1.25
made the state change on each grid. The direct and prepared face
values agreed bit for bit on both derived meshes. The local
`QuickStart/mesh_NACA0012_inv.su2` at scale 1 was rejected at the
area check on cell zero. No threshold was relaxed.

### Verification

| Milestone | Proposal rounds | Code rounds | Cold replay SHA | Build and run | Peak combined RSS |
|---|---:|---:|---|---:|---:|
| [E2-1](../reviews/E2-1.md) | 2 | 1 | [a70b571](../reviews/E2-1.final-replay.log) | 965 s | 14923568 KiB |
| [E2-2](../reviews/E2-2.md) | 1 | 1 | [2ea5a8f](../reviews/E2-2.final-replay.log) | 995 s | 15063844 KiB |

Both independent reviews used Claude. Each clean replay compared the
executable with its verdict byte for byte. The times exclude queueing
and the separate negative tests. The memory figures are samples of
the combined build processes.

The [regression index](../reviews/E2-2.regressions.log) covers all
43 groups that predate 2E. Forty passed in full, including the 18
historical 1D groups. Across these groups there were 141 passing
program runs, 131 expected proof failures, 5 machine-code checks
and 24 timing ratios within the existing limits. These counts
include targets shared between checks.

For `D1-1`, `D1-2` and `C2-3`, all contract checks, 14 negative tests
and 15 program verdicts passed. Eleven of those programs ran
successfully. **Four executions remain pending** under the two-core
local limit. They are `blocks_teams_plane`, `blocks_run_teams`,
`same_bits` and `blocks_run_second`. Each requests four threads.
CFDHub was unused.
