# Phase 1S Report: Block Structure

Written by the implementer at the end of Phase 1S, as the owner asked on 2026-12-25 (`docs/STATUS.md`). The owner picks the next phase.

**In one sentence:** yes, the solver can be written in blocks. One proved loop runs Burgers and Euler, a new flux plugs in without a change of the loop or its proofs, and the block programs are as fast as the hand-written ones (within 2.5% in all final replays).

All results are for one space dimension, a ring of cells, first order in space, forward Euler in time, `f64`. All native proofs have zero axioms.

## 1. The structure

| Block | Real interface in code? | What it is |
|---|---|---|
| Model | **yes** | trait `ModelBlock<C>`; three instances: `Burgers`, `Euler` (`gamma = 2`), `Gas` (any `gamma` from 1 to 16) |
| Flux | **yes** | trait `FluxBlock<C>`; two instances: `Rusanov` and `LaxFriedrichs` with a fixed speed; each works with every model |
| Time rule (step size, end time) | **yes** | trait `TimeRule`; three instances: `FixedStep`, `Cfl` (the rule of `E1-6`), `CflRule` (free `dx`, CFL number, end time) |
| Time method | no | only forward Euler exists |
| Mesh | no | one ring; the number of cells `N` is free, but the compiler must know it |
| Boundary | no | only periodic |
| Reconstruction | no | only constant values in each cell |
| Execution | **yes, but apart** | trait `Lanes<W>` with `f64` and `Simd<f64, 4>`, on one small kernel; the solver does not use it yet |

Against the contracts of `CFD_Lean` (pin `ae314335`): model and flux follow the idea (good states, two cells in, a flux and a speed out). They deviate in the law: here the law is consistency; there it is a convex move, which is used for positivity. Details: `S1-1`, `S1-R2`, `S1-2`.

**Which mechanism won:** traits with contracts. The type is chosen when the program is compiled, so the calls are inlined: **yes**, seen in the machine code for the test kernel, Euler and Burgers. A function as an argument is as fast, but it has no place for the laws of a block. Macros were not needed and were not tried.

## 2. Time: concrete against blocks

CPU time on one core, median of many runs, limit `1.10`. The numbers are from the final replays.

| Case | Concrete program | Block time / concrete time |
|---|---|---|
| Test kernel (80 faces, Burgers) | `cost_concrete` | `1.0076` |
| Euler, 80 cells, whole run, many times | copy of the solver of `E1-6` | `1.0121` |
| Euler, 80 cells, one whole program | `//euler1d/solver:euler1d_solver` | `0.9913` |
| Burgers, 8 cells | copy of `burgers1d` | `0.9764` |

A number below 1 means that the block program was a bit faster. Differences of 1% or 2% are near the noise of the measurement.

## 3. What is proved once, and what each new part must prove

**Once, for every block:** the loop over the faces and the ring (`S1-R2`); one step; the totals of the exact step do not move; a constant state stays constant in exact numbers; the time loop: if it returns `ok`, the result is a chain of steps with a domain test on every state (`S1-2`). Rusanov: once for every model (`S1-1`).

**For each new part:**
| New part | To prove |
|---|---|
| Flux | the result of one face is finite and equal to its IEEE formula; consistency; its domain is inside the box |
| Model | the same for the flux and the wave speed of one cell; the run-time test of the domain |
| Time rule | the new step size and time are in range and equal to their formula |

**Not in the interface, so new for each flux and model:** bounds for the rounding error; positivity; stability.

## 4. The measured cost of the third flux (`S1-6`)

Lax-Friedrichs with a fixed speed, for every model. Used with Burgers and Euler in one program.

| | Code | Proof | First build and check (2 cores) |
|---|---|---|---|
| The new flux block | 36 lines (and 1 line of imports for definitions) | 115 lines | 4.8 s |
| A program that uses it with two models | 42 lines | 51 lines | 6.3 s |
| Changes in the skeleton, the models and the time rules | **0** | **0** | - |

The times come from the second method of the record (three copies with new names, median). The skeleton itself has 295 lines of code and about 950 lines of definitions and proofs; none of them was needed again.

This flux could use the face formula of Rusanov again. A flux with a new formula (HLL has a division and branches) costs more. Rounding bounds are not in these numbers.

## 5. Can speed work be written once and used with other physics?

**Partly.**

Facts for "yes" (`S1-R3`):
- One kernel, written and proved once, runs with 1 number or with 4 lanes. Each lane is equal to the scalar IEEE result. This is proved, not only tested.
- About 42 of 249 lines of the proof know the flux formula of Burgers. The operations of the lanes and the Rusanov formula do not. The loop of the test only names the Burgers face and uses its contract; another flux needs this loop again, or a loop with the kernel as a parameter (not tried).

Facts for "not yet":
- **No gain was measured on this kernel.** The ratio 4 lanes / 1 lane was `1.03`, `0.97` and `0.99` (final replay) in three runs: the same within the noise, about `0.4 ns` for one face. The compiler found the 4 lanes by itself in this simple loop. So the proof can be reused, but the speed is not shown.
- The face loop of the skeleton (`S1-1`) needs about `1.3 ns` for one Burgers face, about 3 times more. It is another program (ring, arrays of components), so this only shows that there may be room.
- The solver itself still computes one cell at a time. `ModelBlock` and `FluxBlock` take `f64`. They must take lanes before Euler can use this work. That was not tried.
- Euler needs division and square root in lanes. That was not tried.
- Threads were not tried in this phase. The proof of the step does not depend on the order of the faces, but the loop is written in one order.

## Quanto sono generali i limiti di arrotondamento

(How general the rounding bounds are; `S1-5`.) FREE: the theorem holds for every value in the range. FIXED: only for this value. "-": the bound does not speak about it. "Phase 1B" is the concrete solver; "skeleton" is `run_gas`.

| Parameter | `F1-1` to `F1-4` (one cell, one face) | `F1-5` one step, Phase 1B | `F1-5`, skeleton | `F1-6`, `F1-8` totals, Phase 1B | `F1-6`, `F1-8`, skeleton | `F1-7` CFL rule and margin, Phase 1B | `F1-7`, skeleton |
|---|---|---|---|---|---|---|---|
| Number of cells `N` | - | FIXED 80 | **FREE** | FIXED 80 | **FREE** | FIXED 80 | **FREE** |
| `gamma` | FREE, `1 < gamma ≤ 16` | FIXED 2 | **FREE**, same range | FIXED 2 | **FREE** | FIXED 2 | **FREE** |
| `dx` | - | FIXED `1/80` | **FREE**, up to 1024 | FIXED `1/80` | **FREE** | FIXED `1/80` | **FREE** |
| CFL number | - | FIXED 0.4 | **FREE up to 0.4** | FIXED 0.4 | **FREE up to 0.4** | FIXED 0.4 | **FREE up to 0.4** |
| End time | - | FIXED `1/8` | **FREE**, up to 1024 | FIXED `1/8` | **FREE** | FIXED `1/8` | **FREE** |
| Start state (in the box) | FREE | FREE | FREE | FREE | FREE | FREE | FREE |
| Domain box | FIXED | FIXED | FIXED | FIXED | FIXED | FIXED | FIXED |

The box: `1/16 ≤ rho ≤ 16`, `|m| ≤ 64`, `0 ≤ E ≤ 1024`, `f64` pressure at least `2^-10`.

**The totals are now a formula.** After `n` steps with `N` cells they move by at most
- density: `n N 77 / 2^53`,
- momentum: `n N 1613 / 2^53`,
- energy: `n N 44255 / 2^53`.

For the old case (80 cells) the old numbers `2^-40`, `2^-36`, `2^-31` per step also stay proved.

**Why the FIXED ones were fixed, and what is left:**
| FIXED | Cause | Cost to free it |
|---|---|---|
| `N`, `gamma`, `dx`, end time (Phase 1B) | constants in the code; the proofs use them in very few places | little: done in `S1-5` |
| CFL above 0.4 | the proof uses the number `201/500` to bound a face | medium: same proofs, larger numbers; above 1/2 the rule of `F1-7` is lost |
| Domain box | almost every lemma uses its numbers | much for any box; medium for one other box |

None of these is a limit of Rattle.

**The gap of `F1-7` (an estimate, not proved).** The exact step always has the density margin. It does not always have the pressure margin: a cell at rest with `rho = 1/16` and very small energy is in the box and fails. So it does not close on the domain of today. It needs a narrower one: a test `rho p ≥ (gamma - 1) (lam / 4 + 2^-18)` in every cell before a step. The work is medium.

**Clear answer: with the skeleton of today, the bounds can be declared without new work for every number of cells `N` that is fixed when the program is compiled, `1 < gamma ≤ 16`, `0 < dx ≤ 1024`, every CFL number from 0 up to 0.4, and every end time up to 1024, for every run of `run_gas` that returns `ok` (so every state stays in the box above). Not without new work: a CFL number above 0.4, another box, another flux, another model.**

## 6. What next (the owner decides)

- **Option A (I would pick this): lanes in the solver.** `ModelBlock` and `FluxBlock` take lanes, first Burgers, then Euler (division, square root). It answers the open half of question 5. The gain is not sure: `S1-R3` measured none on a loop that the compiler already handles well. So its first step must be a small measurement on the loop of the skeleton, with a limit written before.
- **Option B: second order in space** (reconstruction with a limiter) as a new block on the same loop. More useful physics, but new bounds and a new positivity proof are needed.

## Not proved in this phase

- That a run returns `ok`. It is a run-time result.
- Positivity or stability on the skeleton, and the results of `B-3` to `B-5` there.
- A theorem that links the exact flux of a block to its `f64` flux in the interface. `S1-5` does this for the gas model with Rusanov only.
- That a trait program is always fast: this is measured for these programs on one machine.

## Milestones

| ID | Final replay SHA | Gate rounds (proposal / implementation) | Axioms | Cold build | Peak RSS |
|---|---|---|---|---|---|
| [`S1-1`](../reviews/S1-1.md) (with `S1-R1`) | `5a6c5d4` | 1 / 1 | `∅` | `871s` | `12.67 GiB` |
| [`S1-R2`](../reviews/S1-R2.md) | `423f04f` | 1 / 1 | `∅` | `857s` | `13.31 GiB` |
| [`S1-2`](../reviews/S1-2.md) | `c07926d` | 1 / 1 | `∅` | `871s` | `13.50 GiB` |
| [`S1-3`](../reviews/S1-3.md) | `b3c08a4` | 1 / 1 | `∅` | `1046s` | `13.38 GiB` |
| [`S1-4`](../reviews/S1-4.md) | `4bd9847` | 1 / 1 | `∅` | `933s` | `13.21 GiB` |
| [`S1-5`](../reviews/S1-5.md) | `548cce5` | 2 / 1 | `∅` | `869s` | `13.01 GiB` |
| [`S1-6`](../reviews/S1-6.md) | `88ea1c3` | 1 / 1 | `∅` | `873s` | `13.30 GiB` |
| [`S1-R3`](../reviews/S1-R3.md) | `917810b` | 1 / 1 | `∅` | `1389s` | `10.85 GiB` |
