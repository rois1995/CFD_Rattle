# Phase 1A — Final Report (Euler 1D, Rusanov + Forward Euler, periodic, 80 cells)

One program: `//euler1d/solver:euler1d_solver`. It runs `cases/euler-density-wave.json` of CFD_Lean (pin `ae314335`): 80 cells, `gamma = 2`, adaptive CFL `0.4`, end time `0.125`, 95 steps. It is checked down to machine code (`o3 = True`, `fallback = False`), with **zero axioms**.

## Milestones

All were accepted by the reviewer (`claude-fable-5-2`, account `claude-personal`, from round 2 of `E1-R2` on; see each record). SHA is the one of the final replay. Rounds: proposal / implementation.

| ID | SHA | Rounds | Axioms | Warm build | Cold build | Peak RSS |
|---|---|---|---|---|---|---|
| `E1-R1` | `e4de23f` | 3 / 1 | ∅ | 2s | 1034s | 14.86 GiB |
| `E1-R2` | `27325a7` | 2 / 1 | ∅ | 3s | 3081s | 13.82 GiB |
| `E1-R3` | `e329afd` | 1 / 1 | `lem`, `eps` | — | 74s (sum of steps) | 3.56 GiB |
| `E1-1` | `04d203b` | 1 / 1 | ∅ | 1s | 1251s | 13.53 GiB |
| `E1-2` | `2b2aedf` | 1 / 1 | ∅ | 1s | 1331s | 13.60 GiB |
| `E1-3` | `ad46721` | 1 / 1 | ∅ | 17s | 1330s | 13.93 GiB |
| `E1-4` | `530380b` | 2 / 1 | ∅ | 19s | 1376s | 13.11 GiB |
| `E1-5` | `9cdafa5` | 1 / 1 | `lem`, `eps` | — | 79s (sum of steps) | 3.54 GiB |
| `E1-6` | `bc0e17c` | 1 / 1 | ∅ | 16s | 1181s | 13.26 GiB |

- `lem` is `Prim.Axiom.lem`, `eps` is `coded.Choice.eps`. Both come from the theorems translated from CFD_Lean (three in `E1-R3`; `CFDLean.Euler1D.step_admissible` in `E1-5`). No executable of Phase 1A uses a translated theorem.
- Warm build: library checks are cached. `1s` to `3s` means that this program was cached too. For `E1-3`, `E1-4` and `E1-6` the program itself was checked again.
- Cold build: all proofs are checked again, on 2 cores. Zero USB resets in every final replay.
- Free space at the end: `38.8 GiB` on 4TB, `67.0 GiB` on the SSD image.

## What is proved

**Machine code, `f64`, zero axioms**
- Each function returns exactly the IEEE formula in its contract, with no NaN, no panic and no index out of range (`E1-1` to `E1-4`).
- The loops over 80 cells are real loops, not unrolled (`E1-R1`, `E1-4`).
- For the constant state `(4, 4, 10)`, one step gives the same state back in all 80 cells (`E1-4`).
- If the program ends with code `0`, then 95 steps lead from the initial table to the end time, every state of the run is in the safe domain, and the result is equal to the reference table (`E1-6`).

**Exact real numbers, zero axioms**
- Conserved and primitive values, flux definitions, `|u| + c` bounds the three wave speeds (`E1-1`, `E1-2`).
- The Rusanov face is consistent (`E1-3`).
- The periodic step keeps the totals and every constant state, for any number of cells (`E1-4`).

**Exact real numbers, axioms `lem` and `eps`**
- One step keeps density and pressure positive if `lam * s ≤ 1`, with `s` not below any face speed (`E1-5`).

## What is only tested when the program runs
- The program returns `0`. This is seen, not proved.
- The domain test at each step is a run-time check. There is no proof that it never fires. If it fires, the exit code is not `0`.
- The two tables are the values of CFD_Lean (`scripts/e1_6_tables.sh`).

## Comparison with CFD_Lean

| | CFD_Lean `fv1d` | This program |
|---|---|---|
| Steps | 95 | 95 |
| End time | 0.125 | 0.125 |
| Final values (240) | reference | equal, tolerance zero |

The reference is the snapshot of step 95 that `fv1d` writes at the pin. The tolerance is zero because the values are in fact equal. `fv1d` prints the L1 errors to the exact solution: `2.2227e-2`, `4.4455e-2`, `4.4455e-2`. The final values are the same, so these errors also hold for this program. This is one test case. It is not a proof that the two programs always agree.

## What is still open
- How far the `f64` step is from the exact-real step (Phase 1B).
- Conservation of the totals in `f64`: only up to rounding, with no bound yet (Phase 1B).
- That the rounded time step meets the CFL rule of `E1-5` (Phase 1B).
- That the initial table holds the cell averages of the initial condition.
- Entropy, TVD and `L∞` bounds. That the wave speeds are the eigenvalues of the flux Jacobian.
- Other cases and other numbers of cells: the program has 80 fixed cells.

## For the owner to confirm
- `docs/STATUS.md` holds a summary of your design choices of 2026-12-24, written by the implementer (`E1-1`, implementation NOTE 3).
