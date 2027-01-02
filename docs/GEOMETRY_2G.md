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

## G2-2 — One gas step

The [scalar diagnostic](../scripts/su2_gas.py) in `--all-outflow` mode takes one forward Euler
step with the common solver, the 2D ideal gas at gamma 2, constant
reconstruction and Rusanov flux. **Every boundary copies the owner
state.** This includes the airfoil if you explicitly select this mode.
The result tests the numerical coupling. It cannot give lift or drag.

After building `blocks_geometry` above, run these from the root.

```bash
~/.local/bin/agent-cpu --two env -u JAVA_HOME -u TR_SIGS JOBS=2 timeout --verbose -k 30 43200 bash scripts/blocks_check.sh G2-2 --warm
~/.local/bin/agent-cpu python3 -B scripts/test_su2_gas.py
~/.local/bin/agent-cpu python3 -B scripts/su2_gas.py --all-outflow mesh.su2
```

Invoking the gas binary with no arguments runs a smoke test on one
uniform triangle and checks two of its three speeds. The Python
suite compares every component and speed, including changing data.

The optional `--dt` sets the physical time step, default 2^-20.
The command uses velocity (1/4, −1/8), pressure 2 and density 1 in
the first trial. In the second trial density alternates between 1
and 1.25 in file order. Each trial starts from its own initial data.
To supply other initial states in Python, use the geometry object
as returned by `geometry`, without modifying its arrays.

```python
from su2_gas import step

states = [(1., 0., 0., 2.)] * g.mesh.cells
updated, rates, cfl = step(g, states, 2**-20, all_outflow=True)
```

A state is density, two momentum components and total energy density.
The gas test requires density in [1/16, 16], momenta in [−64, 64],
energy in [0, 1024] and computed pressure in [1/1024, 65536].
Thus each component has magnitude at most 1024. Both input and
candidate must pass. An invalid packet or candidate raises a
subprocess error. The front end raises ValueError on a failed input,
output or CFL check. No value is clipped and no smaller step is retried.

### What the solver uses

The [new Mesh implementation](../blocks/meshes/physical/src/lib.rt)
uses the four slots and incidence checks of 2E. Here the two vertex
columns of `Mixed` contain binary64 words. Only the topology operations
of `Mixed` apply. Its lattice geometry is never evaluated. Exact
rotated differences of the stored vertices close by telescoping. The
reference shape uses supplied positive binary64 areas as measures.
The [laws](../blocks/meshes/physical/proofs/Impls.antt) cover this
reference shape and the incidence counts. The G2-1 front end relates
the numerical data to that mesh. No theorem connects arbitrary
received packet fields to each other or proves the file parser.

The driver checks finite vertex words. The adapter checks nonzero
directions and positive ratios. These three run-time checks are
outside the `Valid` predicate. That predicate retains topology,
array dimensions, direction component bounds, positivity of the
supplied volumes and the magnitude bound on the ratios.

A generic `Mesh` now separates the exact area vector in `shape` from
the bounded input to the face kernel in `area_ieee`. Only `NearMesh`
requires equality under real interpretation. Clients that need
`area_is` must use that trait. The line, grid, triangle and mixed
lattice meshes retain the law. This new adapter implements `Mesh<2>`
only. In this diagnostic the outflow traces ignore the normal.
The G2-3 driver handles the wall flux separately.

For an owner vector a, the front end chooses the least power of two
m ≥ max(1, |aₓ|, |aᵧ|). It checks that m ≤ 1024 and multiplying
the binary64 components of b = a/m by m recovers a exactly, up to
signed zero. This handles long sides and rejects loss of a tiny
component. Neither vertex coordinates nor cell measures change.
The [driver](../blocks/programs/physical_gas/src/main.rt) calls
`blocks_solver::fluxes` with b, restores both the flux and the wave
speed by multiplication by m and uses the restored fluxes in
`blocks_solver::advance`. In real arithmetic the Euler flux is
linear in the vector. The wave speed is a sum of the absolute normal
velocity and sound speed times length, so it and the Rusanov flux
are homogeneous for positive m. The floating-point order given here
defines this step. It can round differently from a direct evaluation
on a. A bare call to a generic march with this adapter would miss
the restoration and the time-step check. Use `step` above.

For each cell precompute r = fl(dt/area), with finite dt > 0 and
0 < r ≤ 1024. The time argument passed to `advance` is the fraction
1 of the prepared step. Each component becomes
`u - (1.0 * r) * sum` in side order, with a plus for outgoing and
a minus for incoming flux in the sum. The Rattle program checks
nonzero directions with components of magnitude at most 1, m a
power of two in [1, 1024], and volumes in (0, 2^64]. The volume
cap is ample for triangles and convex quads with edge components
bounded by 1024. The driver requires restored speeds in [0, 2^52]
and restored flux magnitudes at most 2^60. The upper speed check
is defensive. The kernel speed is at most 2^42 and multiplication
by a power of two at most 2^10 gives at most 2^52. For every cell Python
checks r times the sum of the restored speeds ≤ 1/2 using exact
fractions of those binary64 values. The reported CFL is rounded
for display. These are acceptance tests. The earlier theorem for
rounding and positivity on NearMesh does not apply here.

### QuickStart gas diagnostic

The [local run](../reviews/G2-2.naca.log) used the same original
10,216 cells and 15,449 faces with dt = 2^-20. For 14,294 faces m
was 1, for 964 it was 2 and for 191 it was 4. The maximum dt/area
was 23.0332. The [independent calculation](../reviews/G2-2.supplement.log)
matched every candidate component and face speed bit for bit in
both trials. See [commands](../reviews/G2-2.md#local-quickstart).

| Initial density | Maximum CFL | Cells changed | Largest absolute density change |
|---|---:|---:|---:|
| Uniform | 0.046856 | 0 | 0 |
| Alternating | 0.046260 | 9,137 | 0.005783 |

For uniform data and each Cartesian component pair of physical
fluxes Fx,Fy, let dx,dy be the signed sums of the rounded normals
and Ex,Ey the sums of active-side subtraction error bounds. The
front end checks r |Fx dx + Fy dy| ≤ r (|Fx| Ex + |Fy| Ey) in
exact arithmetic. Maximum contribution and maximum bound were
about 1.376e-18 and 3.708e-18. This isolates geometry at fixed
r. It excludes flux arithmetic, accumulation and final update
roundoff. Observed uniform drift was zero across all four components.
This observation gives no general free-stream guarantee.
The [2E command](PHASE2E_REPORT.md) still uses the original lattice.

## G2-3 — Slip walls and a prescribed far field

Use this mode to treat the airfoil as a stationary impermeable
boundary. It performs one forward Euler step
with first-order traces and the same scalar Rusanov solver. Build
`blocks_geometry` [as above](#run-locally), then run from the root.

```bash
~/.local/bin/agent-cpu --two env -u JAVA_HOME -u TR_SIGS JOBS=2 timeout --verbose -k 30 43200 bash scripts/blocks_check.sh G2-3 --warm
~/.local/bin/agent-cpu python3 -B scripts/test_su2_boundaries.py
~/.local/bin/agent-cpu python3 -B scripts/su2_gas.py --wall airfoil --farfield farfield --mach 0.8 --aoa 1.25 ../SU2_Base/QuickStart/mesh_NACA0012_inv.su2
```

Replace the file and tag names for a different grid. Give each
boundary tag exactly one rule. Repeat either flag for additional
tags. All-wall and all-far-field cases are allowed. The old
`--all-outflow` diagnostic is a separate choice. The bare binary
smoke test covers only that diagnostic.

This command uses gamma 1.4, density 1, pressure 1/gamma, and
velocity Mach times (cos α, sin α) everywhere including the exterior.
Default Mach is 0.8, α is 1.25 degrees and dt is 2^-20.
These are nondimensional states on the original coordinates. The
command does not read a solver configuration. Supply your own cell
states and one exterior conservative state in Python as follows.

```python
from su2_gas import boundary_step, freestream

far = freestream(.8, 1.25)
states = [far] * g.mesh.cells
updated, rates, cfl, fluxes = boundary_step(
    g, states, 2**-20, wall=["airfoil"], farfield=["farfield"], far=far)
```

### Face rules

Each face uses its owner on the left. On an interior face, the
neighbour always supplies the right state. On a far-field face, the
prescribed state enters the Rusanov flux and speed on the right.
This weak condition has no characteristic selection or guarantee
against reflected waves.

A wall uses the speed for two copies of the owner, with the
existing gas length estimate. The driver replaces the face flux
before the gather. With p the owner pressure and a the area vector
pointing out of the fluid, the real flux is (0, p aₓ, p aᵧ, 0).
It transmits no mass, energy or tangential momentum. It agrees with
the Euler flux at zero normal momentum. This pressure prescription
also applies if the initial velocity points into the wall. It
leaves the cell velocity free. There is no viscous stress.

For a = m b as above, each momentum component is computed as
fl(fl(p bᵢ) m). The [wall kernel](../blocks/boundaries/physical/src/lib.rt)
uses the gas pressure routine. The [real identities](../blocks/boundaries/physical/specs/Exact.antt)
and the [IEEE proofs](../blocks/boundaries/physical/proofs/Lib.antt)
cover the local formula and trace selection. The Python front end
checks the returned wall components and the CFL as in G2-2.
The reported wall leakage is zero by construction. If there are
no wall faces the two maxima are reported as zero as well.

### Packet and checks

The binary argument `bcs` appends four binary64 exterior values
and one unsigned 64-bit code per face to the `run` input packet.
All fields are little-endian. Codes in face index order must be 0
for an interior face and 1 (wall) or 2 (far field) for a boundary.
The binary checks these assignments in `packet`, before calling
`evaluate`. The latter relies on that check. Gamma is fixed by the
mode. The executable checks the exterior state
even for all walls. After the candidate rows and speeds, it returns
one row of four restored flux components per face in index order,
oriented out of the owner. Invalid packets and rejected states cause
exit 2. Only Python tests the CFL limit with exact fractions.

A successful step gives no guarantee that a later step passes
the gas or CFL tests. There is no proof connecting a file to the
output arrays, no coupled rounding bound and no time loop here.

### Original NACA0012

The [local step](../reviews/G2-3.naca.log) used all 10,216 triangles
and 15,449 faces in QuickStart, including 200 wall edges and 50
far-field edges. Only the 200 cells touching the airfoil changed.
The maximum CFL was 0.03376644, minimum density 0.99931058,
minimum pressure 0.71359630 and largest absolute pressure change
0.00093616. The [independent calculation](../reviews/G2-3.supplement.log)
matched every state component, rate and face flux bit for bit.
The command took 4.89 s on one CPU including import and validation.
This tests the first response to the wall. It gives no converged
flow, lift or drag. No correspondence with CFD_Lean or SU2 is claimed.

## G2-4 — Adaptive march and residuals

Build G2-1 and then run from the root, using the original SU2 file.

```bash
~/.local/bin/agent-cpu --two env -u JAVA_HOME -u TR_SIGS JOBS=2 timeout --verbose -k 30 43200 bash scripts/blocks_check.sh G2-4 --warm
~/.local/bin/agent-cpu python3 -B scripts/test_su2_march.py
~/.local/bin/agent-cpu python3 -B scripts/su2_march.py --wall airfoil --farfield farfield --mach 0.8 --aoa 1.25 --steps 100 ../SU2_Base/QuickStart/mesh_NACA0012_inv.su2
```

The Python entry point accepts the G2-3 marker and free stream
options. Set `--steps` between 1 and 1,000,000. Use `--cfl` for the
global ceiling (default 0.4, at most 0.5). Add `--history` for one
JSON entry per step. The Rattle program receives the mesh once,
reuses work arrays and recomputes face states and speeds at each
iteration. It stops at the requested count or rejects the batch.
The bare invocation is still the all-outflow G2-2 smoke test.

```python
from su2_march import march
from su2_gas import freestream

far = freestream(.8, 1.25)
rows, history = march(g, [far]*g.mesh.cells, 100, wall=["airfoil"],
                      farfield=["farfield"], far=far, cfl=.4)
print(history[-1].dt, history[-1].cfl_upper, history[-1].residual)
```

Each entry contains the time increment, an upper bound on the
accepted CFL and four spatial residuals **before** the update.
For each component, sum the signed restored fluxes in side order,
divide by the cell area, take the absolute value and report the
maximum across cells. This infinity norm measures the rate of
change of density, x and y momentum and energy density, respectively.
The last entry describes the state one step before the returned
rows. Python uses math.fsum on the increments in chronological order.
Neither a low CFL nor a fixed number of steps establishes convergence.

### Time step

Let fl round one operation to binary64. For each cell start U at +0
and replace U by nextUp(fl(U+s)) on each active side, where s is
the restored speed. For each supplied cell area V form

```text
q    = min(1024, fl(C / U))
dt_i = fl(V * fl(q * (1 - 2^-48)))
dt   = min_i dt_i
r_i  = fl(dt / V)
B_i  = nextUp(fl(r_i * U))
```

The cap comes from the coefficient bound of the Physical mesh.
The margin of 32 unit roundoffs leaves room for rounding before
the final check. The program requires positive dt, each r_i in
(0,1024] and each B_i ≤ C. Any nonfinite quotient, including C/U
before the cap, is rejected. It never silently reduces an accepted
state or substitutes a different flux. A failed test in this
first-order mode ends the run without retry.

For nonnegative inputs, the successor of a finite rounded sum
bounds its exact sum from above. Starting from zero and repeating
this argument gives U at least the exact sum of the stored speeds.
The same reasoning for the product gives B_i at least that exact
sum times the stored r_i, including subnormal results. A nonfinite
successor causes rejection. This argument concerns the binary64
speeds and coefficient. It gives no bound on their departure from
the continuous problem.

### Adaptive packet

The `march` command extends `bcs`. All input ratio slots must be
1.0. Append a u64 step count and a binary64 CFL target. The output
contains the final state rows, then one pair (dt, maximum B_i)
per step, then one four-component residual row per step. All output
fields are little-endian binary64. Invalid input, a failed gas or
numerical check, or an I/O failure gives exit 2. A partial response
is invalid. The [local formulas](../blocks/physical_time/specs/Lib.antt)
have IEEE contracts. The global time selection, stored histories
and relation of a successful run to the input are tested. The
[driver](../blocks/programs/physical_gas/src/main.rt) uses the common
solver for faces, signed balances and the forward Euler update.

### QuickStart over 1,000 steps

At the default C = 0.4, Mach 0.8 and incidence 1.25° the
[profile run](../reviews/G2-4.naca.log) reached t = 0.01186574
with variable dt between 1.12973e-5 and 1.20388e-5. The command
including mesh import took 6.93 s on one CPU. The density residual
fell from 981.64 to 44.99. The y momentum residual rose from 17.13
to 40.27. This short transient gives no steady-state or accuracy
claim and no correspondence with SU2 or CFD_Lean.

## G2-5 — MUSCL and SSP-RK2

Build the geometry program first. From the repository root run

```bash
~/.local/bin/agent-cpu --two env -u JAVA_HOME -u TR_SIGS JOBS=2 timeout --verbose -k 30 43200 bash scripts/blocks_check.sh G2-5 --warm
~/.local/bin/agent-cpu python3 -B scripts/test_su2_muscl.py
~/.local/bin/agent-cpu python3 -B scripts/su2_march.py --wall airfoil --farfield farfield --mach 0.8 --aoa 1.25 --steps 1000 --order 2 ../SU2_Base/QuickStart/mesh_NACA0012_inv.su2
```

Set `order=2` in the [Python call above](#g2-4--adaptive-march-and-residuals).
Order 1 is the default. Order 2 selects MUSCL in space and SSP-RK2
in time. Both use Rusanov and gamma 1.4. This names the nominal
method. The limiter can reduce the local order near extrema,
discontinuities or boundaries. A run on one mesh cannot establish
a convergence rate.

### Cell geometry and states

The [front end](../scripts/su2_march.py) uses exact fractions of
the binary64 vertices and the area centroid of each cell. For
corners p,q,r,t let A and B be the areas of pqr and prt. Put t=p
on a triangle. The centroid is (p+q+r+B/(A+B)(t−q))/3.
Define e_j from that centroid to midpoint j. Let d_k point to
the neighbouring centroid on side k, or take d_k = 2 e_k on the
boundary. For the least-squares fit through the cell average,

```text
M    = sum_k d_k d_k^T
W_jk = e_j^T M^-1 d_k
```

Reject a nonpositive determinant or a weight outside finite
binary64. Round each W_jk once. This operation preserves the mesh
coordinates and adds four rows per cell. The `rk2` command appends
16 binary64 weights per cell to the `march` packet in local row
order. Row and column four must be plus or minus zero for triangles.
The internal march selects order two from a nonempty weight table.
Both `rk2` and the G2-6 `rk2-char` supply one. Zero cells are rejected. The executable
checks finiteness and padding. It relies on Python for the relation
of the weights to the mesh. The return format is unchanged.

At every stage the [reconstruction](../blocks/physical_muscl/src/lib.rt)
uses neighbouring cell averages, owner copies at walls and the
prescribed exterior at far-field faces. For each conservative
component subtract the cell average u to get four differences,
padding with zero. Compute each face increment z_j by adding the
four products W_jk times the differences in order starting at +0,
rounding after each operation. Let lo and hi bound the differences
and zero. The Barth–Jespersen factor starts at one. Reduce it to
the smallest hi/z_j for z_j > hi or lo/z_j for z_j < lo, keeping
the current value on ties. Use the same factor for every face of
that cell and component. Reconstruct u + factor z_j. Extrema in
the reconstruction keep the first value on a tie, including
signed zero. Rejection follows nonfinite arithmetic or an
inadmissible face state. No average is substituted on failure.

Each interior flux uses both side values. The wall speed takes
two copies of the inside face state. Its pressure supplies the
wall flux. At the far field the left state is reconstructed and the
right state is prescribed unless G2-6 characteristics are selected.
Every stage uses the same face and
gather loops as G2-3.

### Two-stage acceptance

Use the G2-4 rule on stage one's reconstructed states. For a common
increment dt let A be one Euler update of U and B one Euler update
of A. Reconstruct again at A. Require the CFL bound at each stage,
gas tests on both candidates, and a final gas test on 0.5 U + 0.5 B.
Only an excessive second-stage CFL triggers one retry, from U,
with fl(dt/2). Recompute both stages. A repeated violation or
any other error rejects the batch. The history gives only the
accepted dt, the larger bound and the residual at U. It contains
no retry flag.

The [profile run](../reviews/G2-5.naca.log) took 16.87 s including
import and setup on one CPU. At 1,000 accepted steps it reached
t = 0.00965078 with a maximum bound of 0.4 rounded for display.
The last pre-step density residual was 299.45. G2-4 reached a
different time at the same step count. The two values do not
measure relative accuracy. No steady flow or correspondence with
CFD_Lean or SU2 is inferred.

## G2-6 — Characteristic far field and pressure forces

Build G2-1 first. Run the following from the root, with the
QuickStart mesh in its original coordinates.

```bash
~/.local/bin/agent-cpu --two env -u JAVA_HOME -u TR_SIGS JOBS=2 timeout --verbose -k 30 43200 bash scripts/blocks_check.sh G2-6 --warm
~/.local/bin/agent-cpu python3 -B scripts/test_su2_characteristic.py
~/.local/bin/agent-cpu python3 -B scripts/su2_march.py --wall airfoil --farfield farfield --mach 0.8 --aoa 1.25 --steps 10000 --order 2 --characteristic --chord 1 --window 100 --residual-tol 0.001 --force-tol 0.0001 ../SU2_Base/QuickStart/mesh_NACA0012_inv.su2
```

The example uses Rusanov, Mach 0.8, incidence 1.25° and a unit
reference chord. Set the chord in mesh units. Order 1 and order 2
both support `--characteristic`. Omitting the flag keeps the G2-4
or G2-5 boundary and output. In Python, with the mesh g and
free stream far from the G2-4 example, use

```python
from su2_march import march, convergence

rows, history, samples = march(g, [far]*g.mesh.cells, 10000, wall=["airfoil"],
                               farfield=["farfield"], far=far, order=2,
                               characteristic=True, chord=1.)
print(samples[-1])
print(convergence(samples, 100, .001, .0001))
```

### How the exterior state is formed

At every stage use the inside trace I and free stream F. The
G2-5 stencil still samples F. At a far face divide the bounded
area vector by its largest absolute component and then by its
new Euclidean length to obtain the outward unit normal n.
Apply the gas tests to both states. If all components compare
equal, including opposite signed zeros, return I with its bits
unchanged. Otherwise compute each velocity component as momentum
divided by density, q = vx nx + vy ny and a = sqrt(g p / rho)
with g = 1.4 and gas pressure p. For q_I ≥ a_I use I. For
q_I ≤ −a_I use F. In the remaining case use the normal acoustic
invariants for gamma 7/5.

```text
P = q_I + 5 a_I          M = q_F − 5 a_F
q = (P + M) / 2          a = (P − M) / 10
D = I if q ≥ 0, F otherwise
v = v_D + (q − q_D) n
r = a / a_D              r2 = r*r            r4 = r2*r2
rho = rho_D*(r4*r)       p = (rho*(a*a))/g
mx = rho*vx              my = rho*vy
E = p/(g−1) + (mx*mx + my*my)/(2*rho)
```

Round each operation in binary64, including g−1. Use literals 5 and
10 in the characteristic formulas. A zero normal, nonpositive
sound speed, nonfinite result or invalid gas state rejects the
batch. The resulting exterior trace and I supply the Rusanov
flux and speed. This local condition can still reflect disturbances.

### Interpreting the samples

The `char` and `rk2-char` arguments take the `march` and `rk2`
inputs respectively. The reply is little-endian binary64 in
the following order.

1. Final cell rows.
2. One (dt, CFL upper bound, Fx, Fy) per accepted step.
3. Endpoint Fx and Fy.
4. N+1 G2-4 residual rows, including the endpoint.

Each sample uses the spatial operator at the start of the step
(stage one in order two). At the final state the program evaluates
that operator once more without advancing. JSON includes `initial`
and `final`. Add `--history` for the N step records. Rejected
packets, numerical failures or I/O errors give exit 2. Discard
any partial output.

For a wall with bounded direction b and multiplier m, subtract
(p_F b_k)m from the restored momentum flux in direction k. Add
these contributions in face order starting at +0, for all wall
tags together. This gives the gauge pressure force exerted on
the body per unit span. With (x,y) the free-stream velocity
divided by its speed, use

```text
S  = 0.5 rho_F |v_F|² chord
CL = (Fy x − Fx y) / S
CD = (Fx x + Fy y) / S
```

The reference chord defaults to 1 and must be finite and positive.
A section coefficient requires a closed profile and the correct
chord. A zero free-stream velocity or no wall faces leaves raw
loads available with both coefficients set to JSON null. With a
wall and nonzero free-stream velocity, a scale that rounds to zero
or becomes nonfinite, even for a very small chord, rejects the run.
This inviscid calculation includes no shear or moment.

### Testing for steady flow

Supply all three monitoring options together. They require
characteristic mode and defined coefficients. The chord option
also requires characteristic mode. The check runs after all N
steps. Use 2 through N+1 trailing samples including the endpoint.
With 0 < tau < 1 and epsilon > 0, require both of these tests.

* The largest residual over all equations and samples in the
  window is at most tau times the initial maximum. An initial
  zero requires exact zeros in the window. Including all N+1
  samples prevents a pass when the initial maximum is nonzero.
* The ranges of CL and CD within the window are each at most
  epsilon.

Compare exact fractions of the stored binary64 values, including
the multiplication and both subtractions. The JSON reports
`residual_ok`, `force_ok` and their conjunction `converged`.
A valid run exits 0 even if a test is false. These thresholds
are case choices. Passing them would only show stationarity by
this diagnostic.

### Smooth refinement check

The [test](../scripts/test_su2_characteristic.py) advects density
1 + 0.2 max(0, 1 − 16 d²)⁴, where d is distance to (0.375 + 0.5 t, 0.5).
Pressure is 1/1.4 and velocity (0.5, 0). The support stays inside
the unit square with uniform characteristic far field. Use the
tensor product of five-point Gauss–Legendre rules for initial and
translated cell averages. The polynomial inside the support has
degree at most eight in each coordinate. Integration in cells cut
by the support boundary is approximate.

The [measured errors](../reviews/G2-6.tests.log) are the sums of
absolute density errors weighted by area, on a domain of area one.
The rate is log2 of the preceding error divided by the current
error, separately for each method.

| Quads | Euler time | Euler error | Rate | MUSCL + RK2 time | MUSCL + RK2 error | Rate |
|---|---:|---:|---:|---:|---:|---:|
| 32² | 0.079999999493 | 2.52608e-3 | — | 0.080000000000 | 2.08289e-4 | — |
| 64² | 0.079999999999 | 1.42236e-3 | 0.829 | 0.080000000000 | 4.32740e-5 | 2.267 |
| 128² | 0.080000000000 | 7.57135e-4 | 0.910 | 0.080000000000 | 8.35054e-6 | 2.374 |

Run n steps per n by n grid at CFL 0.4, except for 132 steps
for the finest RK2 run to account for half-step retries. Each
case uses its actual time, within 1e-8 of 0.08. The test
requires decreasing errors. These observations establish no
general order or convergence rate on a profile.

### Original NACA0012 after 10,000 steps

The [original mesh run](../reviews/G2-6.naca.log) took 86.29 s on
one CPU including import, setup and diagnostics. It reached
t = 0.10345791 with maximum CFL upper bound 0.39999999999999875.
At the endpoint the pressure coefficients were CL = 0.097919 and
CD = 0.106178. The spatial residuals were 13.283, 7.590, 9.016
and 41.624. Using the last 100 samples with tau = 0.001 and
epsilon = 0.0001 gives the following results.

| Quantity | Observed | Limit | Pass |
|---|---:|---:|---|
| Maximum residual | 46.7938 | 2.76822 | No |
| CL range | 5.373e-6 | 1e-4 | Yes |
| CD range | 3.133e-4 | 1e-4 | No |

**The flow is still transient by these criteria.** No comparison
to other codes or physical validation of these coefficients has
been performed. The [IEEE contracts](../blocks/characteristic/specs/Lib.antt)
cover the local invariant, speed, density and gauge formulas.
The choice of regime and donor, full boundary mapping, reduction,
history and convergence decisions have numerical tests. The
whole-program verdict on the executable has no semantic contract
on `main`.

## G2-7 — Local time steps for steady flow

With `--local-time` each cell uses its own time increment. **Use it
only for steady flow.** The cells have no common time, and the totals
are not conserved on the way to the steady state. Build G2-1 first.

```bash
~/.local/bin/agent-cpu --two env -u JAVA_HOME -u TR_SIGS JOBS=2 timeout --verbose -k 30 43200 bash scripts/blocks_check.sh G2-7 --warm
~/.local/bin/agent-cpu python3 -B scripts/test_su2_local.py
~/.local/bin/agent-cpu python3 -B scripts/su2_march.py --wall airfoil --farfield farfield --mach 0.8 --aoa 1.25 --characteristic --chord 1 --local-time --steps 40000 --order 1 --window 1000 --residual-tol 0.000001 --force-tol 0.000001 ../SU2_Base/QuickStart/mesh_NACA0012_inv.su2
```

The option needs `--characteristic`. In Python pass `local=True` to
`march`. The program arguments are `char-local` and `rk2-char-local`,
with the packets and reply layouts of `char` and `rk2-char`.

### Rule

Cell i takes the limit dt_i of the [G2-4 rule](#time-step) for its own
sum U_i. There is no minimum over the cells.

```text
r_i = fl(dt_i / V_i)          0 < r_i <= 1024, or the run is rejected
B_i = nextUp(fl(r_i * U_i))
```

The cap 1024 on q is the one of G2-4. It can lower the CFL number of a
cell. Stage one needs B_i ≤ C in every cell. Order two uses the same
r_i in both stages and measures U_i again at stage two. There the limit
is 1/2, because every cell starts at the target and a small growth of
a speed would break C. If stage two breaks 1/2, all dt_i are divided by
two and both stages are done again, once. A second break rejects the run.

In a record the dt slot holds the least dt_i of the step and the bound
slot holds the largest B_i of its stages. For order two
`max_cfl_upper` can be above `cfl_target`, up to 1/2. The JSON has
`local_time` true and `time` null. `min_dt` and `max_dt` are over the
least increments.

### What is proved

The [exact theorems](../blocks/local_time/specs/Exact.antt) are for one
Euler step in real numbers. If each cell meets its own CFL condition,
every new cell stays in the safe set (`local_stays`). A cell with zero
net flux keeps its state for every increment (`rest_stays`). If a
positive increment leaves a cell as it was, its net flux is zero
(`rest_balances`). So the increments do not change the steady states of
an Euler step. The [binary64 contract](../blocks/local_time/specs/Lib.antt)
covers the increment of one cell and its halving.

Not proved: a link between these theorems and a binary64 run, two
stages, MUSCL, convergence. The characteristic far field has no
`BoundaryContract`, so `local_stays` has no instance for these modes.

### Original NACA0012

Mach 0.8, incidence 1.25°, 40,000 steps, C = 0.4, one CPU.

| Quantity | Order 1 | Order 2 |
|---|---:|---:|
| CL | 0.189970 | 0.3295 |
| CD | 0.053155 | 0.0219 |
| Largest residual at the start | 2768.22 | 2768.22 |
| Largest residual at the end | 6.44e-7 | 8.01 |
| Window, samples | 1000 | 5000 |
| CL range in the window | 5.1e-8 | 8.3e-4 |
| CD range in the window | 1.1e-9 | 1.7e-4 |
| Residual tolerance, passed | 1e-6, yes | 1e-3, **no** |
| Force tolerance, passed | 1e-6, yes | 1e-3, yes |
| Time | 107.36 s | 270.75 s |

[Order one](../reviews/G2-7.naca-1.log) is steady by the diagnostic.
[Order two](../reviews/G2-7.naca-2.log) is **not**: its forces settle
but its residual stops falling and oscillates: at the end it is 1/346
of the start, and the largest in the window is 15.98, 1/173 of it. The likely cause is the Barth–Jespersen limiter, which has
a corner where it switches. That cause is not tested here. First order
smears the shocks, so its coefficients are far from those of order two.
There is no comparison with another code and no mesh refinement, so
these numbers say nothing about the accuracy on the profile.

## G2-8 — Gas guard

Without the guard, one bad state from MUSCL stops the run. With
`--guard`, a cell with a bad side state uses its average on all its
sides for that stage, so it is first order there. Build G2-1 first.

```bash
~/.local/bin/agent-cpu --two env -u JAVA_HOME -u TR_SIGS JOBS=2 timeout --verbose -k 30 43200 bash scripts/blocks_check.sh G2-8 --warm
~/.local/bin/agent-cpu python3 -B scripts/test_su2_guard.py
~/.local/bin/agent-cpu python3 -B scripts/su2_march.py --wall airfoil --farfield farfield --mach 3 --aoa 1.25 --characteristic --chord 1 --local-time --order 2 --guard --steps 20000 --window 1000 --residual-tol 0.001 --force-tol 0.001 ../SU2_Base/QuickStart/mesh_NACA0012_inv.su2
```

The option needs `--characteristic` and `--order 2`. It works with and
without `--local-time`. In Python pass `guard=True` to `march`. The
reply then has a fourth item, the list of counts. The program arguments
are `rk2-char-guard` and `rk2-char-local-guard`.

### Rule

The test is that of [D2-1](PHASE2D_REPORT.md): density in [1/16, 16],
momenta in [−64, 64], energy in [0, 1024], pressure in [1/1024, 65536],
at gamma 1.4. If all sides of a cell pass, they stay bit for bit. If one
fails, all sides take the average. At a wall the second trace copies the
new inside state. The characteristic exterior state is made afterwards,
from the new inside state. An interior face still has one flux for its
two cells, and the averages are not changed.

**The run still stops** if an average fails the test, if a number is not
finite, if an exterior state fails, or if the CFL rule refuses.

### Counts

N+1 binary64 counts stand between the endpoint force and the residual
rows. A count is the number of cells that went back to the average, over
both stages of the accepted step. The last one is for the endpoint. In
the JSON `guard` has their sum without the endpoint (`cells`), the number
of steps with a count above zero (`steps`) and the endpoint count
(`final`). Look at them: a cell in the count was first order.

### What is proved

The [contract](../blocks/physical_guard/src/lib.rt) of `select`: the four
results equal the rule of E2-2 bit for bit, and if the average satisfies
the model test, all four results satisfy it. The reading and writing of
the tables and the counts are tested, not proved.

### Original NACA0012 at Mach 3

Incidence 1.25°, order two, local time steps, C = 0.4.

| | Without the guard | With the guard |
|---|---|---|
| Result | [stops](../reviews/G2-8.naca-plain.log) before 400 steps | [20,000 steps](../reviews/G2-8.naca-guard.log) in 168.90 s |
| Steps with a guarded cell | | 17,394 |
| Sum of the counts | | 39,283, about 2 per step, of 10,216 cells |
| Largest residual, start to end | | 25768 to 1954 |
| `converged` (both tolerances 1e-3) | | **false** |

So the guard lets the run go on. It does not make it steady, and its
CL and CD are no result. At Mach 0.8 the guard was never used in 2,000
steps and [all numbers are the same](../reviews/G2-8.naca-same.log).

## G2-9 — Smooth limiter

With the limiter of Barth and Jespersen the order-two residual stops
falling. `--smooth` selects a continuous factor. Build G2-1 first.

```bash
~/.local/bin/agent-cpu --two env -u JAVA_HOME -u TR_SIGS JOBS=2 timeout --verbose -k 30 43200 bash scripts/blocks_check.sh G2-9 --warm
~/.local/bin/agent-cpu python3 -B scripts/test_su2_smooth.py
~/.local/bin/agent-cpu python3 -B scripts/su2_march.py --wall airfoil --farfield farfield --mach 0.8 --aoa 1.25 --characteristic --chord 1 --local-time --order 2 --smooth --steps 40000 --window 1000 --residual-tol 0.00001 --force-tol 0.0001 ../SU2_Base/QuickStart/mesh_NACA0012_inv.su2
```

The option needs `--characteristic` and `--order 2`. It works with and
without `--local-time` and `--guard`. In Python pass `smooth=True`. The
program arguments are `rk2-char-smooth`, `rk2-char-local-smooth`,
`rk2-char-smooth-guard` and `rk2-char-local-smooth-guard`.

### Rule

Let z be the change at a side without a limiter, and D the largest
change to a neighbour in the direction of z. If z = 0 the factor is 1.
Else with y = D/z the factor is 1 for y >= 2, and

```text
y (y + 2) / (y (y + 1) + 2)
```

below. The cell takes the least factor of its sides, for each component.
This is the function of Venkatakrishnan without his threshold, cut at
one. It has no parameter. It is continuous, with a kink at y = 2. It
limits smooth extrema also, as the old limiter does.

### What is proved

In [real numbers](../blocks/smooth_limit/specs/Exact.antt): the factor is
in [0, 1], and the limited state stays between the limits of the
neighbours. On triangles it satisfies the law `BarthLaw` of Phase 2C, so
the theorems that need only this law hold for it. In
[binary64](../blocks/smooth_limit/specs/Lib.antt): the code computes the
written formula. Not proved: a rounding bound, the law on quadrilaterals,
the loops, that a run converges, or that CL and CD are right.

### Original NACA0012, order two, local time steps

| Mach 0.8, 1.25° | Steps | Largest residual, start to end | CL | CD |
|---|---|---|---|---|
| Barth and Jespersen ([G2-7](../reviews/G2-7.naca-2.log)) | 40,000 | 2768 to 8.0 | 0.3295 | 0.0219 |
| smooth ([log](../reviews/G2-9.naca-40000.log)) | 40,000 | 2768 to 6.5e-3 | 0.32652 | 0.02278 |
| smooth ([log](../reviews/G2-9.naca-long.log)) | 100,000 | 2768 to 2.6e-8 | 0.326580 | 0.022776 |

The last run has `converged: true` with both tolerances 1e-9. It took
838.61 s on one CPU. The two limiters give different coefficients: about
1% in CL and 4% in CD. There is no comparison with another code and no
mesh refinement, so neither is known to be better.

At Mach 3 with the guard, [20,000 steps](../reviews/G2-9.naca-mach3.log)
do **not** converge: the largest residual ends at 1211. The guard acts on
3,501 cells in total, against 39,283 with the old limiter.

## Comparison with SU2 on the original NACA0012

Measured on 2027-01-02, after G2-9. It is a measurement and not a
milestone: no gate reviewed it, and it changes no status. SU2 is 8.5.0
(`54ccbeb5ef`), one process. Same mesh file, Mach 0.8, incidence 1.25°,
inviscid, slip wall, far field, unit chord. All SU2 runs reached
`rms[Rho]` below 1e-11. Settings and logs are in
[`su2_compare`](su2_compare).

| Run | CL | CD |
|---|---|---|
| **Order two**: this program, Rusanov, `--smooth` ([log](../reviews/G2-9.naca-long.log)) | 0.32658 | 0.02278 |
| SU2, JST ([log](su2_compare/jst.log)) | 0.32849 | 0.02148 |
| SU2, Roe, MUSCL, Venkatakrishnan ([log](su2_compare/roe.log)) | 0.33562 | 0.02322 |
| SU2, Roe, MUSCL, Venkatakrishnan–Wang ([log](su2_compare/roe_wang.log)) | 0.33649 | 0.02345 |
| **Order one**: this program, Rusanov ([log](../reviews/G2-7.naca-1.log)) | 0.18997 | 0.05316 |
| SU2, Lax–Friedrichs ([log](su2_compare/lax1.log)) | 0.18864 | 0.04699 |

The schemes are not the same. This program keeps one state per cell
(10,216). SU2 keeps one state per mesh point, with other fluxes and other
wall and limiter details. So equal digits are not expected. At order two
CD lies inside the range of the three SU2 runs and CL is 0.6% below the
lowest. No mesh refinement was done, so this does not show which value is
nearest to the exact one, and it proves nothing about the order.

To repeat a run, from the repository root:

```bash
R=$PWD; T=$(mktemp -d); cp docs/su2_compare/roe.cfg ../SU2_Base/QuickStart/mesh_NACA0012_inv.su2 "$T"; cd "$T"
OMPI_MCA_osc=pt2pt ~/.local/bin/agent-cpu --mpi "$R/../SU2_v850_Develop/bin/SU2_CFD" roe.cfg
```

## G2-10 — Choose the flux

The driver works with every flux of the common interface. Today there are
two: `rusanov` (the default) and `hll`. Build G2-1 first.

```bash
~/.local/bin/agent-cpu --two env -u JAVA_HOME -u TR_SIGS JOBS=2 timeout --verbose -k 30 43200 bash scripts/blocks_check.sh G2-10 --warm
~/.local/bin/agent-cpu python3 -B scripts/test_su2_flux.py
~/.local/bin/agent-cpu python3 -B scripts/su2_march.py --wall airfoil --farfield farfield --mach 0.8 --aoa 1.25 --characteristic --chord 1 --local-time --order 2 --smooth --flux hll --steps 40000 --window 1000 --residual-tol 0.0001 --force-tol 0.0001 ../SU2_Base/QuickStart/mesh_NACA0012_inv.su2
```

`--flux` works with every other option. In Python pass `flux="hll"`. In
the program the flux is an optional second argument after the mode.

### To add a flux

1. Write a library that implements `Flux` and `FluxCode` of [`blocks/interfaces`](../blocks/interfaces/src/lib.rt) with their laws. Its type must be `Copy`.
2. Add one line to the list in `main` of the [driver](../blocks/programs/physical_gas/src/main.rt) and its name to `FLUXES` in `scripts/su2_march.py`.
3. Add its scalar formula to `SCALAR` in `scripts/test_su2_flux.py`. The suite then tests it with all options.

One law, `FluxContract`, says that a flux keeps density and pressure
positive under a CFL condition. Rusanov and HLL have it. The flux of Roe
does not have it in general.

### What is proved

The proofs of the driver hold for every flux of the interface. For both
fluxes the program has no panic and no undefined behaviour. In real
numbers one first-order Euler step stays in K under its CFL condition,
for meshes and boundaries with their contracts. The wall flux and the characteristic far field of
this program have no such contract, so there is no such statement on a
run. Gamma 1.4 is still fixed in the characteristic library.

### Mesh refinement on the NACA0012

Measured on 2027-01-02. [`split.py`](refinement/split.py) cuts each
triangle into four and puts new boundary points on the exact profile and
circle. [`steady.py`](refinement/steady.py) starts each mesh from the
result of the one before. Mach 0.8, 1.25°, order two. This program: local
time steps and the smooth limiter. SU2 8.5.0: as in the comparison above.

| CL | 10,216 triangles | 40,864 | 163,456 |
|---|---|---|---|
| This program, Rusanov | 0.3266 | 0.3312 | not run |
| This program, HLL | 0.3333 | 0.3322 (1) | not run |
| SU2, JST | 0.3285 | 0.3332 | 0.3325 |
| SU2, Roe, MUSCL | 0.3356 | 0.3348 (2) | 0.3337 (3) |

| CD | 10,216 triangles | 40,864 | 163,456 |
|---|---|---|---|
| This program, Rusanov | 0.02277 | 0.02194 | not run |
| This program, HLL | 0.02245 | 0.02176 (1) | not run |
| SU2, JST | 0.02148 | 0.02159 | 0.02149 |
| SU2, Roe, MUSCL | 0.02322 | 0.02248 (2) | 0.02203 (3) |

* (1) Stopped while CL still moved by about 1e-4 in 5,000 steps.
* (2) Its residual stalls at 10^-4.5, with constant forces.
* (3) Stopped after 1,500 iterations while CL still moved by about 1e-4.

The four CL lie within 0.0090 on the first mesh and within 0.0036 on the
second one. On both meshes HLL gives a CL nearer to that of SU2 with Roe
than Rusanov does. Three meshes of SU2 and two of this program are no
proof of a limit, and no order of accuracy is measured.

On the finer mesh the residual of this program does not go to zero: with
Rusanov it stays near 0.12, with constant CL to 1e-5
([log](../reviews/G2-10.naca-rusanov.log)). With HLL it stayed near 0.03 on
the first mesh already, in a run of 100,000 steps whose log is not kept.
The run in the table is in this [log](../reviews/G2-10.naca-hll.log).

With order one SU2 (Lax–Friedrichs) gives CL 0.1886, 0.2392 and 0.2804 on
the three meshes. Settings and logs of SU2 are in
[`refinement/su2`](refinement/su2).

```bash
T=$(mktemp -d); M=../SU2_Base/QuickStart/mesh_NACA0012_inv.su2
python3 docs/refinement/split.py $M $T/fine.su2 --curve airfoil=naca:0.12 --curve farfield=circle:0,0,20 --tolerance 1e-5
~/.local/bin/agent-cpu python3 -B docs/refinement/steady.py $T/hll.json $M $T/fine.su2 --wall airfoil --farfield farfield --mach 0.8 --aoa 1.25 --set order=2 --set smooth=True --set flux=hll --residual-tol 2e-5
```
