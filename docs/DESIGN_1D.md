# Design of Phase 1D: Threads on the Solver

The rule of this phase: threads are a new way to run the loops of the solver, not a new solver. The formulas, the meshes, the fluxes and the contracts stay as they are. Each section says what a milestone adds, what it follows in `CFD_Lean` at the pin `ae314335`, and what it leaves out.

## 1. What `D1-1` Adds: One Step on Threads

**The idea.** A step has three loops: the test of the cells, the fluxes of the faces, the new cells. Each loop fills a list, and place `i` of the list depends only on data that no thread writes during the loop. So the list is cut into parts, and each thread fills its own part. Two threads never write the same place, and no thread adds numbers of another one. So the order of the threads cannot change a bit.

**The crew (`blocks/crew`).** This library knows no flow and no mesh. The trait `Work` says: this job can fill any part of two lists, and `done i x y` says what must be at place `i`. The function `split` cuts the lists in two halves, `depth` times, and gives each part to a thread. So there are `2^depth` parts. The theorem: if each part is right, the whole is right (`both_parts`). Rattle itself forbids two threads to write one place: `split_at_mut` gives two separate halves.

**The teams (`blocks/teams`).** The three loops of the solver as `Work`: `Faces`, `Cells`, `Tests`. The functions `tests`, `fluxes`, `advance` and `step` promise what `all_ok`, `fluxes`, `advance` and `step` of the solver promise. Three differences. All of them refuse a list with more than `2^60` places, so `advance` returns a `bool` here. The generic types must be `Sync`: threads may read them at the same time. And they end only if there is room for the locks (`2 + depth < lock_limit`); the functions of the solver always end.

**Same numbers (`blocks/teams_same`).** The contract of the solver gives one number for each place. So two functions with this contract give equal numbers. `step_twice` states it. If it returns `true` (both steps pass their tests), the step on one core with `W` lanes and the step on `2^depth` threads with `X` lanes give the same fluxes, speeds and cells, bit by bit. The two lemmas are those of `R1-6`.

**Two texts for two loops.** `faces_part` is the loop of `fluxes`, and `cells_part` is the loop of `advance`, on a part. The solver has these loops for all faces only, and closed code does not change in this phase. So these two loops exist twice. The theorem above is the tie: when both texts accept a step, they cannot give different numbers. The test of the cells has no second text: `Tests` calls `all_ok` of the solver on a part of the cells.

| `CFD_Lean` | Rattle | Status |
|---|---|---|
| no file starts a thread | `blocks/crew`, `blocks/teams` | new here; there is nothing to follow |
| the formulas of a step | not touched; the contracts are those of `R1-2` to `R1-6` | followed, as before |

**What is not said.** No theorem says that the threads are faster. A thread that Linux refuses stops the program (`docs/TCB.md`: resource limits). The number of parts is a power of two.

**Lines that changed in the interfaces and in the solver for this milestone: 0.**

## 2. What `D1-2` Adds: Whole Runs on Threads

**The time loop (`blocks/march_teams`).** The functions `stages`, `whole_step`, `run`, `go` and `reaches` have the promises of the same functions of `blocks/march`. Two differences: they end only if there is room for the locks and the functions of the generic types end, and they panic only if one of those functions panics. The word "thread" is not in a promise: a run is a run, the number of parts only says how it is computed. Each loop over faces or cells runs on `2^depth` threads. The mean values of the stages (`mix`), the copy of the cells and the size of the step stay on one thread. The size of the step is a constant, or it comes from a largest number over all faces or cells; to cut that search into parts, threads would have to join numbers. That is safe for a largest number, but it is not done here.

**A second text of the time loop.** `blocks/march` calls the loops of the solver by name. Closed code does not change in this phase, so the time loop exists twice. The formulas exist once: both texts promise `Runs` and `InK` of `blocks/march`.

**The whole program (`run_teams`).** It runs five runs of `A2-7` and `B2-5` again, each one with 1, 2 and 4 threads: the gas on a grid of `16 x 16` cells (first order with SSP-RK3; slopes with SSP-RK2), and the gas on triangles (three runs). Exit code `0` means the same as in those programs: the written steps lead from the first table to the last one, bit by bit, and every state on the way is in `K`.

| `CFD_Lean` | Rattle | Status |
|---|---|---|
| no file starts a thread | the time loop on threads | new here |
| the numbers of `euler2d-density-wave` and of `fv2d` | the tables of `A2-2`, `A2-5` and `B2-2` | followed, bit by bit |

**Times (`blocks/turns_teams`, `scripts/blocks_time3.sh`).** The gas on grids of `64 x 64`, `256 x 256` and `512 x 512` cells, Rusanov, first order, SSP-RK3, 4 lanes, 32 steps, with 1 and with 2 threads, next to the loop without threads. The script prints the time that passes, not the processor time. There is no limit. The gain cannot reach a factor of two: the mean values, the copy and the size of the step stay on one thread, and each cut starts a new thread; there is no pool. The program `same_bits` runs 32 steps on `64 x 64` cells without threads and with 1, 2 and 4 threads, and compares a number made from all bits of the end.

**Lines that changed in the interfaces and in the solver for this milestone: 0.**
