# Phase 2A Report: the Gas in 2D on the One Solver

Written by the implementer at the end of Phase 2A, as the owner asked on 2026-12-27 (`docs/STATUS.md`).

**In one sentence:** the solver of Phase 1R runs Burgers and the gas in 2D, with no change of the solver; the results are those of the program `fv2d` of `CFD_Lean`, bit by bit, in five runs. Three are cases of `CFD_Lean`; two are cases written here.

`K` is the set of good states: for Burgers, values between two limits; for the gas, positive density and positive internal energy. All results are for `f64`. All proofs are in Rattle, with **zero axioms**. The Architecture B bridge was not used.

## 1. How many lines of the interfaces and of the solver changed for 2D

**Zero.** The goal is reached. `git diff` between the end of Phase 1R and the end of Phase 2A is empty for these folders of `blocks/`:

| Folder | What it is | Lines of code | Lines of definitions and proofs |
|---|---|---|---|
| `interfaces` | the laws of the blocks | 458 | 1086 |
| `solver` | one step | 203 | 695 |
| `march` | the time loop | 254 | 329 |
| `methods` | forward Euler, SSP-RK2, SSP-RK3 | 72 | 176 |
| `fluxes/rusanov`, `fluxes/hll` | the two fluxes | 134 | 594 |
| `reconstructions` | first order is in `boundaries`; here the slopes | 117 | 536 |
| `near` | from exact numbers to `f64` | 110 | 1114 |
| `theory` | the theorems for exact numbers | 160 | 1023 |
| `lanes`, `clocks` | equal results for every number of lanes; the step size | 122 | 181 |

One word changed in the older models: `pub` before one lemma of the 1D gas, so that the 2D gas can use it. One comment changed in two older programs (`run_euler`, `near_plane`).

## 2. What was used again with no change, and what was not

| Piece | In 2D | Why |
|---|---|---|
| theorem "the new cell stays in `K`" (exact numbers) | used again, no new line | it speaks about any mesh and any model |
| Rusanov, HLL | used again | they ask the model only for its laws |
| SSP-RK2, SSP-RK3, the time loop | used again | they know only cells |
| `safe_step` (positivity in `f64`, first order, forward Euler) | used again | it asks the model for two laws |
| lanes | used again | the numbers of the faces go along the rows |
| MUSCL with minmod | used again | the grid says which sides are opposite |
| free outflow | used again | the grid can be open |

New, because it is new physics or a new mesh:

| New library | Lines of code | Lines of definitions and proofs |
|---|---|---|
| `meshes/grid` (the grid) | 287 | 1159 |
| `meshes/paired` (slopes with the order of the sides of `CFD_Lean`) | 31 | 26 |
| `rates` (step size from the rates of the cells) | 44 | 185 |
| `models/burgers2` | 80 | 514 |
| `models/gas2` | 165 | 2389 |
| `boundaries/wall` | 37 | 189 |

- The largest part is the gas: 2389 lines. 1110 new lines (code and proofs) of the gas are only for the rounding (`A2-4`); for Burgers they are 266. The formulas in 2D are other formulas, so each `f64` operation needs its own bound again.
- What did **not** match: `CFD_Lean` has slopes without a limiter in 2D with another formula. They were left out.

## 3. Measured times

`scripts/blocks_time2.sh 3`, median of 3 runs, one core of this PC, other work was running. There is no limit in this phase. The gas, Rusanov, first order, SSP-RK3. Each program does the same number of cell updates.

| Grid | 1 lane | 4 lanes | 4 lanes / 1 lane |
|---|---|---|---|
| 16 x 16 | 0.2696 s | 0.3510 s | 1.30 |
| 64 x 64 | 0.2737 s | 0.3216 s | 1.18 |
| 256 x 256 | 0.3213 s | 0.3557 s | 1.11 |

(From the evidence of `A2-6`.)

- **Four lanes are slower than one lane.** The solver fills the lanes one number at a time, and many loops go cell by cell. How much each one costs was not measured.
- 2D was not compared with a hand-written 2D code. There is none in this repository.

## 4. What is not proved

- That a whole run passes its tests, for any start. That every state is in `K` is a test at run time of each state.
- Rounding for more than one step, for the stages of SSP-RK2 and SSP-RK3, for HLL and for slopes.
- For the gas, that slopes give face states in `K`. This is a test at run time.
- That the scheme goes to the solution of the equations when the grid gets finer.
- The wall: the theorem "no mass and no energy goes through" is for exact numbers, with Rusanov, for a wall along `x` or along `y` (one part of the area is zero). No theorem ties it to `Grid`. `CFD_Lean` has no case with a wall in 2D to compare.
- The gas with HLL in 2D has no reference in `CFD_Lean`.
- Two of the five runs that we compare with `fv2d` use case files written here (minmod in 2D). Their numbers come from the program `fv2d` of `CFD_Lean`.
- The grid takes only cells with a volume of at least `1/1024`. For the case with 64 x 64 cells all lengths and times were taken two times as large.

## 5. Two options for the next phase

**Option 1: Phase 2B, triangles.** The laws of the mesh do not ask for rectangles: they ask for areas that add to zero. Both models work with slanted areas. `CFD_Lean` has cases with triangles to compare with. Risk: opposite sides do not exist in a triangle, so MUSCL needs another law.

**Option 2: Phase 1D, threads.** Many cores work on one step. Gain: speed. Risk: the loops of the solver change, and its proofs with them.

**My choice: option 1.** It tests the main promise of Phase 1R (a new mesh, not a new solver) in the hard case. If triangles ask for a change of the solver, it is better to know it before threads are built on it. This changes your order of 2026-12-27, where Phase 1D comes next. So it is your decision.

## 6. Milestones

| ID | Final replay | Cold build | Peak RSS |
|---|---|---|---|
| `A2-1` | `eb1dfbe` | 1372 s | 13.44 GiB |
| `A2-2` | `dafdc3b` | 1292 s | 10.05 GiB |
| `A2-3` | `cd4716e` | 1047 s | 9.41 GiB |
| `A2-4` | `6d63bdc` | 1036 s | 9.51 GiB |
| `A2-5` | `657976b` | 1038 s | 13.45 GiB |
| `A2-6` | `9311a3b` | 1129 s | 13.57 GiB |
| `A2-7` | `aec4547` | 1062 s | 13.66 GiB |

At the end of the phase the old checks passed again: all 18 checks `S1-*`, `P1-*` and `V1-*`, on `f5b4d08`. `blocks1d/`, `euler1d/` and `burgers1d/` did not change.
