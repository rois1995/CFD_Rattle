# Phase 1R Report: One Solver, with the Safe Set in the Interface

Written by the implementer at the end of Phase 1R, as the owner asked on 2026-12-27 (`docs/STATUS.md`).

**In one sentence:** there is now one solver in `blocks/`; the safe set `K` is part of the interface; and the theorem "the new cell stays in `K`" is proved once, for every model, flux, mesh, boundary and time method that has the laws.

`K` is the set of good states: for Burgers, values between two limits; for the gas, positive density and positive internal energy. All results are for `f64`. All proofs are in Rattle, with **zero axioms**. The Architecture B bridge was not used.

**Exit rule:** `R1-3` and `R1-4` are closed for Rusanov, first order, forward Euler. So the work goes on with Phase 2A.

## 1. Contract of `CFD_Lean` → law in Rattle

`CFD_Lean` at the pin `ae314335`. The full table, field by field, with the reasons, is in `docs/DESIGN_1R.md`, sections 3 and 12.

| Contract in `CFD_Lean` | Law in Rattle | Followed, changed or left out |
|---|---|---|
| `StateOps`, `ModelContract.ops` | none | left out: the operations are always those of the real numbers |
| `ModelContract.convex` | `Safe K Cone` | changed: the model gives a cone; that `K` is convex is then a theorem. So no division by a weight and no axiom |
| `ModelContract.fluxAdd` | `flux_add` | followed |
| `FluxContract.rate_nonneg` | `rate_nonneg` | followed |
| `FluxContract.owner`, `neighbor` | `owner`, `neighbor` | changed: the same with the cone, without "there is" |
| `MeshContract.positive`, `closed` | the same, and `SidesCount` | followed; every cell of one mesh has the same number of sides |
| `BoundaryContract.inK` | `in_K` | followed |
| `TimeContract.convexBlends` | `TimeContract` | changed: a stage mixes only the first state with one Euler step |
| `ReconstructionContract` | `SlopeContract`, `PairsContract` | samples, mean and selection followed; one point on each face |
| `SubcellPartitionContract` | `second_stays` | changed: two samples for each direction |
| `APriori.lean` (rounding of one kernel) | `NearModel`, `NearFlux`, `NearMesh` | left out; here the bound is a law of each block |

New laws, not in `CFD_Lean`: `consistent` (the flux of two equal states), `WaveContract` (what Rusanov asks of a model), `FanContract` (what HLL asks of a model).

## 2. What is proved once for every combination

"Every combination" means: every model, flux, mesh, boundary and time method that has the laws. The number of cells is free.

- **The solver does what the formulas say:** `step` and `run` give the `f64` numbers of the formulas, bit by bit, for every number of lanes `W` (`R1-2`, `R1-7`).
- **Positivity in exact numbers:** if `dt * (sum of the rates of the sides) <= measure of the cell`, the new cell is in `K` (`R1-3`). This holds for each stage of forward Euler, SSP-RK2 and SSP-RK3.
- **Totals and constant states in exact numbers** (`R1-3`).
- **Second order in exact numbers:** if the two states of each cell are in `K`, the new cell is in `K` (`R1-5`).
- **From exact to `f64`:** a test before the step (`safe_step`). If it returns `true`, the `f64` cells are in the goal set, and the rounding error has a bound (`R1-4`). First order, forward Euler, each flux with the law `NearFlux`.
- **Rusanov, once for every model**, and **HLL, once for every model** (`R1-1`, `R1-5`).
- **The number of lanes does not change the numbers** (`step_twice`, `R1-6`).
- **Whole programs:** if the program ends with code `0`, each state on the way is in `K` (`R1-7`). A test at run time finds this for each state. It is not known before the run.

## 3. Each combination

Words: **proved** = a theorem; if there is a test before the step, the theorem needs that this test passes. **Run-time** = the program tests each state and stops with an error code if one is not good. **Open** = no proof and no test.

`K` in exact numbers is about the exact step. `K` in `f64` is about the numbers that the program has.

| Model | Flux | Reconstruction | Time | Mesh and boundary | `K`, exact | `K`, `f64` | Rounding |
|---|---|---|---|---|---|---|---|
| Burgers | Rusanov | first order | forward Euler | ring or free outflow, equal or different widths | proved | proved, in `K` made wider by `2^-28` (`safe_step`) | proved for one step |
| gas | Rusanov | first order | forward Euler | the same | proved | proved (`safe_step`) | proved for one step |
| Burgers, gas | Rusanov | first order | SSP-RK2, SSP-RK3 | the same | proved | run-time | open |
| Burgers, gas | HLL | first order | all three | the same | proved | run-time | open |
| Burgers | Rusanov, HLL | MUSCL-minmod | all three | the same | proved | run-time | open |
| gas | Rusanov, HLL | MUSCL-minmod | all three | the same | proved only if the states at the faces are in `K` | run-time, cells and face states | open |
| Burgers, gas | Rusanov, HLL | MUSCL without limiter | all three | the same | proved only if the states at the faces are in `K` | run-time, cells and face states | open |

This is true for 1 and for 4 lanes. A time loop with `safe_step` in place of the run-time test does not exist yet: the programs of `R1-7` use the run-time test.

## 4. How many lines a new physics needs now

Lines of the files, with comments and empty lines.

| | Burgers | gas in 1D |
|---|---|---|
| the code (`src/lib.rt`) | 79 | 80 |
| the rounding part (`NearModel` and its lemmas) | 176 | 714 |
| all other definitions and proofs | 356 | 1133 |
| **total** | **611** | **1927** |

- A new physics changes **no line** of the solver, of a flux, of a mesh or of a time method.
- Without the rounding part the model already works in the solver. It then has the theorems in exact numbers and the run-time test, but not `safe_step`.
- Most lines are the algebra of the model: the cone, the wave speed and the pressure.
- The lemmas on number formulas of `blocks1d/bounds` (`P1-6`, `P1-7`) are used again and are not in these numbers.
- For comparison, the parts that are for all physics: the solver has 203 lines of code, the time loop 254.

## 5. Measured times

Whole programs, `scripts/blocks_time.sh 3`, median of 3 runs, one core of this PC, other work was running. There is no limit in this phase.

| Case | old scalar (s) | old 4 lanes (s) | new 1 lane (s) | new 4 lanes (s) | new/old, 1 lane | new/old, 4 lanes |
|---|---|---|---|---|---|---|
| `minmod_27` | 0.3614 | 0.4966 | 0.6125 | 0.5407 | 1.69 | 1.09 |
| `free_27` | 0.2583 | 0.4271 | 0.5134 | 0.4306 | 1.99 | 1.01 |
| `fixed_200` | 0.2790 | 0.1793 | 0.5471 | 0.4626 | 1.96 | 2.58 |
| `time_200` | 0.2834 | 0.1856 | 0.5520 | 0.4614 | 1.95 | 2.49 |
| `square_100` | 0.3488 | 0.3076 | 0.6799 | 0.5333 | 1.95 | 1.73 |
| `tube_50` | 0.3895 | 0.3254 | 0.5648 | 0.3645 | 1.45 | 1.12 |
| `euler_80` | 0.2069 | 0.1931 | 0.3097 | 0.2792 | 1.50 | 1.45 |

- One lane: the new solver needs 1.4 to 2.0 times the time of the old one. Four lanes: 1.0 to 2.6 times.
- Known differences of the code: the new solver computes the flux of both cells for each face, and it tests each state of each stage. How much each one costs was not measured.
- Faster scalar loops on small grids are open work. The owner decided on 2026-12-27 not to do it now.

## 6. What is not proved

- That a whole run passes its tests, for any start.
- Rounding for more than one step, for the stages of SSP-RK2 and SSP-RK3, for HLL and for MUSCL.
- For the gas, that MUSCL-minmod gives face states in `K`.
- That the numerical solution goes to the solution of the equations when the grid gets finer.
- The gas needs `dt * (sum of the rates) <= 1/2 * measure` in `safe_step`: half of the step of the exact theorem.
- That the compiler uses instructions for 4 lanes.

## 7. Milestones

| ID | Final replay | Cold build | Peak RSS |
|---|---|---|---|
| `R1-1` | `d9d8b06` | `960 s` | `14.25 GiB` |
| `R1-2` | `8200850` | `946 s` | `13.31 GiB` |
| `R1-3` | `e075637` | `992 s` | `14.00 GiB` |
| `R1-4` | `b4c49ab` | `1521 s` | `13.74 GiB` |
| `R1-5` | `daf627e` | `1190 s` | `10.10 GiB` |
| `R1-6` | `27f2d01` | `1229 s` | `14.35 GiB` |
| `R1-7` | `7edac69` | `1524 s` | `13.85 GiB` |

At the end of the phase the old checks passed again on commit `a1dff38`: `S1-1` to `S1-6`, `S1-R2`, `S1-R3`, `P1-1`, `P1-3`, `P1-6`, `P1-7`, `P1-8`, `P1-R1`, `V1-2`, `V1-4`, `V1-5`, `V1-6`. These were warm runs (cached builds). `blocks1d/`, `euler1d/` and `burgers1d/` did not change.
