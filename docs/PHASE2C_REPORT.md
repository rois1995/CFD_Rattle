# Phase 2C Report: Second Order on Triangles

Written by the implementer at the end of Phase 2C, as the owner asked on 2026-12-29 (`docs/STATUS.md`).

**In one sentence:** the one solver now runs with second order (MUSCL with the factor of Barth and Jespersen) on triangles, with no changed line in the solver, and in a smooth case it is about 67 times nearer to the exact answer than first order on the finest mesh of the test.

`K` is the set of good states: positive density and positive internal energy for the gas, an interval for Burgers. All proofs are in Rattle, with **zero axioms**. The Architecture B bridge was not used.

## 1. What is done

| Part | Result | Milestone |
|---|---|---|
| The exact theorem | `blocks/splits`: a cell with any number of sides stays in `K` if the states at its sides are in `K`, for a smaller step; it holds for every mesh, model and flux with their laws | `C2-1` |
| Triangles, exact | the mean of the three states is the cell; a linear field comes back without error, with the gradient of the plane and the factor `1`; with the factor of Barth and Jespersen each component stays between two limits | `C2-1` |
| The code | `blocks/tilts`: gradient, factor and states at the sides in `f64`; the code gives the written formulas, bit by bit; all lengths are without rounding error | `C2-2` |
| First runs | a linear field comes back bit by bit on 23 and on 616 faces; Burgers and the gas, Rusanov and HLL, 1 and 4 lanes | `C2-2` |
| A whole program | `run_second`: 32 steps of the gas on 32 uneven triangles; code `0` means that these steps are those of the written scheme and that every state is in `K`; 1, 2 and 4 threads give the same bits | `C2-3` |
| Accuracy | `bump_run`: below | `C2-3` |

**A surprise.** `docs/DESIGN_2B.md`, section 4, expected a new law in the interface of the meshes. It was not necessary: equal shares for all sides work on every mesh.

## 2. Accuracy

A smooth bump of the density moves with the gas by a quarter of the square. The exact answer is known. Mean distance from it (code `0` of `bump_run` tests an interval of about 9 % around each number):

| Squares (two triangles each) | First order | Second order |
|---|---|---|
| 16 x 16 | 0.02076 | 0.004315 |
| 32 x 32 | 0.01495 | 0.000760 |
| 64 x 64 | 0.00967 | 0.0001435 |

From mesh to mesh, second order gets more than `5` times nearer. First order gets about `1.4` to `1.55` times nearer. In this case second order on 16 x 16 squares is better than first order on 64 x 64 squares. This is a measurement of one case, not a theorem.

## 3. Times

The gas, Rusanov, SSP-RK2, 4 lanes, 32 steps on `32768` triangles. Time that passes, median of 5 runs, two cores of this PC, from the evidence of `C2-3`:

```
TIME[triangles]: first order 1 thread 0.1365s, first order 2 threads 0.0838s, second order 1 thread 0.6020s, second order 2 threads 0.5409s
RATIO[triangles]: second / first order 4.41 (1 thread), 6.45 (2 threads); 2 threads / 1 thread 0.614 (first order), 0.899 (second order)
```

For the same number of steps, second order costs about `4.4` times more with one thread. But for the same error it is cheaper: 16 x 16 squares with second order are better than 64 x 64 squares with first order.

**Threads help little here.** In second order two threads save only about 10 % of the time. The two threads together use about 40 % more processor time than one thread. The cause is not known. It is open work.

One reason for the cost of second order: the code makes the gradient of a cell again at each of its three sides. This keeps the solver unchanged. A table of gradients, made once for each step, would save this work, but it needs a change in the interface.

## 4. How many lines of the interfaces and of the solver changed

**Zero.** `git diff` between the end of Phase 1D and the end of Phase 2C is empty for all folders of `blocks/` that existed before, and for all old scripts. New folders:

| New | Lines of code | Lines of definitions and proofs |
|---|---|---|
| `splits` | 89 | 853 |
| `programs/splits_run` | 54 | 4 |
| `tilts` | 194 | 998 |
| `squares` | 100 | 4 |
| `programs/triangles_second` | 166 | 12 |
| `programs/run_second` | 83 | 79 |
| `bump` | 139 | 34 |
| `programs/bump_run` | 39 | 4 |
| `turns_tilts` | 53 | 3 |

The counts leave out empty lines, `BUILD.bazel` and the negative tests. No check tests them.

## 5. What is not proved

- That the `f64` states at the sides are near the exact ones. The links from the code to the exact theorem are in exact numbers.
- That the states at the sides are in `K` for the gas. The solver tests each one at run time (a box inside `K`) and stops at the first one that does not pass.
- `safe_step` (positivity and rounding in `f64`) for second order.
- The order of accuracy.
- `CFD_Lean` has no case of second order on triangles at the pin, so no numbers were compared with it.

## 6. What comes next: one decision

**Option 1: a guard for bad states.** If a state at a side does not pass the test, this cell uses first order in this step, and the run goes on. Then second order can run on strong shocks. It needs one new test in the interface of the states.

**Option 2: real meshes and real walls.** Read a mesh from a file, more kinds of boundary, a flow around a body.

**My choice: option 1.** It is small, and without it a strong shock stops the run.

## 7. Milestones

| ID | Final replay | Cold build | Peak RSS |
|---|---|---|---|
| `C2-1` | `5ac8393` | 1019 s | 9.78 GiB |
| `C2-2` | `0c200de` | 1057 s | 14.17 GiB |
| `C2-3` | `0d33364` | 1155 s | 10.29 GiB |

At the end of the phase the old checks passed again: all 18 checks `S1-*`, `P1-*` and `V1-*`, on `b6193bc`. The checks `R1-*`, `A2-*`, `B2-*` and `D1-*` passed again in the final replay of `C2-3`. `blocks1d/`, `euler1d/` and `burgers1d/` did not change.
