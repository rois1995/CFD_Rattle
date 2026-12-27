# Design of Phase 1R (`R1-0`): One Solver, with the Safe Set in the Interface

Written on 2026-12-27, before the code of Phase 1R enters the repository. Owner text: `docs/STATUS.md`, "Phase 1R and Phase 2A Milestone Plan". Pin of `CFD_Lean`: `ae314335`, folder `CFDLean/Exec/FV/Contracts/Blocks/`.

This is a plan. It is not evidence: only the record of a milestone says what is proved. If a later milestone must change the plan, its record says so.

## 1. The Idea in Five Lines

1. A **model** names a safe set `K` of exact states (for the gas: density and pressure positive).
2. A **flux** has a law: what a face takes from a cell, plus `rate` times the cell, is still "`rate` times a state of `K`".
3. A **mesh** says that the oriented areas of each cell add to zero. A **boundary** says that the value outside is in `K`.
4. One theorem uses only these laws: if `dt * (sum of the rates of the cell) <= measure`, the new exact cell is in `K`.
5. The `f64` code of each block is tied to the exact block by a second set of laws, so the theorem speaks about the solver that runs.

## 2. The Folders

```
blocks/
  interfaces/        the traits (Model, Flux, Mesh, Boundary, Reconstruction, Method) and their laws in real numbers
  models/burgers/    models/gas/       one library for each physics
  fluxes/rusanov/    fluxes/hll/       one library for each numerical flux
  meshes/line/                         cells and faces of a line, equal or different widths (Phase 2A: meshes/plane/)
  boundaries/                          periodic, free outflow (Phase 2A: wall)
  reconstructions/                     constant, MUSCL with minmod
  solver/            the one solver: the step, the stages, the run, and the theorem
  near/              from exact numbers to f64, once for every flux
  programs/          one folder for each program that runs a case
  timing/            programs that only measure time
  checks/            what scripts/blocks_check.sh ID reads
```
A folder appears when its milestone needs it. No model and no flux is written inside a program.

## 3. Contract of `CFD_Lean` -> Law in Rattle

"Followed": same meaning. "Changed": the same job with another form. "Left out": not there.

| Contract, field | Here | How, and why |
|---|---|---|
| `StateOps` `zero`, `add`, `sub`, `scale` | left out | In `CFD_Lean` a model brings its own operations, so a law must say that they are the usual ones. Here a state is a function from the number of the component to a real number, and the operations are always those of the real numbers. There is nothing to prove. |
| `ModelContract.ops` | left out | Same reason. |
| `ModelContract.convex` | changed | `Safe K Cone`. The model gives `K` and its cone (`Cone r x`, for `r > 0`: `x` is `r` times a state of `K`). The laws: enter the cone, multiply, add, zero, come back to `K`. That `K` is convex (two points) is a theorem from these laws, `convex`. Why: the theorem adds one term for each face, some with weight zero. With convex sums one must divide by the weight and ask "is it zero?", and for real numbers that question needs the axiom `lem`. With the cone no division and no axiom is needed. |
| `ModelContract.fluxAdd` | followed | `flux_add`: the flux through `a + b` is the sum of the fluxes. |
| (new) `ModelContract.once` | added | `K u` has at most one proof. The exact flux takes the proof that `u` is in `K` (the gas divides by the density), and this law says that the value does not depend on the proof. |
| `FluxContract.rate_nonneg` | followed | Same name, same meaning. |
| `FluxContract.owner` | changed | `CFD_Lean`: there are `μ` in `[0, rate]` and `w` in `K` with `flux = central F(L) + μ (L - w)`. Here: `central F(L) + rate L - flux` is in the cone of `rate`. For `rate > 0` the two say the same (from the first: the left side is `(rate - μ) L + μ w`; back: take `μ = rate`). For `rate = 0` the first says `flux = central F(L)`; here the difference must be in `Cone 0`, which for the gas also holds limits, so there the law is a little weaker. The theorem needs only this form. Why: no "there is", no division. |
| `FluxContract.neighbor` | changed | The same with the other sign: `flux - central F(R) + rate R` is in the cone. |
| `FluxContract` parameter `central` | followed | Burgers `1`, gas `1/2`, as in `Instances/Fluxes.lean` and `Instances/Euler2D.lean`. |
| (new) `FluxContract.consistent` | added | The flux between two equal states is the exact flux. Needed for "a constant state does not change", once for every flux. |
| (new) `WaveContract` | added | What Rusanov asks of a model: a wave speed `>= 0`, and the two mean states of a face are in the cone. At the pin, `rusanov_fluxContract` is only for `central = 1` and has three hypotheses (`rate`, `compatible`, `bar`); the gas, with `central = 1/2`, has its own proof, `euler2D_fluxContract`. Here one law of the model covers both, so Rusanov is proved once. |
| `MeshContract.positive` | followed (`R1-2`) | The measure of each cell is positive. |
| `MeshContract.closed` | followed (`R1-2`) | The oriented areas of the sides of a cell add to zero. The sum goes over the numbers of the sides of the cell, not over a `Finset` chosen with a classical axiom. A second law, `SidesCount`, says that a sum over this list is the owner/neighbour sum over all faces. One thing is narrower than in `CFD_Lean`: every cell of a mesh has the same number of sides. |
| `BoundaryContract.inK` | followed (`R1-2`) | If the inner value is in `K`, the outer value is in `K`. Time and tag are arguments only if a boundary needs them. |
| `TimeContract.convexBlends` | changed (`R1-3`) | Each blend has weights `a, b >= 0` with `a + b = 1`, as in `CFD_Lean`. Narrower: a stage mixes only the first state `u` with the Euler step of the stage before, with one `dt`; the tableau of `CFD_Lean` mixes any two earlier stages. Forward Euler, SSP-RK2 and SSP-RK3 have this form. |
| `ReconstructionContract.weights_nonneg`, `weights_sum`, `mean`, `samples_mem` | followed (`R1-5`) | The samples of a cell have weights that add to 1, their mean is the cell, each one is in `K`. |
| `ReconstructionContract.selected` | followed (`R1-5`) | The value at a face is one of the samples. |
| `ReconstructionContract.count_pos`, `multipliers_nonneg` | left out | They are for more than one point on a face. Here each face has one point with weight 1. |
| `SubcellPartitionContract` (all fields) | changed (`R1-5`) | Only the case that MUSCL needs: two samples for each direction, each one with its own closed part of the cell. |

Each theorem in exact numbers is proved in Rattle, not taken over the Architecture B bridge. Why: the proofs then speak about the same definitions as the solver, and they use no axiom (over the bridge, `lem` and `eps` would come in).

## 4. The Theorem (`R1-3`)

For each cell: let `m` be its measure, `rate_j` the rates of its sides, `dt >= 0`.
If `dt * (rate_1 + ... + rate_n) <= m`, every cell is in `K` and the outer values are in `K`, then the new cell is in `K`.

Proof in one line: `m * new = (m - dt * sum rate_j) * u + dt * sum (rate_j u - what leaves at side j)`. The first part is in the cone because of the condition, the second because of the flux law. The parts `central F(u)` cancel because the cell is closed (`fluxAdd`).

`CFD_Lean` calls it `firstOrder_mem`. The number of cells and faces is free.

## 5. From Exact Numbers to `f64` (`R1-4`)

- `K` is about exact states. A cell of `f64` numbers is also an exact state (each `f64` number is a rational), so "the new `f64` cell is in `K`" has a meaning.
- Before the step, a stricter test asks for room: `dt * sum rate_j <= (1 - θ) m`. Then `new exact = θ u + (part in the cone)`, so the new exact cell keeps a part `θ` of the room of `u`.
- The rounding error of the step has a bound (`NearFlux` of `P1-7`). If the room is larger than the bound, the `f64` cell is in `K`. The formula of the margin is in section 11.

## 6. Each Old Piece -> the New Piece

"Used": a library of `blocks1d/` that the new code calls and does not copy. "Replaced": the new solver does not use it. No file of `blocks1d/`, `euler1d/` or `burgers1d/` changes.

| Old piece in `blocks1d/` | New piece | Milestone |
|---|---|---|
| `core`: `ModelBlock`, `Cell` | replaced by `Model`, `ModelCode`, `Moved` | `R1-1` |
| `core`: `FluxBlock`, `Rusanov` | replaced by `Flux`, `FluxCode` and `fluxes/rusanov` | `R1-1` |
| `core`: `Burgers` | replaced by `models/burgers` | `R1-1` |
| `core`: `faces`, `update`, `step`, `run`; `cells`: the same; `scheme`: `Scheme`, `run`; `lanes`: `Blocks`; `lanes_muscl`: `SideBlocks` | replaced by the one `solver` | `R1-2` to `R1-6` |
| `core`: `TimeRule`, `Plan`, `FixedStep` | used | `R1-7` |
| `scheme`: `Mesh`, `Uniform`, `Spaced`, `Widths` | replaced by `meshes/line` (faces with area) | `R1-2` |
| `scheme`: `Ends`, `Periodic`, `Outflow` | replaced by `boundaries` | `R1-2` |
| `scheme`: `Method`, `ForwardEuler`, `SspRk2`, `SspRk3` | replaced by `methods` (see section 10) | `R1-3` |
| `scheme`: `Reconstruction`, `Constant`, `Minmod`; `unlimited` | replaced by `reconstructions` | `R1-5` |
| `hll`: `Signals`, `Hll` | replaced by `fluxes/hll`, with a law on the signals | `R1-5` |
| `gas`: `Gas`; `lanes`: `LaneModel` and its `impl` for the gas | used inside `models/gas` for the `f64` formulas and the test of a cell; no other new code sees them | `R1-1` |
| `lanes`: `LaneFlux` | replaced by `FluxCode` | `R1-1` |
| `euler`, `gas`: the number formulas (`pressure_f64`, `gas_flux`) | used | `R1-1` |
| `gas`: `CflRule`; `unlimited`: `Adaptive` | used, or replaced if the rule needs the area (not in `R1-3`: see section 10) | `R1-7` |
| `scheme`: `tab` (a list from a function); `simd`: `Lanes`, and the formulas `rusanov` and `burgers_flux`; `lanes`: `Wide`, `Roots`, `Choose`, `fetch`, `put`, `cell_of`, `divides` | used (they are about numbers and lanes, not about a physics or a mesh) | `R1-1`, `R1-6` |
| `bounds`: `NearModel`, `NearFlux`, `run_near` | the bounds of the number formulas are used (`gas_near` already in `R1-1`); the step and the run are replaced by `near` | `R1-1`, `R1-4` |
| `positive`, `euler_bounds` | replaced by the law in `K` and `near` | `R1-4` |
| `lax` | not replaced (Lax-Friedrichs is not in the owner's list); it stays in `blocks1d/` | none |
| `ring`, `steps`, `*_run` | replaced by `programs/` | each one |
| `same`, `cost`, `concrete`, `burgers_concrete`, `face_lanes`, `*_turns` | not replaced: they measure or compare old code. New times go to `timing/` | `R1-7` |
| `burgers`, `whole_*`, `lanes_whole_*`, `scheme_burgers` | replaced by `programs/` with the same cases and the same bits | `R1-7` |

## 7. How 2D Fits (Phase 2A)

- The flux already takes an area with `D` components. In 1D `D = 1` and the area is `1` or `-1`; in 2D `D = 2`.
- The mesh gives cells, faces, owner, neighbour, area and measure. A Cartesian 2D mesh is another library with the same laws.
- The gas in 2D is another model, with four components.
- The goal is zero changed lines in `interfaces/` and `solver/`.

## 8. Choices with a Price

1. **One face at a time.** The model computes the exact flux of both cells of each face. The old code shared the work of a cell between its two faces. This is simpler and slower. The owner said that speed does not matter in these phases; the times are measured in `R1-7`.
2. **Area components between -1 and 1.** The size bounds of the `f64` numbers need a limit. The cases of the plan are inside it (`1` in 1D, `1/N` in 2D).
3. **The cone is one more thing to write for each model.** For an interval it takes a few lines; for the gas it is most of the work.

## 9. What `R1-2` Fixes of This Plan

- **Periodic is a property of the mesh**, not a boundary: a ring has no boundary face. So the only boundary block in `boundaries/` is free outflow (Phase 2A: wall).
- **Reconstruction and boundary meet in one trait, `Traces`:** from the cells to the two states at a face. `Constant<E>` is the first-order one, for every boundary `E`; it lives in `boundaries/`, because at first order the boundary does all the work. `reconstructions/` starts with MUSCL. MUSCL (`R1-5`) is another instance, so the solver does not change.
- **The sum of the sides.** The solver adds the fluxes of the sides of one cell, in the order of the mesh, from `0`. The law `SidesCount` says that this is the owner/neighbour sum over all faces.
- **Lanes from the start.** The solver takes `W` faces at a time, for every `W`; so `R1-6` has no second solver to write.
- **The update formula is a part of the mesh** (`new_ieee`), because `CFD_Lean` uses different formulas in 1D and 2D and the bits must agree.
- **One instance now, a second one later.** `Mesh`, `Boundary` and `Traces` have one instance each in `blocks/` after `R1-2`. The owner asks for the general contracts now. The second instances: MUSCL (`R1-5`), the 2D mesh (`A2-1`), a physical boundary in 2D (`A2-3`).

## 10. What `R1-3` Fixes of This Plan

- **Two forms of the theorem.** `step_stays` uses the law of the flux. `step_part` asks only for facts about the faces of one step, and it tells how much of the old cell stays (`keep`). `R1-4` needs the second form: there the speed of a face is the `f64` speed.
- **The theorems are laws of a trait** (`ExactScheme` in `blocks/theory`), with one `impl` for all blocks. A new model, flux, mesh, boundary or method gets them with no new proof.
- **`Method` has two kinds of weights:** the exact ones, with the law `TimeContract`, and the `f64` ones, with the law `near`. They differ for SSP-RK3 (`1/3`, `2/3`).
- **The old `Method` is not used:** the methods are written again in `blocks/methods`, with exact weights. The weights of SSP-RK2 and SSP-RK3 have the same bits.
- **`CflRule` and `Adaptive`** (the step size of a run) come with the time loop, in `R1-7`, not in `R1-3`.

## 11. What `R1-4` Fixes of This Plan

**The way from exact to `f64`, in four lines.**
1. The `f64` flux of a face is near an exact flux `x` that uses the `f64` speed, made a little larger (`near_face`). This `x` also has the owner and the neighbour law of the flux contract. So `x` is a good flux for the theorem of section 4.
2. The test before the step asks: `dt >= 0`; for each cell `dt * (sum of the speeds of its sides) <= limit * m`; and `dt * (sum of the sizes of its areas) <= 3.9999999 * m`.
3. If the test passes, `step_part` gives: exact new cell `= keep * u + y`, with `y` in the cone of `1 - keep`.
4. The `f64` new cell is near the exact new cell: the distance is at most the **margin**. The model proves that its room covers the margin (`Lands`).

**The margin**, for each component, with the numbers `size` (largest value of a cell), `ratio` (largest flux over speed), `error` (error of the flux for area 1) of the flux:

`slip = 4 * error * (1 + 2^-20) + (size + ratio) * 2^-46`

- `4` is the largest `dt * (sum of the areas) / m` that the test lets pass. The first part is the error of the fluxes. The second part is the rounding of the sum, of the product with `dt`, of the division and of the last subtraction.
- For Rusanov: `size` is that of the model, `ratio = ratio_model + size_model`, `error = error_model * (1 + 2^-20)`. The `error` of a model is the constant of `P1-7` times `1 + 2^-20` (room for the product with the area); the table gives the constant.

| | `size` | `ratio` of Rusanov | constant of the error | margin (about) | room |
|---|---|---|---|---|---|
| Burgers | `1024` | `1536` | `2^-32` | `9.7e-10` | the goal set is `[low - 2^-28, high + 2^-28]`; `2^-28` is about `3.7e-9` |
| gas, density | `16` | `33` | `0` | `7.0e-13` | the new cell keeps half of the old one, and the density of the old one is at least `1/16` |
| gas, momentum | `64` | `642` | `2^-35` | `1.3e-10` | the same, with the old pressure at least `2^-10` |
| gas, energy | `1024` | `18433` | `2^-26` | `6.0e-8` | the same |

**The part `keep`.** Burgers: `0`; its goal set is a little larger than `K`. Gas: `1/2`; its goal set is `K` itself. The price: with `keep = 1/2` the gas takes at most half of the step that the exact theorem allows. With the 2 equal sides of a line, this is `dt / dx * speed <= 1/2`. The test on the areas is a second price: it limits `dt` also when the speed is zero (on a line: `dt <= 2 * m`).

**What is used again from `P1-6` and `P1-7`:** the bounds of the number formulas (`gas_near`, `burgers_near` in `blocks1d/bounds`) and the constants of the table (`gas_size`, `gas_ratio`, `gas_error`, `burgers_size`, `burgers_ratio`, `burgers_error`). Some lemmas on the wave speed of the gas are private there; `models/gas/specs/Lemmas/Wave.antt` holds a copy. **What is new:** the law of Rusanov for every model (`P1-7` had it for each lane block), the step on every mesh, the test before the step, the landing in the goal set. The bounds of the step in `P1-6` and `P1-7` are only for equal cells on a line; they are not used.

**`CFD_Lean`.** Its contracts are about exact numbers. For rounding it has `CFDLean/Exec/FV/Contracts/APriori.lean`: bounds for one kernel (periodic Burgers, first order, forward Euler), computed step after step in its executed order. This is left out: here the bound must hold for every flux and mesh, so it is a law of the block (`NearModel`, `NearFlux`, `NearMesh`).

**New traits in `blocks/interfaces`:** `NearModel`, `NearFlux`, `NearMesh`, and `FirstOrder` (the states at a face are the two cells). A block without them still works in the solver; it only does not get the theorem on `f64` numbers.

## 12. What `R1-5` Fixes of This Plan

**HLL, once for every model.** HLL needs more than a wave speed. It needs the slowest and the fastest signal of a state through an oriented area (`Signals`), and one new law of the model (`FanContract`):
- `fan`: for all `sl <= 0 <= sr` that are not inside the signals of the two states, `(sr r - f(r)) + (f(l) - sl l)` is in the cone of `sr - sl`. This is `sr - sl` times the mean state between the two waves. So the signals must bound the wave speeds of both states.
- `high` and `low`: the same for one state, with the part `1 - central`. With `central = 1` they say nothing.

From this law, `hll_contract` gives the law of a flux (`FluxContract`) with the rate `central * max(-sl, sr)`. The proof names no model.

**No division by zero.** In real numbers the right end of the fan is at least `2^-900`, so the fan is never empty. If the left end is `0`, the exact face is the flux of the left state; the `f64` formula gives the same up to rounding (and exactly this flux if both ends are `0`). If the right end is `0` in HLL and the left end is not, the exact face here is not the flux of the right state but a mean with a very small part (about `2^-900`) of the rest. The law holds in all cases, without the axiom of the excluded middle.

**MUSCL: states from a slope.** The mesh says which sides are opposite (`Pairs`): side `2 d` is ahead of the cell in direction `d`, side `2 d + 1` is behind it. So the same code works for a line and, later, for a Cartesian mesh in two dimensions. A limiter (`Slope`; minmod also has the law `Limited`) gives one number `s` for each component; the two states of a pair are `u + s` and `u - s`.

**The law of `CFD_Lean`, field by field** (`Contracts/Blocks/HO/Interfaces.lean`):

| Field | Here |
|---|---|
| `weights_nonneg`, `weights_sum` | changed: the weight of each state is fixed. With one pair it is `1/2`. With more pairs, pair `d` has the part `part c d` of the measure, and each of its two states has half of it; the parts add up to the measure (`parts`). |
| `mean` | followed, and true by construction: `(u + s) + (u - s) = 2 u` for every limiter |
| `samples_mem` | followed (`in_K` of `SecondStep`). For limits on one component it is a theorem (`between`). `K` of Burgers is a pair of limits on component 0, so for Burgers `between` gives it. For the gas it is not proved: `fluxes` (`R1-2`) has a run-time test of the `f64` states at the faces; no link to the exact states is proved |
| `selected` | followed: it is the lemma `sides_are` (`theory/specs/Exact/Second.antt`); the states at a face are those of its two cells, on the correct side |
| `count_pos`, `multipliers_nonneg` | left out: each face has one point with the weight 1 |
| `auxiliary_nonneg`, `same_multiplier` | changed: there is one transfer inside the cell for each pair, through the area of the pair, with the same flux as at the faces |
| `zero_weight` | left out: no weight is zero |
| `closed` | changed: the two areas of a pair are opposite (`opposite`). This is stronger than the closed cell of the mesh law; triangles do not have it |

This table takes the place of the rows of section 3 that say `R1-5`.

**The theorem** (`second_stays`): if both states of each pair are in `K`, the new cell is in `K`. Then `any_method_stays` gives it for each time method with the law of `R1-3`.

**The largest step.** For each side: `2 * dt * (rate of its face + rate between the two states of the cell) <= part of the measure`. On a line, with a speed `S` that bounds all these waves:

| | first order | with slopes |
|---|---|---|
| gas (`central = 1/2`), Rusanov or HLL | `dt / dx * S <= 1` | `dt / dx * S <= 1/2` |
| Burgers (`central = 1`), Rusanov or HLL | `dt / dx * S <= 1/2` | `dt / dx * S <= 1/4` |

The numbers come from the condition above, with the rate `central * S` for each face and for the flux inside the cell. So the slopes cost half of the step. This is the price of the theorem; a run can be stable with more.

**The factors of a slope.** For cells of different widths the two differences are multiplied by `2 w / (w + w_next)`. The law of minmod needs factors between `0` and `2`. The `f64` factors are proved to be there (`factor_two`): the smallest width, `2^-10`, is larger than the rounding.

**What is not here.** The law `NearFlux` for HLL and a bound of the rounding with slopes. So the landing of the `f64` cells in `K` (`R1-4`) is proved for Rusanov, first order, forward Euler only. For all other combinations the program must test each cell (`all_ok`): a test at run time, not a proof.


## 13. What `R1-6` Fixes of This Plan

**One text for every number of lanes.** A model has one `impl ModelCode`, a flux one `impl FluxCode`, and the solver one text; `W` is a parameter. `W = 1` with `V = f64` is the scalar code. In `blocks1d/` the scalar solver and the solver with lanes are two texts with two proofs.

| Theorem | Milestone | Does it name lanes? |
|---|---|---|
| laws of the models and of the fluxes (`ModelContract`, `WaveContract`, `FluxContract`, `FanContract`) | `R1-1`, `R1-5` | no: exact numbers |
| the new cell is in `K`, totals, constant states, second order | `R1-3`, `R1-5` | no: exact numbers |
| the contract of the solver (`step`): the `f64` formulas | `R1-2` | the function is for every `W`; the contract does not name `W` |
| rounding, totals and landing of one step (`safe_step`) | `R1-4` | the function is for every `W`; the contract does not name `W` |

So positivity and bounds hold with lanes without a new proof.

**The new theorem** (`step_twice`, in `blocks/lanes`): two steps from the same cells, with `W` and with `X` lanes, give equal numbers if both pass their tests. The reason is short: the contract of `step` gives one number for each place, and this number does not depend on `W`.

**What stays scalar.** The solver uses lanes for the test of the cells and for the faces. The states at the faces (`Traces`) and the update of the cells (`advance`) work on one cell at a time.


## 14. What `R1-7` Fixes of This Plan

**The time loop** (`blocks/march`) is written once, for every flux, mesh, kind of states at the faces, time method, rule for the step size and number of lanes. A program only chooses the blocks. In `blocks1d/` each whole program has its own contract with its own formulas and its own proofs.

**The rule for the step size** (`Clock`) sees the mesh and the speeds of all faces. `Cfl` makes the step from one number, the `Pace`. On a line this is the largest speed of a face. A mesh in 2D needs another number; it is another `Pace`, not another loop.

| `CFD_Lean` (`Exec/FV/Contracts/Blocks`, `Exec/FV/CellRates.lean`) | Rattle | Status |
|---|---|---|
| time method: list of stages with weights | `Method` (`R1-3`), loop `stages` | followed |
| time step: constant, or CFL number times length over speed | `Fixed`, `Cfl` | followed; the formulas are those of `P1-1`, `P1-8` and `E1-6`, bit by bit |
| the rate of a cell (sum of the rates of its faces over twice its measure) | not here | left out: a line does not need it; it comes in Phase 2A as a `Pace` |
| end of the run: the time is not before the end | `Clock::running`, law `before_end` | followed |
| a run that does not end in the largest number of steps | `End.ok = false` | changed: the program ends with another code, not with a partial result |

**What code `0` of a program gives:** the run is `Reaches` its end: the number of steps, the end time, the `f64` formulas of every step, and **every state is in `K`**: each cell before each step, each cell of each stage, and each cell at the end. "In `K`" is a statement about the exact values of the `f64` numbers. It holds because the solver tests each state, and the law `good_safe` of the model says that a state that passes is in `K`.
