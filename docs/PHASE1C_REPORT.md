# Phase 1C Report: Lanes inside the Solver

Written by the implementer at the end of Phase 1C, as the owner asked on 2026-12-25 (`docs/STATUS.md`). The owner chooses the next phase.

**In one sentence:** the solver can now work on 4 cells at a time, with the same bits and the same contracts as before; it is faster on large grids, the result is mixed on grids of 50 to 200 cells, and it is slower on 27 cells.

A *lane* is one of the 4 places in a wide number (`Simd<f64, 4>`). `W` is the number of lanes. All results are for one space dimension and `f64`. All native proofs have zero axioms.

## 1. The measured gain, for each case

Each number is a time divided by the time of **the scalar solver of today**. Below 1 is faster. "Gain" means at most `0.80` in every series (the limit of the owner). The column `W = 1` is the new code with one lane: it shows what the new form of the loops does without lanes.

**Whole programs, each on its own grid (`V1-6`)**

| Case | Cells | 4 lanes | `W = 1` | Result |
|---|---|---|---|---|
| `burgers-sine-minmod` | 27 | `1.37` to `1.43` | `1.30` to `1.36` | **slower** |
| `burgers-sine-unlimited` | 27 | `1.66` to `1.69` | `1.57` to `1.61` | **slower** |
| `burgers-sine-unlimited-fixed` | 200 | `0.64` to `0.70` | `0.89` to `0.94` | gain |
| `burgers-sine-unlimited-time` | 200 | `0.65` to `0.68` | `0.90` to `0.95` | gain |
| `burgers-square-wave` | 100 | `0.88` to `0.90` | `0.99` to `1.02` | no gain by the limit |
| shock tube, HLL | 50 | `0.82` to `0.89` | `0.87` to `0.91` | no gain by the limit |
| `E1-6` (the gas, Rusanov) | 80 | `0.91` to `0.97` | `1.09` to `1.13` | no gain by the limit |

**Whole steps on a large and on a small grid (`V1-2`, `V1-4`, `V1-5`)**

| Case | 4096 cells, 4 lanes | 4096 cells, `W = 1` | 80 cells, 4 lanes | 80 cells, `W = 1` |
|---|---|---|---|---|
| Burgers, Rusanov, first order | `0.73` to `0.76` | `0.97` | `1.10` to `1.11` (**slower**) | not measured |
| The gas, Rusanov, first order | `0.77` to `0.82` (no gain by the limit) | not measured | `0.92` to `0.96` | not measured |
| Burgers, Rusanov, minmod | `0.33` to `0.36` | `0.53` to `0.56` | `0.74` to `0.76` | `0.79` to `0.82` |
| The gas, HLL, first order | `0.46` to `0.48` | `0.57` to `0.61` | `0.65` to `0.68` | `0.71` to `0.72` |
| The gas, HLL, minmod | `0.45` to `0.47` | `0.68` to `0.70` | `0.76` to `0.80` | `0.86` to `0.90` |

How to read this:

- **A large part of the gain with HLL and MUSCL comes from the new form of the loops, not from the lanes.** On 4096 cells one lane alone takes `0.53` to `0.70`.
- **The lanes alone** (4 lanes against `W = 1`, 4096 cells) give about `0.61` to `0.67` with MUSCL, `0.78` to `0.84` with HLL first order, and about `0.75` to `0.78` for Burgers first order.
- **The face loop alone** (a draft, `V1-1`): `0.56` to `0.61` for Burgers and `0.54` to `0.59` for the gas, against the loop of the solver. Against the fastest scalar form that we wrote: `0.76` for Burgers, and `0.80` to `0.87` for the gas, which does not meet the limit.
- **27 cells are slower.** Most of the extra time comes from the form of the loops. The reasons were not measured.
- **What a check line tests:** at most `0.80` for the three cases of `V1-5` with 4096 cells and for the face loops of `V1-1` against the loop of the solver; at most `1.10` ("not slower") for Burgers and the gas with Rusanov on 4096 cells, for the three cases of `V1-5` with 80 cells, and for the whole programs with 50 to 200 cells. All other numbers are measured, not tested by a check line: the gain at 200 cells and at 80 cells, the slower cases, and all times with `W = 1`. The `W = 1` times of the `V1-5` cases come from programs that are not in the repository.
- The times are from this PC only, with other programs running.

## 2. What is written and proved once for all physics

- **The operations with `W` lanes** (`Wide`, `Roots`, `Choose`): sum, product, quotient, square root, choice. Each lane is equal to the scalar IEEE result.
- **Rusanov and HLL with lanes:** once for every model that has lanes.
- **The loops with lanes** (`Blocks` for first order, `SideBlocks` for MUSCL): once for every flux with lanes, every boundary, every mesh and every number of cells. `SideBlocks` is also written once for every reconstruction with lanes.
- **The solver does not change.** `run`, its laws (totals, constant state) and its contract hold with lanes, because `Fast` is one more `Space`.
- `W = 1` and `W = 4` use the same text.

## 3. What asked for new work

| Piece | New proofs? | Why |
|---|---|---|
| Burgers with Rusanov, first order | many | the first piece: the lane interface and the loops |
| Division and square root, the gas | many | each result must be finite in each lane |
| HLL | many (434 lines) | branches become choices; the quotient that is not used must be safe |
| MUSCL, values at the faces | many (280 lines) | each number on the way must be finite |
| MUSCL, loops | many (754 lines) | the face values are not the cells |
| SSP-RK2, SSP-RK3 | none | `run` is written for every time method |
| Outflow | none | the two end faces stay scalar |
| Cells of different widths | none (first order), about 15 lines (MUSCL) | the mesh factors are copied into columns |
| Number of cells not a multiple of 4 | none (first order); part of the new loops (MUSCL) | the rest is done one face at a time |
| The programs of `P1-8` | 2 lines for each program | only a name for the proof of `main` |

## 4. What is not proved

- That a run is `ok`, or that a program gives code `0`. The programs test it. Four programs with lanes have a contract on code `0`: `lanes_euler` and the three of `V1-6`.
- That the solver with lanes and the scalar solver give the same `ok`. This is open for every flux.
- One theorem that says "the two ends are equal if both runs are `ok`" exists only for Rusanov with first order (`run_both`). For HLL and MUSCL it is proved that each step of a run with lanes uses the scalar formulas; the comparison of the two ends is a run-time test.
- That the compiler uses 4-lane instructions. We looked at the machine code of the face loops (`V1-1`), but this is not a proof.
- Speed. All times are measurements.
- Rounding bounds and positivity, stated again for a run with lanes.
- Lanes in the update of the cells and in the stages: this code is still scalar.
- A theorem that links these programs to the definitions of `CFD_Lean`. The equal bits are a comparison of numbers. `CFD_Lean` has no lanes at the pin.

## 5. What I advise next (two options)

- **Option 1: Phase 2A, the gas in two dimensions on a square mesh.** The lanes help on long lines of cells, and a 2D grid has many of them. The blocks for flux, model, reconstruction and time can be tried on a new shape of mesh. It is a change of order in the roadmap (`1D` comes first there).
- **Option 2: Phase 1D, threads.** It follows the roadmap. But the grids in one dimension are small, and on 27 cells even the lanes cost more than they give.

**I would take option 1.** In both cases a small first step is useful: use the scalar loops when the grid is small.

## 6. All closed promises still hold

At the end of the phase all 8 checks `S1-*`, all 6 checks `P1-*` and the older checks `V1-2`, `V1-4` and `V1-5` passed again (`reviews/V1-6.final-replay.log`). No older folder changed, except that `blocks1d/lanes` and `blocks1d/same` got new lines; no line was removed there. No milestone is parked. `V1-1` and `V1-3` are inside `V1-2`.
