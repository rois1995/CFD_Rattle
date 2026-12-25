# Phase 1B Report: Floating-Point Error Bounds (Euler 1D)

Written by the implementer at the end of Phase 1B, as the owner asked on 2026-12-25. The next phase is Phase 1S (block structure), by a later owner decision of the same day (`docs/STATUS.md`).

**In one sentence:** one `f64` step of the 80-cell Euler program is close to the exact step from the same cells, with proved numbers, and the totals of mass, momentum and energy move by a proved small amount per step, for any number of steps in the domain.

"Domain" is `StateDomain` of `E1-1`: `1/16 ≤ rho ≤ 16`, `|m| ≤ 64`, `0 ≤ E ≤ 1024`, computed pressure not below `2^-10`. The program tests it at run time before each step. All step results use `gamma = 2` and 80 cells.

## (a) What holds for runs of any length

This bound still needs the domain check of list (b): there is no result without it.

| Result | Bound | Milestone |
|---|---|---|
| Totals after `N` steps, for every `N` | density `N 2^-40`, momentum `N 2^-36`, energy `N 2^-31` | `F1-8` |

The bound grows linearly with `N`. The theorem has no upper limit on `N`. But it speaks only of runs of this case, which end at time `1/8`: such a run has at most about 30 000 steps (rough count by hand). The program itself stops after 200 steps, and the reference run takes 95. Another end time needs other definitions and a new check of the proofs. That was not tried.

## (b) What holds only while the check at each step passes

If the check fails, the program ends with a non-zero exit code and nothing below is promised for that state.

| Result (one step, from the same `f64` cells) | Bound | Milestone |
|---|---|---|
| Pressure | `2^-28` on the box (this one does not need the pressure check), `2^-36` on the domain | `F1-1`, `F1-2` |
| Velocity, momentum flux, energy flux | `2^-44`, `2^-35`, `2^-26` | `F1-2` |
| Sound speed, `\|u\| + c` | `2^-25`, `2^-24` | `F1-3` |
| Rusanov face (mass, momentum, energy) | `2^-20`, `2^-17`, `2^-14` | `F1-4` |
| New cell, with `lam = dt / dx` | `lam 2^-19 + 2^-35`, `lam 2^-16 + 2^-32`, `lam 2^-13 + 2^-29` | `F1-5` |
| Totals in one step | `2^-40`, `2^-36`, `2^-31` | `F1-6` |
| Time step rule of `E1-5` | `lam s ≤ 1/2` after all roundings | `F1-7` |
| New cell has positive density and positive exact pressure | only if the exact step has the margin named in `F1-7`; that it has the margin is not proved | `F1-7` |

`F1-8` in list (a) also needs the check before every one of its `N` steps.

The one-step facts are in the contract of `step_f64`. Exit code `0` of the program does not state them.

## (c) What is not proved

- **The distance between the `f64` run and the exact run over many steps.** The one-step bounds do not add up to such a bound: an error in one step changes the next steps. The owner removed this from the plan, because a bound of this kind grows exponentially.
- **That the check always passes.** It is a run-time check.
- **That the exact step has the margin of `F1-7`.** `E1-5` gives only "more than zero", and the checker does not apply it to the `f64` cells (it is in another crate; the match of the definitions is by reading).
- **The error against the true solution of the Euler equations** (discretization error).
- **The error of the time step itself:** `F1-5` uses the same `f64` value of `lam` on both sides.
- **Sharp bounds.** All bounds are absolute and cover the whole domain. In the reference run the measured errors are much smaller (background, not checked).
- **Entropy, TVD or `L∞` stability**, also in exact numbers.

## Which milestones can be used again

"Again" means that the statement and the proof stay, or change only in names. This table is a judgement of the implementer. Nothing in it was tried.

| Milestone | HLL | RK2 / RK3 | 2D |
|---|---|---|---|
| `F1-1` pressure | again | again | redo: the kinetic energy has a second momentum |
| `F1-2` velocity, flux | again | again | redo the flux; the velocity proof is used once per direction |
| `F1-3` sound speed, wave speed | sound speed again; new work for `u - c` and `u + c` | again | again, with the normal velocity |
| `F1-4` face | redo: HLL has a division and branches | again | redo: normal vectors and one more component |
| `F1-5` one step | redo the face part, keep the update part | again for each stage; new work to combine the stages | redo: four faces per cell and another sum |
| `F1-6` totals in one step | same idea; redo the size of the faces | again for each stage; new work for the averages | same idea; redo the sum over the mesh |
| `F1-7` rule and margin | redo: HLL needs its own positivity theorem | again for each stage, if each stage state is in the domain | redo: another time step rule |
| `F1-8` any number of steps | again, with the new numbers of `F1-6` | again, with the new numbers | again, with the new numbers |

The general lemmas (one rounding, products, quotients, square root, sums) are used again in all three cases.

## Milestones

| ID | Final replay SHA | Gate rounds (proposal / implementation) | Axioms | Cold build | Peak RSS |
|---|---|---|---|---|---|
| [`F1-1`](../reviews/F1-1.md) | `50488f7` | 1 / 1 | `∅` | `874s` | `13.74 GiB` |
| [`F1-2`](../reviews/F1-2.md) | `fe4c8c6` | 1 / 1 | `∅` | `1077s` | `13.66 GiB` |
| [`F1-3`](../reviews/F1-3.md) | `fa02a0b` | 1 / 1 | `∅` | `1302s` | `13.40 GiB` |
| [`F1-4`](../reviews/F1-4.md) | `57c3e1b` | 1 / 1 | `∅` | `1256s` | `13.16 GiB` |
| [`F1-5`](../reviews/F1-5.md) | `0a1801f` | 1 / 1 | `∅` | `859s` | `13.47 GiB` |
| [`F1-6`](../reviews/F1-6.md) | `82e7f8a` | 1 / 1 | `∅` | `1062s` | `13.30 GiB` |
| [`F1-7`](../reviews/F1-7.md) | `c0cbd43` | 1 / 1 | `∅` | `1307s` | `12.96 GiB` |
| [`F1-8`](../reviews/F1-8.md) | `0c82b03` | 1 / 1 | `∅` | `854s` | `13.71 GiB` |

All native proofs have zero axioms. `E1-5` (Phase 1A, exact numbers) uses `lem` and `eps` through the bridge.
