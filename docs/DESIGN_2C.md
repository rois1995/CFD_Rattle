# Design of Phase 2C: Second Order (MUSCL) on Triangles

The rule of this phase: second order on triangles is a new kind of states at the faces, not a new solver. Each section says what a milestone adds, what it follows in `CFD_Lean` at the pin `ae314335`, and what it leaves out. The analysis that this phase starts from is section 4 of [`DESIGN_2B.md`](DESIGN_2B.md).

## 1. What `C2-1` Adds: the Exact Theorem

**The cut.** A cell with `n` sides is cut into `n` parts, one for each side. Part `j` has the state `w_j` of its side. Between the parts `j` and `k` there is an inner face with the area `b_jk = -b_kj`. Each part is closed: `a_j + sum over k of b_jk = 0`. The new cell is then a sum of `n` steps of first order, one for each part (`split_stays`). The fluxes of the inner faces go out: each one is there two times, with opposite signs. This needs no order of the sides. For each two sides the proof takes the mean of the flux seen from `j` and the flux seen from `k`.

**Equal shares.** With the weight `1/n` for each part and `b_jk = (a_k - a_j) / n`, the law of the cut holds for **every** mesh with `MeshContract` (`even_split`). So `Mesh` needs no new law. Section 4.6 of `DESIGN_2B.md` expected a new trait in the interfaces. It is not necessary.

**The states on triangles.** Each cell has one gradient and one factor for each component. The state at a side is `u + factor * (gradient . (middle of the side - centre of gravity))`. The mean of the three states is `u`, for every gradient and every factor (`tilt_mean`).

**What the gradient must do.** If it is the slope of the plane through the values at three centres that do not lie on one line (turned against the clock), and the values are those of a linear field, then it is the slope of the field, and with the factor `1` the state at each side is the value of the field there (`linear_kept`). This is the exact statement behind "second order". It is not a theorem about the order of accuracy of a run.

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
