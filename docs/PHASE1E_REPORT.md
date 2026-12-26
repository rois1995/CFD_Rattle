# Phase 1E Report: Physics on the Block Skeleton

Written by the implementer at the end of Phase 1E, as the owner asked on 2026-12-25 (`docs/STATUS.md`). Phase 1C follows.

**In one sentence:** the solver now has seven block interfaces, each with at least two cases on the same loop, new physics plugs in without a change of the loops, and three whole programs that combine the new parts have a contract on exit code `0`.

All results are for one space dimension and `f64`. All native proofs have zero axioms.

## 1. Which blocks are real interfaces now

| Block | Trait | Cases that run on the same loop |
|---|---|---|
| Model | `ModelBlock` | Burgers, Euler (`gamma = 2`), `Gas` (free `gamma`) |
| Flux | `FluxBlock` | Rusanov, Lax-Friedrichs, HLL (`P1-3`) |
| Reconstruction | `Reconstruction` | constant, MUSCL with minmod (`P1-1`), MUSCL without a limiter (`P1-8`) |
| Time method | `Method` | forward Euler, SSP-RK2, SSP-RK3 (`P1-1`) |
| Boundary | `Ends` | ring, free outflow (`P1-1`) |
| Mesh | `Mesh` | equal cells (`Uniform`, `Spaced`), different widths (`P1-1`) |
| Time rule | `TimeRule` | fixed step, CFL step, step that adapts to the smallest width (`P1-8`) |

- The number of cells is chosen while the program runs (`P1-R1`).
- Optional laws: `NearFlux` and `NearModel` for rounding (`P1-7`).
- There are three copies of the loops, each with its own proofs. `blocks1d/core` (Phase 1S): ring, first order, forward Euler, size known to the compiler. `blocks1d/cells` (`P1-R1`): the same, with the size chosen at run time. `blocks1d/scheme` (`P1-1`): all the blocks above, size chosen at run time.

## 2. What is proved once

- **Loops, stages, time loop (`blocks1d/scheme`):** if a run returns `ok`, the result is a chain of steps, each number is its IEEE formula, and every state passed the domain test.
- **Totals:** in one exact Euler step they change only by the flux at the two ends. On a ring they do not change.
- **Constant state:** it stays constant in the exact step, for every reconstruction that meets its contract.
- **Rounding of a step and of the totals (`blocks1d/core`):** once for every flux with the law `NearFlux` (ring of equal cells, first order, forward Euler).
- **Rusanov:** the law `NearFlux`, once for every model with `NearModel`.
- **HLL:** finite result, IEEE formula and consistency, once for every model that gives its two signals.
- **Positivity (`P1-6`):** for the gas with Rusanov, forward Euler, first order: if the test before the step passes, the new `f64` cell has positive density and positive exact pressure.

## 3. The measured cost of each new part

Lines that are not empty and not only a comment.

| Part | Code | Definitions and lemmas | Proof | Changes of the solver |
|---|---|---|---|---|
| HLL and its signals for Burgers | 92 | 298 | 185 | 0 |
| `Gas` with its signals (mostly older text) | 73 | 284 | 260 | 0 |
| Rounding law, with Burgers and gas | 86 | 1658 | 75 | 0 |
| MUSCL without a limiter and the step that adapts | 114 | 39 | 350 | 0 |

Time against the older programs (limit `1.10`, final replays):

| Case | Time ratio |
|---|---|
| Number of cells chosen at run time, Euler (`P1-R1`) | `0.94` |
| New solver, Euler (`P1-1`) | `0.94` |
| New solver, Burgers with 8 cells (`P1-1`) | `1.03` |

A number below 1 means that the new solver was faster.

## 4. The whole programs (`P1-8`)

| Program | Parts | What code `0` means |
|---|---|---|
| `whole_burgers` | Rusanov, MUSCL (minmod and without a limiter), SSP-RK3 | four runs of 13, 13, 200 and 201 steps, from the start tables to the end tables |
| `whole_square` | Rusanov, MUSCL without a limiter, different widths, step that adapts | 42 steps from the start table to the end table |
| `whole_gas` | HLL, MUSCL with minmod, outflow, SSP-RK2 | 51 steps from the given start to some end; the end itself is a run-time test |

The five Burgers cases have the same bits in every cell as `CFD_Lean` at the pin. In three of them the end time differs in the last digits, because `CFD_Lean` does not add up the steps. For the gas program `CFD_Lean` has no case, so there is no reference.

## 5. What is not proved

- That a run is `ok`. The programs test it.
- How far a result is from the exact solution of the equations.
- Rounding bounds for HLL, MUSCL, SSP-RK2, outflow and different widths. For HLL the reason is a quotient that can be tiny (`P1-7`).
- Positivity for HLL, MUSCL and SSP-RK2.
- That the signals of HLL bound the wave speeds.
- A theorem that links these programs to the definitions of `CFD_Lean`. The equal bits are a test.
- The rounding bounds are safe, not sharp. In the Burgers case the total moves by about `0.008` where the bound is `4730` (in units of `2^-53`, for each cell and step).

## 6. A weak point

Rattle cannot import from a program. So some lemmas about the gas exist in several places. The bounds of `P1-7` and the positivity of `P1-6` are for `blocks1d/core`; the solver `blocks1d/scheme` does not have them.

## 7. All closed promises still hold

At the end of the phase all 8 checks `S1-*` and all 5 older checks `P1-*` passed again (`reviews/P1-8.final-replay.log`). No milestone is parked.
