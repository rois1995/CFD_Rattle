# Phase 2B Report: Triangles on the One Solver

Written by the implementer at the end of Phase 2B, as the owner asked on 2026-12-28 (`docs/STATUS.md`).

**In one sentence:** the solver of Phase 1R runs the gas in 2D on triangles, with no change of the solver; the results are those of the program `fv2d` of `CFD_Lean`, bit by bit, in three runs. One is a case of `CFD_Lean`; two are cases written here.

`K` is the set of good states of the gas: positive density and positive internal energy. All results are for `f64`. All proofs are in Rattle, with **zero axioms**. The Architecture B bridge was not used.

## 1. The five goals of the owner

| Goal | Result | Milestone |
|---|---|---|
| 1. A verified validator of triangle meshes | done. If `check` returns `true`, all laws of a mesh hold: indices in range, each face on the right cells, areas of each cell that add to zero, positive volumes. It does not see overlaps or cracks, and it can refuse a good mesh | `B2-1` |
| 2. The gas in 2D with Rusanov, first order, on the existing solver | done | `B2-2` |
| 3. Conservation, positivity, rounding from the theorems of Phase 1R | done for one step. No theorem of Phase 1R changed | `B2-3` |
| 4. Bit by bit against `CFD_Lean` | done: `fixed-euler-triangles`, and two own cases with numbers from `fv2d` | `B2-2`, `B2-5` |
| 5. MUSCL, analysis only | done: `docs/DESIGN_2B.md`, section 4. No code | `B2-4` |

`B2-4` has no gate of its own: a text without code cannot move a cell of `docs/BLOCKS.md`. It was reviewed together with `B2-5`.

## 2. How many lines of the interfaces and of the solver changed

**Zero. There is no exception to write down.** `git diff` between the end of Phase 2A and the end of Phase 2B is empty for all folders of `blocks/` that existed before, and for all scripts. The phase only adds folders and files:

| New | Lines of code | Lines of definitions and proofs |
|---|---|---|
| `meshes/triangles` | 339 | 1166 |
| `cases2_triangles` | 175 | 171 |
| `programs/triangles_run` | 194 | 3 |
| `programs/triangles_gas` | 75 | 3 |
| `programs/near_triangles` | 169 | 114 |
| `programs/run_triangles` | 81 | 55 |

The counts leave out empty lines, `BUILD.bazel` and the negative tests. No check tests them.

## 3. The two obstacles

**Areas larger than `1`.** The case `fixed-euler-triangles` has areas with a part of `2`; the interface allows `1`. All lengths and the time step were taken times `1/2`. The cells do not change, and the program confirms it bit by bit. No interface changed.

**The time step.** The time step of the case is about `2.2` times too large for the test of `safe_step`, and also too large for the exact theorem. So there are two separate answers:

| | Time step of the case | A quarter of it |
|---|---|---|
| same bits as `fv2d` | yes, 1 step | yes, 8 steps |
| each new cell in `K` by the theorem of `safe_step` | no: the test refuses the step | yes: the test passes in each step |

In the first run every state is still tested at run time, and it is in `K`.

## 4. What is not proved

- That a run passes its tests, for any start.
- Rounding for more than one step, for other time methods, for HLL.
- That the mesh is the one the user wants: cells can overlap, and a crack counts as two boundaries.
- Limits of the validator: corners on multiples of `2^-20` from `0` to `2^20`; sides at most `1` in `x` and in `y`; cell areas from `1/1024` to `1024`.
- Walls, the CFL rule and SSP methods with the gas on triangles were not run against `CFD_Lean`. The program of `B2-1` runs Burgers with SSP-RK3 on triangles, without a reference.
- The lists of the mesh are written in the program. There is no reader of files, and no script compares the lists with the case file. The tie is the equal bits at the end.
- The analysis of MUSCL is algebra by hand. No machine checked it.
- Times on triangles were not measured.

## 5. MUSCL in short

A triangle has three sides, and no two are opposite. So the law `Pairs` cannot hold. The law that fits needs weights for the states at the sides (`1/3` each) and inner areas that close each part of the cell. Its price: for equilateral triangles the time step of the theorem is about `2.2` times smaller than for first order. The solver would not change; one new trait in the interface and one new theorem are needed. `CFD_Lean` has no MUSCL on triangles at the pin, so there are no reference numbers.

## 6. What comes next

You already chose: **Phase 1D, threads.** One thing to decide before it starts:

**Option 1: threads on the 2D solver, with the faces of a mesh cut into parts.** Triangles show what this needs: two faces of different parts can touch the same cell. The solver already goes over the cells and reads the faces, so each core can write only its own cells.

**Option 2: threads first on a line, then on 2D.** Easier proofs at the start, but the work on a line is small, so the gain is hard to see.

**My choice: option 1.** The loops are the same for every mesh, so one proof is enough.

## 7. Milestones

| ID | Final replay | Cold build | Peak RSS |
|---|---|---|---|
| `B2-1` | `6445417` | 1014 s | 10.09 GiB |
| `B2-2` | `94994f4` | 1021 s | 13.87 GiB |
| `B2-3` | `6cf927c` | 1019 s | 9.73 GiB |
| `B2-5` | `fd9ce9c` | 1033 s | 9.44 GiB |

At the end of the phase the old checks passed again: all 18 checks `S1-*`, `P1-*` and `V1-*`, on `e1d6a5c`. `blocks1d/`, `euler1d/` and `burgers1d/` did not change.
