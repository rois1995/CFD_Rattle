# Design of Phase 2C: Second Order (MUSCL) on Triangles

The rule of this phase: second order on triangles is a new kind of states at the faces, not a new solver. Each section says what a milestone adds, what it follows in `CFD_Lean` at the pin `ae314335`, and what it leaves out. The analysis that this phase starts from is section 4 of [`DESIGN_2B.md`](DESIGN_2B.md).

## 1. What `C2-1` Adds: the Exact Theorem

**The cut.** A cell with `n` sides is cut into `n` parts, one for each side. Part `j` has the state `w_j` of its side. Between the parts `j` and `k` there is an inner face with the area `b_jk = -b_kj`. Each part is closed: `a_j + sum over k of b_jk = 0`. The new cell is then a sum of `n` steps of first order, one for each part (`split_stays`). The fluxes of the inner faces go out: each one is there two times, with opposite signs. This needs no order of the sides. For each two sides the proof takes the mean of the flux seen from `j` and the flux seen from `k`.

**Equal shares.** With the weight `1/n` for each part and `b_jk = (a_k - a_j) / n`, the law of the cut holds for **every** mesh with `MeshContract` (`even_split`). So `Mesh` needs no new law. Section 4.6 of `DESIGN_2B.md` expected a new trait in the interfaces. It is not necessary.

**The states on triangles.** Each cell has one gradient and one factor for each component. The state at a side is `u + factor * (gradient . (middle of the side - centre of gravity))`. The mean of the three states is `u`, for every gradient and every factor (`tilt_mean`).

**What the gradient must do.** If it is the slope of the plane through the values at three centres that do not lie on one line (turned against the clock), and the values are those of a linear field, then it is the slope of the field. If the value of the cell is also that of the field at its centre, then with the factor `1` the state at each side is the value of the field there (`linear_kept`). This is the exact statement behind "second order". It is not a theorem about the order of accuracy of a run.

**What the factor must do.** `BarthLaw` says it: the factor is not above a number that keeps the state of the side between the limits. `BarthFactor` defines the factor of Barth and Jespersen: the smallest of three numbers, one for each side. Each number is `min 1 (quotient)` for the smallest or the largest value of the cell and of what is behind its sides (`Candidate`). `candidate_fits` proves that such a number is not below `0` and fits, and `barth_law` that the factor has `BarthLaw`.

| `CFD_Lean` | Rattle | Status |
|---|---|---|
| `Contracts/Blocks/HO/Interfaces.lean`, `ReconstructionContract`: weights not negative with sum `1` (`weights_nonneg`, `weights_sum`), mean equal to `u` (`mean`), samples in `K` (`samples_mem`) | `SplitContract` (`weight_nonneg`, `weights`), `MeanIs`, the field `in_K` of `TiltStep` | followed |
| the same contract, `selected`: the sample of a cell at a face is the state that the face uses | `SidesAre`; `side_is` proves it for triangles | followed |
| the same contract, `count_pos`, `multipliers_nonneg`: points on a face and their weights | none | left out: here a face has one point, with the weight `1` |
| the same file, `SubcellPartitionContract`: transfers between the samples; the areas around each sample add to zero (`closed`) | `SplitContract`: `turned`, `closed` | followed for one group of transfers; the transfers are given as areas `b_jk` for each two sides |
| the same contract, `auxiliary_nonneg`, `same_multiplier`: the multipliers of the transfers | none | left out: there are no multipliers; the size of a transfer is in its area |
| the same contract, `zero_weight`: a part with weight `0` has no transfers | none | left out: the proof does not need it, because the condition on the step holds for each part, also for one with weight `0` |
| instances for periodic lines and Cartesian grids | `even_split`: every mesh with `MeshContract` | changed: more general in the mesh, with equal weights only |
| `Exec/PeriodicMUSCL.lean`, `solve`: a gradient from two differences | `PlaneOf`: two equations, no division | followed as a law; the code comes in `C2-2` |
| the same file, `candidate`: `min 1 ((hi - u) / d)` or `min 1 ((lo - u) / d)` | `Candidate`, `candidate_fits`, `Fits`, `smaller_fits` | followed as a definition in exact numbers; the code comes in `C2-2` |
| `Exec/FV/Reconstruction2D.lean`, `barthJespersen`: one factor for each scalar, from four faces of a periodic grid of parallelograms | `BarthFactor`: one factor for each component, from three sides of any triangle; behind an open side there is the state of the boundary | changed: the mesh |

**The price.** The condition on the step is `dt * (rate of the face + rates of the inner faces of this part) <= V / 3`. For equal triangles with one wave speed it is about `2.2` times smaller than in first order (section 4.3 of `DESIGN_2B.md`).

**Lines that changed in the interfaces, in the solver and in the closed libraries for this milestone: 0.**

## 2. What `C2-2` Adds: the Code

**One more kind of states.** `Tilted { edge }` is an instance of `Traces`, as `Constant` and `Sloped` are. The solver, the time loop, the fluxes and the models take it with no change.

**All lengths without error.** The corners are whole numbers of units (`B2-1`). The code never needs the centre of gravity itself. It uses two differences that are whole numbers, so `f64` has no rounding error in them:

- the **arm** of a side with the ends `A`, `B` and the third corner `P`: `(A - P) - (P - B)`. It is six times the way from the centre of gravity to the middle of the side (`arm_exact`);
- the **reach** of a side: `Q - P`, where `Q` is the third corner of the cell behind. It is three times the way between the two centres of gravity (`reach_exact`).

**The gradient.** It is that of the plane through the values behind the three sides, at the three centres behind the sides. The value of the cell itself is not used for the gradient. On most meshes the three points go around the cell against the clock. On a valid mesh they can also lie on one line or go with the clock. If the cross product `det` of the ways between the reaches is below `1`, the gradient is `0`: this cell is then of first order. That is safe, because the theorem of section 1 holds for every gradient. So there is no division by zero, on any mesh.

**The factor 3 and the factor 6.** The gradient comes out for lengths times `3`. The arm is times `6`. So the change at a side is `(gradient . arm) * 0.5` (`rise_is`).

**Boundary sides.** What is behind is the state of the boundary block. Its place is the centre mirrored at the middle of the side: `2 (middle - centre)`, which is times three the same number as the arm. At the boundary face itself the outer state gets no gradient.

**The limiter.** For each side the factor is `up / d` if `up < d`, `down / d` if `d < down`, else `1`. `up` is the largest of `0` and the three differences from the cell, `down` the smallest. The factor of the cell is the smallest of the three. `fit_is` proves in exact numbers that these three branches fit in the sense of `C2-1`.

| `CFD_Lean` | Rattle | Status |
|---|---|---|
| `Exec/PeriodicMUSCL.lean`, `solve`: the gradient from two differences by Cramer's rule | `plane` | followed in the formula, with another order of the factors; changed: a test of `det` before the division |
| `Exec/FV/Reconstruction2D.lean`, `rawGradient`: the differences are from the cell to two neighbours | `plane` with the differences between the three cells behind the sides | changed: on triangles all three neighbours have the same rank, and no choice of two is needed |
| `Exec/PeriodicMUSCL.lean`, `minScalar`, `minFour`, `maxFour` | `smaller`, `larger`, a chain from `0` | changed: three neighbours; differences from the cell and not the values |
| the same file, `candidate`: `min 1 ((hi - u) / d)` for `0 < d`, `min 1 ((lo - u) / d)` for `d < 0` | `fit` | changed: the test `up < d` comes before the division, so the quotient is made only if it is below `1`, and it cannot overflow |
| the same file, `dotPair`, `scalePair` | `rise`; the factor times the change | changed: the factor multiplies the change, not the gradient |
| `Exec/FV/Reconstruction2D.lean`, `reconstructWith` with `musclBJ` | `tilt` | changed: the mesh |
| the same file, modes `first` and `musclNone`; `directional`; `supplied`; `stencilCells`; the `SeamData` of a periodic grid, `incidences`, `offset`, `Mode`, `Grid`, `reconstruct`; the theorems `reconstruct_interior`, `supplied_zero` | none | left out: `Constant` is first order; no unlimited mode on triangles; the others belong to periodic grids |

`CFD_Lean` has no case of second order on triangles at the pin, so no numbers are compared with it.

**Lines that changed in the interfaces, in the solver and in the closed libraries for this milestone: 0.**

## 3. What `C2-3` Adds: Whole Runs, Accuracy, Times

**A whole program with a contract (`run_second`).** The gas on the 32 uneven triangles of `B2-2`, second order, Rusanov, SSP-RK2, a fixed step. Code `0` means: 32 steps of the written `f64` scheme lead from the written table to some last cells at `t = 0.125`, and every state on the way is in `K`, also in the stages. The contract says that such last cells exist; it does not name them, because no other program has numbers for this case (owner rule f). The run is done with 1, 2 and 4 threads by the time loop of `blocks/march_teams`, with no new code there. A test compares the three ends bit by bit.

**A smooth case (`bump`, `bump_run`).** A bump of the density moves with the gas at the same velocity and pressure everywhere. The exact flow only moves the bump, so the exact answer is known without another program. The bump is `1 + (1 - r^2)^4 / 2`. The program measures the mean distance from the exact density at the centres of the cells, on three meshes, and tests that each distance is in a written interval. From these intervals second order falls more than `5` times from mesh to mesh. This is a measurement, not a theorem about the order.

**Why a factor above 4 is possible.** Second order gives `4` on fine meshes. A likely reason for more on these meshes: the limiter still cuts the top of the bump, and this error falls faster. This was not looked at. The numbers are no sign of an order above two.

**Times (`turns_tilts`, `scripts/blocks_time4.sh`).** First and second order on `32768` triangles, 32 steps, with 1 and 2 threads. No limit.

**Left out on purpose:** a guard that goes back to first order in a cell with a bad state. The solver stops the run at such a state, as in all phases before. A guard needs one more test in `Traces` that knows the model, so it changes an interface.

| `CFD_Lean` | Rattle | Status |
|---|---|---|
| no case of second order on triangles at the pin | `run_second`, `bump_run` | new here; no reference is invented |
| `fv2d` starts no thread | 1, 2 and 4 threads | new in Phase 1D, used here |

**Lines that changed in the interfaces, in the solver and in the closed libraries for this milestone: 0.**
