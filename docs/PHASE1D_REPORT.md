# Phase 1D Report: Threads on the One Solver

Written by the implementer at the end of Phase 1D, as the owner asked on 2026-12-29 (`docs/STATUS.md`).

**In one sentence:** the solver runs on `2^depth` threads, on grids and on triangles, and the numbers are those of one core, bit by bit; this is a theorem for one step, and whole runs keep the contracts that they had.

`K` is the set of good states of the gas: positive density and positive internal energy. All results are for `f64`. All proofs are in Rattle, with **zero axioms**. The Architecture B bridge was not used. `CFD_Lean` starts no thread, so there was nothing to follow for the threads.

## 1. What is done

| Part | Result | Milestone |
|---|---|---|
| Work in parts | `blocks/crew`: if each part of a list is right, the whole list is right. It knows no flow and no mesh | `D1-1` |
| One step on threads | `blocks/teams`: the test of the cells, the fluxes, the new cells; for every flux, mesh, kind of states and number of lanes | `D1-1` |
| Same numbers | `step_twice`: the step on one core and the step on threads give the same bits, if both pass their run-time tests | `D1-1` |
| Whole runs | `blocks/march_teams`: the promises of the time loop of `R1-7` | `D1-2` |
| A whole program | `run_teams`: five runs of Phases 2A and 2B, each with 1, 2 and 4 threads; the contract is on code `0` | `D1-2` |
| Times | below; no limit, no theorem | `D1-2` |

**Why the order of the threads cannot change a bit.** Each thread writes only its own part of a list, and reads only data that nobody writes during the loop. No thread adds numbers of another one.

The plan had four milestones. They became two records: `D1-1` holds the first two, `D1-2` the last two.

## 2. Times

The gas, Rusanov, first order, SSP-RK3, 4 lanes, 32 steps for each run. Time that passes, median of 5 runs, two cores of this PC, from the evidence of `D1-2`:

```
TIME[grid_64]: 1 thread 0.3727s, 2 threads 0.2900s, no threads 0.3739s
RATIO[grid_64]: 2 threads / 1 thread 0.778, 1 thread / no threads 0.997
TIME[grid_256]: 1 thread 0.4429s, 2 threads 0.3120s, no threads 0.4503s
RATIO[grid_256]: 2 threads / 1 thread 0.704, 1 thread / no threads 0.984
TIME[grid_512]: 1 thread 2.1229s, 2 threads 1.4276s
RATIO[grid_512]: 2 threads / 1 thread 0.672
```

The replay of the reviewer, the same script on the same PC:

```
TIME[grid_64]: 1 thread 0.3724s, 2 threads 0.2878s, no threads 0.3293s
RATIO[grid_64]: 2 threads / 1 thread 0.773, 1 thread / no threads 1.131
TIME[grid_256]: 1 thread 0.4466s, 2 threads 0.2737s, no threads 0.4304s
RATIO[grid_256]: 2 threads / 1 thread 0.613, 1 thread / no threads 1.038
TIME[grid_512]: 1 thread 1.9262s, 2 threads 1.1909s
RATIO[grid_512]: 2 threads / 1 thread 0.618
```

The two samples differ by up to about `0.13` in a ratio, so read them as "about two thirds of the time", not as exact numbers.

The ratio "1 thread / no threads" goes from below to above `1` between the samples, so these numbers do not show what the cut into parts costs with one thread. With two threads the best possible ratio is `0.5`. Why it is not reached:
- the mean values of the stages, the copy of the cells and the size of the step stay on one thread;
- each loop starts a new thread; there is no pool that waits for work. This costs more on small grids;
- two cores share the memory.

More than two cores were not measured, because of the limit of two cores.

## 3. How many lines of the interfaces and of the solver changed

**Zero.** `git diff` between the end of Phase 2B and the end of Phase 1D is empty for all folders of `blocks/` that existed before, and for all old scripts. New folders:

| New | Lines of code | Lines of definitions and proofs |
|---|---|---|
| `crew` | 51 | 92 |
| `teams` | 249 | 374 |
| `teams_same` | 40 | 28 |
| `march_teams` | 229 | 185 |
| `turns_teams` | 53 | 3 |
| `programs/teams_plane` | 238 | 61 |
| `programs/run_teams` | 133 | 88 |

The counts leave out empty lines, `BUILD.bazel` and the negative tests. No check tests them.

**The price of zero changes: some loops exist twice.** `faces_part` and `cells_part` repeat two loops of `blocks/solver`; `blocks/march_teams` repeats the time loop of `blocks/march`. The formulas exist once. The contracts tie the two texts, so they cannot give different numbers when both accept a step. A later cleanup can remove the old texts: the loops with parts also run on one thread.

## 4. What is not proved

- That a run passes its tests, for any start (as before).
- That threads are faster. The times are measurements.
- That Linux gives a thread. If it refuses one, the program stops.
- The theorem "same numbers" is for one step. For whole runs, the contract of `run_teams` names the same end tables for 1, 2 and 4 threads. The program `same_bits` compares a run without threads with runs on 1, 2 and 4 threads at run time, by one number made from all bits.
- The number of parts is a power of two.
- `safe_step` (the step with the theorem of positivity and rounding) has no version on threads. The theorem of the step on threads gives its numbers, but not its test.

## 5. What comes next: one decision

**Option 1: second order (MUSCL) on triangles.** The analysis is ready (`docs/DESIGN_2B.md`, section 4). It needs one new trait and one new theorem. Its price: a time step about `2.2` times smaller.

**Option 2: more speed.** A pool of threads that wait for work, the last loops in parts, and one text for each loop.

**My choice: option 1.** First order smears the solution on triangles, so second order brings more than a few more percent of speed.

## 6. Milestones

| ID | Final replay | Cold build | Peak RSS |
|---|---|---|---|
| `D1-1` | `3e58ec0` | 1045 s | 13.86 GiB |
| `D1-2` | `8f1e25e` | 1158 s | 13.77 GiB |

At the end of the phase the old checks passed again: all 18 checks `S1-*`, `P1-*` and `V1-*`, on `13267c5`. The checks `R1-*`, `A2-*` and `B2-*` passed again in the final replay of `D1-2`. `blocks1d/`, `euler1d/` and `burgers1d/` did not change.
