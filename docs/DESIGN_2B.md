# Design of Phase 2B: Triangles on the Solver of Phase 1R

The rule of this phase: a mesh of triangles is a new mesh, not a new solver. Each section says what a milestone adds, what it follows in `CFD_Lean` at the pin `ae314335`, and what it leaves out.

## 1. What `B2-1` Adds: the Mesh and its Validator

**The lists.** A mesh of triangles has points, sides and faces. Side `s = 3 c + j` is side `j` of cell `c`. It goes from the point `corner[s]` to the next corner of the cell, against the clock. `face[s]` is the face of this side. `owner[f]` is the side of the owner of face `f`. `other[f]` is the side of the neighbour, or a number that is not a side: then the face is on the boundary.

**Why whole numbers.** The law `MeshContract` asks for areas that add to zero exactly, and for the exact opposite area on the two sides of a face. With any `f64` corners this is false: `x1 - x0` is rounded. So a corner is a pair of whole numbers, and one unit is `2^-20`. The differences, the products and the scale then have no rounding error. This is proved, not assumed (`width` and `area_exact`; the lemmas for one operation are in `specs/Whole.antt`). The mesh does not store areas or volumes. They come from the corners, so they cannot disagree with them.

**The validator** `check` is a loop over the sides, one over the faces and one over the cells. If it returns `true`, `MeshOk` holds, and all laws of `Mesh<2>` and `NearMesh<2>` follow. If it returns `false`, nothing is said: the validator can refuse a mesh that has the laws, for example one with a very small cell.

| `CFD_Lean` | Rattle | Status |
|---|---|---|
| `Exec/FixedMesh.lean`, `decode?`: each index is in range, owner and neighbour are different cells, each volume passes a test | `sizes`, `side_drawn`, `side_known`, `face_joined`, `all_wide` | changed: it tests more. It also ties sides to faces, and the direction of the neighbour |
| `CaseFile/Indexed.lean`: the volumes and the areas are data. The guide says: closure, and agreement of polygon, volume and area, are the case author's responsibility | volumes and areas are computed from the corners; closure is a theorem | changed: here the validator is responsible |
| owner and neighbour are different cells | the two sides of a face are different sides | changed: the laws need only different sides. Two sides of one cell cannot pass, because the neighbour side must go the other way round and the cell must have a positive area; this remark is not a theorem here |
| cells with three or more vertices | three | left out: other polygons |
| any finite coordinate and area | corners on multiples of `2^-20`, from `0` to `2^20`; each side at most `1` in `x` and in `y`; cell area from `1/1024` to `1024` | changed: the limits of the interface (`AreaOk`, `WidthOk`) and of the exact numbers. Some other meshes fit after a move and a scale by a power of two: then every side must be at most `1`, every cell area at least `1/1024`, and every corner on a multiple of `2^-20`. The largest cell area with such sides is `1/2`, so the areas of the cells may differ by a factor of at most `512` |
| faces first, then boundary faces | one list of faces | changed: the caller chooses the order. The sum of a cell goes over its three sides in the order `j = 0, 1, 2` |
| `Contracts/IndexedBalance.lean`: the balance of a step on indexed records | `SidesCount` for `triangles`; the balance is the theorem of `R1-3` for every mesh | followed |
| `benchmarks/ReviewCases/OrientedTriangles.lean`, `triangle_closes`: the area vectors of a triangle add to zero, in rational numbers | `closed`, for the `f64` areas that the code uses | followed, and tied to the code |

**What the validator does not say.** It does not test that two cells do not overlap. It does not test that a boundary face has no other boundary face on the same place, so a crack in the mesh passes as two boundaries. The conservation laws hold also for such meshes; the picture is wrong.

**Lines that changed in the interfaces and in the solver for this milestone: 0.**

## 2. What `B2-2` Adds: the Gas on Triangles

Only a program and its tables. The gas, the flux, the boundary, the time method and the solver are those of Phases 1R and 2A.

**The scale.** The case `fixed-euler-triangles` has areas with a component `2`, and the interface allows at most `1` (`AreaOk`). The limit is a law of every mesh, so it also holds when a run only compares numbers. The way out changes no interface: all lengths and the time step are times `1/2`. Then the areas are times `1/2` and the measures times `1/4`. The new cell is `u - (dt / V) R`. `dt / V` is times `2`, and `R` is times `1/2`. All factors are powers of two, so no digit changes, if no number is too small or too large for `f64`.

| `CFD_Lean` | Rattle | Status |
|---|---|---|
| `cases/fixed-euler-triangles.json` | `pair` in `triangles_gas`, with lengths and time step times `1/2` | followed, bit by bit |
| `boundary_condition`: `copy-owner` | `Constant { edge: Outflow {} }`: outside is the state of the owner | followed |
| `Exec/FixedMesh.lean`, `advance`: `u - (dt / V) R` | `quotient_ieee` (`R1-2`) | followed, bit by bit |
| `scatter`: a loop over the faces adds to the owner and subtracts from the neighbour | a loop over the three sides of a cell | changed: the same terms; the last one is the same, so the bits are too |
| the volumes and areas of the file | computed from the corners | changed: the same numbers in these cases |
| `"policy": "fixed"` | `Fixed` | followed |
| `"policy": "adaptive"` | not here | left out: the other cases with triangles do not need it |
| `cases/fixed-scalar-triangles.json` (advection), `cases/hll-burgers-indexed-triangles.json` | not here | left out: both have a `prescribed` boundary, with one number for each face. There is no such boundary block here |

**Lines that changed in the interfaces and in the solver for this milestone: 0.**

## 3. What `B2-3` Adds: Positivity, Conservation and Rounding on Triangles

**What came for nothing.** `safe_step` of `R1-4` speaks about every mesh with the laws `NearMesh`. `B2-1` proved these laws for triangles. So for the gas with Rusanov on triangles, the theorem needs no new proof: `gas_step` calls `all_ok` and `safe_step`, and its contract writes down what they give for this scheme. The new proofs are about the program only: its loop, and the values of `gamma`.

**Two different questions, two runs.** The owner asked to keep them apart.

| Question | Run | Answer |
|---|---|---|
| Are the numbers those of `CFD_Lean`? | `B2-2`: `fixed-euler-triangles`, one step with the time step of the case | yes, bit by bit |
| Is each new cell in `K` by a theorem? | `B2-3`: the same mesh and the same first cells, a quarter of the time step, 8 steps; and `euler2d-triangles`, 16 steps | yes, if the tests of `safe_step` pass; in these runs they pass |

The runs of `B2-3` also end with the bits of `fv2d`. So for them both answers hold for the same numbers.

**Why the time step of the case is too large.** The test of `safe_step` asks that `dt` times the sum of the speeds of the sides of a cell is at most `0.9999999` times its measure. For Rusanov the exact theorem allows `2` times the measure (the rate is one half of the speed). The test keeps the other half as room for the rounding.

| Case | `dt` times the sum of the speeds, over the measure, the largest value over the cells | Test |
|---|---|---|
| `fixed-euler-triangles`, its time step | about `2.21` | refused; the exact theorem does not cover it either |
| half of this time step | about `1.11` at the start | refused; the exact theorem covers it |
| a quarter of this time step | about `0.55` to `0.57` | passes |
| `euler2d-triangles` | from about `0.39` to `0.66` | passes |

These numbers are computed by hand (a script outside the repository). The program tests only that the runs in the lines 3 and 4 pass, and that the run in line 1 does not.

**Conservation.** Two statements, both from Phase 1R:

1. In exact numbers: the total of each component changes only by what leaves through the boundary faces (`balance` of `ExactScheme`, `R1-3`). It holds for `Parts` with the mesh `Triangles`, because `Triangles` is a `Mesh<2>`. The program asks for this trait with two time methods, forward Euler and SSP-RK3.
2. In `f64` (`TotalsNear`, `R1-4`): after one step the total differs from the old total minus `dt` times the `f64` fluxes of the boundary faces by at most `(size + ratio) 2^-44` for each unit of area. Interior faces do not appear: what leaves one cell enters the other.

| | `size` | `gas_ratio` | Bound of the total for each unit of area |
|---|---|---|---|
| density | `16` | `17 + 16 = 33` | `49 * 2^-44` |
| each momentum | `64` | `720 + 64 = 784` | `848 * 2^-44` |
| energy | `1024` | `17409 + 1024 = 18433` | `19457 * 2^-44` |

**Lines that changed in the interfaces and in the solver for this milestone: 0.**

## 4. MUSCL on Triangles: Analysis Only (`B2-4`)

This section is reviewed together with `B2-5`: a milestone without code cannot move a cell of `docs/BLOCKS.md`, and `docs/PROCESS.md` asks for one.

MUSCL is second order in space: each cell gets a slope, so the states at its sides differ from the state of the cell. There is no code and no machine-checked theorem in this section. The algebra is done by hand. Names of Rattle files are given where a statement is proved there.

### 4.1 What the present law asks

`Pairs<2>` (`blocks/interfaces`) says that the sides of a cell come in pairs. Its law `PairsContract` has these fields:

| Field | Meaning | On a triangle |
|---|---|---|
| `sides` | the number of sides is two times the number of pairs | false: `3` is odd |
| `opposite` | the area of the second side of a pair is the opposite of the first one | false: no two sides of a triangle are parallel |
| `at_first`, `at_second` | each face knows its direction and whether it is ahead of its owner | no meaning without pairs |

So no `impl` of `Pairs` for `Triangles` can exist. Also a cell with four sides fails, if it is not a parallelogram.

Three things use the pairs:

1. **The mean.** The two states of a pair are `u + d` and `u - d`, so their mean is `u` (`MeanIs`).
2. **The proof of positivity.** `pair_cone` (`blocks/theory/specs/Exact/Halves.antt`) cuts the part of the cell for one pair into two halves, one for each state. The inner face between them has the area of the side.
3. **The slope.** `Slope` takes three values on a line: behind, here, ahead (`shift back fwd a b c`). A triangle has no cell behind and ahead.

### 4.2 The law that a triangle needs

Take one cell with measure `V`, old state `u`, sides `j = 0 … n-1`, areas `a_j` seen from the cell (they add to zero), the state `w_j` on the inner side of side `j`, and the flux `H`. The law has two parts.

- **Weights:** `t_j > 0`, the `t_j` add to `1`, and the sum of `t_j w_j` is `u`.
- **Inner areas:** for each two sides an area `b_jk` with `b_kj = - b_jk`, and for each `j`: `a_j` plus the sum over `k` of `b_jk` is zero.

Then the new cell is a sum of `n` small first-order steps. Each inner face is used two times with opposite signs, so the inner fluxes add to zero:

`V v = sum over j of [ t_j V w_j - dt ( H(a_j; w_j, outside) + sum over k of H(b_jk; w_j, w_k) ) ]`

Each bracket is a first-order step of a closed cell with measure `t_j V`. So `v` is in `K` if all `w_j` and the states outside are in `K`, and for each `j`:

`dt ( rate(a_j) + sum over k of rate(b_jk) ) <= t_j V`

| Mesh | Weights | Inner areas |
|---|---|---|
| pairs (what we have) | half of the part of the pair | `b = - a_j` between the two sides of a pair, zero for all others. This gives the condition `2 dt (rate + inner) <= part` of `halves_stay` |
| triangle | `1/3` each | `b_jk = (a_k - a_j) / 3` |

**Check for the triangle.** `b_kj = - b_jk` is clear. For the closure: `a_j + (a_k - a_j)/3 + (a_l - a_j)/3 = (a_j + a_k + a_l)/3 = 0`. There is also a picture: join the centre of gravity with the three corners. The cell falls into three small triangles, each with measure `V/3`. The inner areas are those of the three lines to the corners.

**The weights.** With one gradient `G` for the cell and the states taken at the middles of the sides, `w_j = u + G . (m_j - x)`. The three middles have the mean `x`, the centre of gravity. So the mean of the `w_j` is `u`, for every `G`. A limiter that multiplies `G` by one number keeps this. A limiter with a different number for each side does not, so it cannot be used without a correction.

### 4.3 The price: the time step

Take an equilateral triangle with side `L` and one wave speed `s` everywhere. The rate of Rusanov for the gas is `s/2` times the length of the area. (For Burgers it is `s` times the length: then the two numbers in the table are halved, and their ratio stays.) The inner areas have the length `L / sqrt(3)`, about `0.577 L`.

| | Condition | `dt s L / V` is at most |
|---|---|---|
| first order | `dt * 3 * (s/2) L <= V` | `0.667` |
| MUSCL with the law above | `dt * (s/2) (L + 2 * 0.577 L) <= V/3` | `0.309` |

So the step of the theorem is about `2.2` times smaller. Flat triangles are worse, because their inner areas are long against their shortest side.

### 4.4 What the gradient and the limiter must do

- **Gradient.** It comes from the three neighbours, for example by least squares: two unknowns and three differences. It needs the places of the centres of gravity, and an outside state at the boundary. It fails if the three differences of place lie on one line.
- **Limiter for one number (Burgers).** Barth-Jespersen takes one factor from `0` to `1` for the cell, so that each `w_j` stays between the smallest and the largest value of the cell and its neighbours. Then each `w_j` is in the interval `K`, by the convexity of the interval.
- **The gas.** Limits for each component do not keep the pressure positive. Two ways: test each `w_j` at run time, as the solver does for the slopes of `A2-5`; or pull all three `w_j` towards `u` with one factor until they are in `K`. The factor exists, because `u` is in `K` and `K` is open and convex.
- **Rounding.** The centre of gravity has a division by `3`. The vector from the centre to the middle of side `AB` is `((A - C) + (B - C)) / 6`: the sum is exact in the units of `2^-20`, the division is not. So the mean of the three `f64` states is not exactly `u`. Also in `A2-5` no theorem ties the `f64` states of second order to the exact ones.

### 4.5 What `CFD_Lean` has at the pin

| `CFD_Lean` | What it says for triangles |
|---|---|
| `Exec/FV/Contracts/Blocks/HO/Interfaces.lean`, `ReconstructionContract`: weights not negative, sum `1`, mean equal to `u`, all samples in `K`. These are four of its seven fields; the others are about the points on a face | the part "Weights" above is a case of these four |
| the same file, `SubcellPartitionContract`: transfers between the samples of a cell, and the areas around each sample add to zero | the part "Inner areas" above is a case of it, with one group |
| the instances of these two contracts: periodic lines and Cartesian grids | none for triangles |
| `Exec/FV/Reconstruction2D.lean`, `barthJespersen`: a gradient from two differences and one factor from four faces, on a periodic grid of parallelograms | the idea can be used again; the code cannot |
| indexed meshes in `fv2d` | `scheme.reconstruction` can only be `"first-order"` (`docs/guides/case-files.md`). So there are no reference numbers for MUSCL on triangles |

### 4.6 What would change here

| Block | Change |
|---|---|
| the solver, the time loop, the fluxes, the models, `Triangles` | none expected: the solver takes any `Traces` |
| `blocks/interfaces` | one new trait for a mesh with weights and inner areas. `Pairs` can stay as it is |
| `blocks/theory` | one new theorem, the law of 4.2, with the steps of `pair_cone` for `n` states in place of two |
| a new library | gradient, limiter, an `impl` of `Traces` |

The new trait is an exception to "no change", because it is a new law of the interface. It adds text and changes no line that exists.

**Two ways for the owner, for a later phase:**

1. The law and the theorem first, for Burgers with Barth-Jespersen, without reference numbers from `CFD_Lean`. The author would choose this one: the law covers the pairs too, and it is the hard part.
2. Wait until `CFD_Lean` has MUSCL on indexed meshes, and then follow it with equal numbers.

**Lines that changed in the interfaces and in the solver for this milestone: 0.**

## 5. What `B2-5` Adds: a Whole Program on Triangles

`run_triangles` has a contract on its exit code. The scheme is written out in its specs (`gas_rules`): the mesh from its lists, the flux of Rusanov, the cells next to each face, forward Euler, a fixed time step. Code `0` means, for each of the three runs:

1. the lists of the mesh have the conditions of the validator (`MeshOk`), so all laws of a mesh hold;
2. the written steps lead from the first table to the last one, bit by bit, in the given number of steps, at the given end time;
3. every state on the way is in `K`: positive density and positive internal energy.

| Run | Steps | Lists |
|---|---|---|
| `FullStep`: `fixed-euler-triangles`, lengths and time step times `1/2` | 1 | written in the specs |
| `QuarterStep`: the same mesh and first cells, a quarter of the time step | 8 | written in the specs |
| `UnevenRun`: `euler2d-triangles` | 16 | `uneven_x` and the others of `blocks/cases2_triangles` |

Point 3 is a test at run time of each state (`reaches`, `R1-7`), not a theorem from the start. `B2-3` has the theorem for one step.

`CFD_Lean` has no contract on the exit code of `fv2d`. The formulas follow it as sections 1 and 2 say.

**Lines that changed in the interfaces and in the solver for this milestone: 0.**
