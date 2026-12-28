# Design of Phase 2A: 2D on the Solver of Phase 1R

The rule of this phase: 2D is a new mesh and a new model, not a new solver. Each section says what a milestone adds, what it follows in `CFD_Lean` at the pin `ae314335`, and what it leaves out.

## 1. What `A2-1` Adds: the Grid, the Rates of the Cells, Burgers

**The grid** (`blocks/meshes/grid`) is made of two directions. A direction (`Way`) says for each cell which cell is the next one and which face is behind it. A ring has no end faces. An open direction has one end face for each row or column. One theorem (`crossed_mesh`) takes the laws of two directions and gives the laws of the mesh. So the proof of a row and the proof of a column are the same proof, and an open side needs no new proof.

**The step rate** (`blocks/rates`) is a new `Pace`: the largest rate of the cells. The rate of a cell is the sum of the speeds of its sides over two times its measure. The code asks only for a `NearMesh`; it does not know that the mesh is a grid.

**Burgers in 2D** (`blocks/models/burgers2`): the flux through an area `(a1, a2)` is that of Burgers on a line with the area `a1 + a2`. The laws are those of the line at this area.

| `CFD_Lean` | Rattle | Status |
|---|---|---|
| `Exec/PeriodicMesh2D.lean`: `N x N` cells of width `1/N` | `Grid`: `nx` columns, `ny` rows, widths `hx`, `hy` at run time | changed: more general. With `nx = ny = 16` and `hx = hy = 1/16` the measures and the areas are the same numbers |
| `interior`: first the faces across the rows, then those across the columns, each with its owner, its neighbour and its area | the same numbers and the same direction; the area `(q, -(s q))` is `(hy, -0)` | followed |
| `boundary`: empty | end faces of the open rows and columns | changed: an open side is possible; `A2-3` needs it |
| the shear `s` | not here | left out: the cells are rectangles. The solver and the laws of a mesh do not need rectangles; a sheared grid would be another `impl` of `Mesh<2>` |
| `2 <= N` | `1 <= nx`, `1 <= ny` | changed: a ring of one cell is allowed, as on the line (`R1-2`) |
| `centers`, `midpoints`, `scaleSquared` | not here | left out: first order does not need them; `A2-5` says what second order needs |
| `Exec/FV/Contracts/Periodic2DBalance.lean`: measures are positive, the areas of a cell add to zero, what one cell loses another one gets | `MeshContract`, `SidesCount` for `Grid`; the balance of the step is the theorem of `R1-3` for every mesh | followed |
| `Exec/FV/CellRates.lean`: rate of a cell, step = CFL number / largest rate | `CellRates` in `Cfl` with length `1` | followed, bit by bit in the reference case. `CFD_Lean` rejects a bad rate at each face and each cell; here `Cfl` rejects a largest rate below `0` or above `2^42` |
| sum over all faces, in the order of their numbers | sum over the four sides of a cell, in the order of `ByFace` | changed: for each cell the same numbers are added. Only the first two (the faces of the row) can be in another order, and this does not change the bits; `SidesCount` is the theorem that the exact sums are equal |
| Burgers in 2D: flux `(u^2/2, u^2/2)` | `Burgers2` | followed, bit by bit |

**Lines that changed in the interfaces and in the solver for this milestone: 0.**

## 2. What `A2-2` Adds: the Gas in 2D

`GasPlane` (`blocks/models/gas2`) is a model with four components and two directions. The hard part, the split of one cell into two halves (`Half`), was already written in `R1-1` with two momenta. So the laws of `K` in 2D are short: the 1D gas is the same split with the second momentum equal to zero.

| `CFD_Lean` (`Exec/Euler2D.lean`, `Exec/FV/Contracts/Blocks/Instances/Euler2D.lean`) | Rattle | Status |
|---|---|---|
| state: density, two momenta, energy | the same order | followed |
| pressure `(gamma - 1) (E - (m1^2 + m2^2) / (2 rho))` | `press2` | followed, bit by bit in the reference case |
| flux through `(a1, a2)`: momentum through the area, then the velocity, then the four fluxes | `plane_flux` | followed, bit by bit in the reference case |
| wave speed `abs(v.a) + c * length`, with `length = sqrt(a1^2 + a2^2)` | `plane_wave`; the length is not below `0.4 (abs(a1) + abs(a2) + max)` | changed: for numbers below about `2^-511` the squares lose bits in `f64`, and below about `2^-538` they are zero; then the wave speed would be too small. A `Grid` has `hx, hy >= 2^-10` (`GridOk`), so there the square root is the larger number and the bits are the same |
| `K`: positive density and positive pressure | `Gas2`: positive density and positive internal energy | changed in form only: for `gamma > 1` the two say the same |
| `euler2D_modelContract`, the operations on states | `Model` works on the numbers of a cell; there is no type of states with its own operations | left out: nothing to prove |
| `euler2D_modelContract`, `K` is convex (`euler2D_domain_convex`) | `gas2_safe` in `gas2_model.safe`: the laws of `K` and of its cone | changed: the cone form gives the convex sum and also the limits (`R1-1`) |
| `euler2D_modelContract`, the flux is additive in the area | `gas2_model.flux_add` | followed |
| no such field | `gas2_model.once`: `K u` has at most one proof | added: Rattle needs it, because the exact flux takes a proof of `K u` |
| `euler2D_internalEnergy_concave` | not here | left out: the cone of `R1-1` (density times energy minus the squares) gives the same result for the scheme |
| `euler2DSplitRate`: the speed over 2 | `rusanov_rate half` in `rusanov_contract` | followed |
| the case of a zero area, a separate part of the proof | the laws of `gas2_waves` hold for every area | changed: no separate case |
| `euler2D_fluxContract`: Rusanov for this gas, `central = 1/2` | `rusanov_contract` of `R1-1` with the two laws of the model | changed: no new proof for the flux |
| step size: CFL number over the largest rate of the cells | `Cfl` with `CellRates` | followed |
| any `f64` state may start a run; a bad state gives a NaN | a run-time test of the box before each stage | changed: the run stops with an error code |

**Lines that changed in the interfaces and in the solver for this milestone: 0.**

## 3. What `A2-3` Adds: Solid Walls

`Wall` (`blocks/boundaries/wall`) gives the state outside of an end face: the mirror image of the cell. Rusanov then does the rest. Nothing in the solver knows that a wall is there.

| `CFD_Lean` (`Exec/FV/Contracts/EulerBoundary/Wall.lean`) | Rattle | Status |
|---|---|---|
| `reflectedState`: the momentum loses two times its part through the area; needs `abs(a)^2` and a division | `mirror`: the sign of one momentum changes | changed: for an area along the grid the two are the same state. Without the division every `f64` cell has an exact mirror image, so the wall adds no rounding |
| `WallRealization.reflectedRusanov`: Rusanov with the mirror image | `Constant<Wall>` with `Rusanov` | followed for walls along the grid |
| `WallRealization.pressure`: the flux is only the pressure of the cell | not here | left out: it is a flux and not a state outside; the interface `Boundary` gives states |
| `BoundaryContract.inK`: the outer state is in `K` | the law `Keeps` | followed, for the gas with Rusanov |
| `reflectedWall` has no mass and no energy | `closed_x`, `closed_y` | followed |
| `reflectedWall_eq_rusanov`, with `reflectedPressure`: the momentum part is the pressure of the cell plus a term with the momentum through the wall | the flux code of Rusanov computes the same sum from the two states | the mass and energy parts are followed (`closed_x`, `closed_y`); the formula of the momentum part is left out: no theorem of this phase needs it |
| `reflectedEndpoint_eq_owner`: the wave speed outside is that of the cell | not here | left out: Rusanov takes the larger of the two, so the proof does not need that they are equal |
| `pressureWall_eq_physical`, `pressureWall_reverse`, `pressureWall_agrees_M4` | not here | left out with `WallRealization.pressure` |
| `reflectedState_involutive`, entropy at the wall | not here | left out: no theorem of this phase needs them |
| `Policy.symmetry` | the same `Wall` | followed: for this gas a symmetry plane and a wall are the same |
| `Policy.openBoundary` with a given outer state, `farField` | not here | left out: no case of this phase needs a given outer state. Free outflow (`Outflow`, outside is as inside) is from `R1-2` |
| a case with a wall in `cases/` | none at the pin | no reference table; the test is the ring with the mirror image |

**Lines that changed in the interfaces and in the solver for this milestone: 0.**

## 4. What `A2-4` Adds: Positivity and Rounding in 2D

**What came for nothing.** The theorem of `safe_step`, the bounds of the sums, the bounds for Rusanov, the lanes and the boundary are those of `R1-4` and `R1-6`. They speak about any model, any number of directions `D` and any mesh. No line of them changed. In the 1D gas one word is new: `pub` before the lemma `root_sq_near` (`blocks/models/gas/specs/Lemmas/Wave.antt`), so that the 2D proof can use it.

**What had to be new.** Only the model knows its flux. So each new model must prove two laws:

1. `ModelNear`: the `f64` flux is near the exact flux, and the exact flux is not larger than `ratio` times the wave speed.
2. `Lands`: the goal set has room for the margin.

| New lines | `burgers2` | `gas2` |
|---|---|---|
| all lines of this milestone, without the program and the negative tests | 266 | 1110 |
| code that runs (the function `limit`) | 4 | 4 |

Lines of `BUILD.bazel` are not counted. The counts are those of the implementation commit of this milestone. No check tests them.

**Why the gas needs so many lines.** The flux in 2D has other formulas than in 1D: two momenta, a velocity through a slanted area, and the length of the area under a root. Each `f64` operation of these formulas needs its own bound. The proof has the same steps as the 1D proof, but not the same text.

| | `size` | `ratio` of the model | error of the model |
|---|---|---|---|
| Burgers | `1024` | as in 1D | `2^-31` |
| gas, density | `16` | `17` | `2^-45` |
| gas, each momentum | `64` | `720` | `2^-35` |
| gas, energy | `1024` | `17409` | `2^-26` |

**Lines that changed in the interfaces and in the solver for this milestone: 0.**

## 5. What `A2-5` Adds: Second Order in 2D, and HLL for the Gas

For each piece: does it work in 2D with no new proof, with a few, or not?

| Piece | New proofs | Why |
|---|---|---|
| SSP-RK2 | none | the method knows only cells and one Euler step |
| MUSCL with minmod (`Sloped<Minmod>`) | none for the reconstruction; a few for the grid (86 lines of definitions and proofs in `Pairs.antt`, 64 lines around it) | the reconstruction works on pairs of opposite sides. The grid must prove which sides are opposite (`PairsContract`) |
| the order of the sides of `CFD_Lean` with slopes | none; 57 lines of code and definitions (`Paired`) | the law of pairs needs the simple order. The adapter takes the slopes on the grid with this order |
| HLL for Burgers | none in this milestone | `A2-1` has the signals: they are those of the line |
| HLL for the gas | 67 lines for the exact law, 145 lines for the proofs of the `f64` signals, 68 lines around them | each model must prove that its own signals bound its waves. The formulas are new in 2D |
| HLL with the wall | 10 lines | the good states are the same as for Rusanov |
| slopes without a limiter | does not match `CFD_Lean` | see the table below |

The counts are those of the implementation commit of this milestone, without the negative tests and `BUILD.bazel`. No check tests them.

| `CFD_Lean` | Rattle | Status |
|---|---|---|
| `Exec/FV/Reconstruction2D.lean`, `directional`: in each direction the slope from the cell before and the cell after, with a limiter | `Sloped<Minmod>` with the pairs of the grid | followed, bit by bit in two runs |
| the same file, limiter `none`: a gradient from all neighbours (`rawGradient`, `solve`) | not here | left out: another formula. `Sloped<Unlimited>` works on a grid, but its bits are not those of `CFD_Lean` |
| `ReconstructionContract`, `SubcellPartitionContract`, `FaceQuadrature` | the contracts of `R1-5` | no change in 2D: `docs/DESIGN_1R.md` has the row of each field |
| `directional_muscl_midpoints` (`Contracts/Blocks/HO/MUSCL.lean`): the slope is moved to the middle of the face with `centers` and `midpoints` | half of the difference, as on the line | changed: on equal rectangles it is the same number |
| `fromSignals` of `BurgersHLL.lean`, normal `a1 + a2` | `Hll<Burgers2>` | followed, bit by bit in one run; there all lengths and times are two times as large, because of the smallest volume of the grid |
| rate of a cell with HLL: the full sum of the speeds | `CellRates`: half of the sum | changed: the CFL number is half as large for the same step |
| HLL for the gas in 2D | `Hll<GasPlane>` | not in `CFD_Lean` at the pin; no reference |

**Lines that changed in the interfaces and in the solver for this milestone: 0.**

## 6. What `A2-6` Adds: Lanes along the Rows

The number of a face goes along the rows of the grid: face `c` and face `c + 1` are neighbours in a row, in both directions of the areas. There are three limits. The last face of a row is followed by the first face of the next row. A group of 4 can hold faces of both directions (for example on a grid of 1 x 2 cells). The end faces of open rows are one for each row, so they go down the first column. The solver of `R1-6` computes the fluxes of 4 faces with numbers one after the other. So on a grid the lanes go along the rows. No text and no proof had to change.

What does not use lanes: the sum of the fluxes of each cell, the new values, the rates of the cells and the tests of the numbers of a mesh. They are loops cell by cell. The solver also fills the lanes one number at a time from the cells, because the neighbour of a cell comes from the mesh.

**Times.** `scripts/blocks_time2.sh` measures three grids. Each program does the same number of cell updates (`2^16` cells times 32 steps, 3 stages). There is no limit. The owner decided on 2026-12-27 that speed does not matter in this phase.

**Lines that changed in the interfaces and in the solver for this milestone: 0.**

## 7. What `A2-7` Adds: Whole Programs in 2D

The contract of a program needs the formulas of the whole scheme. `blocks/plane_rules` writes them for a square grid. The solver does not know this text: its contract speaks about any flux, mesh and time method. Rattle checks that the formulas of the blocks, put together, are this text.

`Reaches` is that of `R1-7`: the same definition for one and for two dimensions. So "every state is in `K`" needed no new proof.

**Lines that changed in the interfaces and in the solver for this milestone: 0.**
