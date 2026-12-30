# Phase 2F — Reuse the guarded states of a triangle

On the 32768-triangle case, the two-thread median fell from **857 ms to
239 ms**. All four components of every final cell matched the direct
2D reconstruction bit for bit. The stage table uses **96 bytes per triangle**,
or 3 MiB for this case.

## What changed

In [2D](PHASE2D_REPORT.md), a face requests one state from each adjacent
cell. Each request reconstructs all three candidates to make a common
decision. A triangle has three sides, so the direct source evaluates the
gradient and limiter nine times per component per stage, before counting
any repeated lanes at the end of a group. These are counts in the source.
The compiler can share some calculations.

[Staged](../blocks/prepared/src/lib.rt) reconstructs all three candidates
in one pass over cells. It evaluates the gradient and limiter once per
component and the joint guard once per cell. The four components therefore need four
plane and limiter evaluations per stage instead of 36. Each of the 64
stages in the timing case builds a fresh table. It holds three rows of four binary64
values per triangle in side order. The table leaves scope after the
flux evaluation. All face workers read the same rows.

To select this path, use `Staged { gamma }` as the traces of the scheme
and supply the same gamma to `GasPlane`. See [the verified example](../blocks/programs/staged_run/src/main.rt).
[Guarded](../blocks/guard/src/lib.rt) remains the direct reference.
The new [Traces](../blocks/interfaces/src/lib.rt) methods default to empty
storage and direct lookup. Both the serial solver and the threaded
driver now call [one face loop](../blocks/solver/src/lib.rt).
The low-level `faces_part` moved from `blocks_teams` to `blocks_solver`
and takes the extra slice. The usual `fluxes`, step and march interfaces
are unchanged.

## Measurements

[Independent gate replay](../reviews/F2-1.replay-2.log), Intel Core i7-9700,
four SIMD lanes, free outflow, gamma 1.4, Rusanov, 32 SSP-RK2 steps of
1/512 to 1/16. Each square in a 128 by 128 grid is split in two. Groups of
16 cells alternate between two states. Each of the four modes first
executes the small uneven-mesh theorem case. Measurements include process
startup, mesh construction, allocation and the checks for that mode. Both reconstructions
use the updated face loop in one executable. The comparison isolates the
choice of reconstruction under that solver.

| Threads | Direct | Staged | Speedup | Direct peak RSS | Staged peak RSS |
|---:|---:|---:|---:|---:|---:|
| 1 | 1677.285 ms | 284.484 ms | 5.90× | 7936 KiB | 11008 KiB |
| 2 | 857.152 ms | 238.600 ms | 3.59× | 7808 KiB | 10880 KiB |

Times and peak RSS are medians of eight runs after one warm-up per mode.
Speedup is the ratio of the two median times.
The [script](../scripts/staged_time.py) rotates their order on CPUs 0 and
1, pinning single-thread runs to CPU 0. RSS measures the process peak.
The median peak grew by 3072 KiB with either affinity, equal here to the
table payload. In other cases page and allocator effects may change this.
The first review found that Python's own peak distorted the direct
measurement. The corrected script uses GNU time to start each program.
Eight runs of `/bin/true` per affinity gave control peaks at most 1152 KiB.
Wall time includes starting taskset and GNU time. The
[corrected local measurements](../reviews/F2-1.timings-2.log) before
the replay gave 5.79× and 3.48×. No speed threshold was set.

Preparation runs serially. A second worker saves 16% of the staged wall
time on this workload. The measurement does not isolate the cost of each
part or predict scaling on other grids. No comparison to an external
solver or cluster run was made.

## What is proved

With a valid mesh, one row per cell and the finite component bound of
1024, [the proof](../blocks/prepared/proofs/Lib.antt) connects every stored
row to the 2D IEEE rule for that stage input. If one candidate fails, all
three rows contain the average. At a boundary the exterior state is the
adjacent average. D2-1's conditional gas property carries over by equality.
The gas must still pass its checks after an update.

Exit code 0 implies the same `UnevenGuarded` proposition as 2D, including
32 steps of size 1/256 to 1/8 on 32 uneven triangles. The theorem does
not assert that every run succeeds, give a second-order rounding bound
or name the final cells. There is no matching triangle case at the
CFD_Lean pin.

## What was tested

The program compares both states at every initial face of the three
18-cell counterexample rotations, affine field and pressure jump. It
compares final cells against direct scalar execution with staged scalar,
four lanes on one thread and four lanes on two threads. An invalid average
stops both scalar paths at step zero. It also compares the uneven case and
the four large runs. State comparisons use the full binary64 bit patterns.
The negative fixture duplicates the second side into the third. The
checker rejects it at the component loop invariant.

## Verification and regressions

[Milestone F2-1](../reviews/F2-1.md) passed both independent Claude reviews
on the second round. The [cold replay](../reviews/F2-1.final-replay.log)
at `8a50b00` gave a whole-program verdict with zero axioms. The executable
matched the verdict byte for byte. Build and execution took 1128 s on
two reserved CPUs. The combined build RSS sample peaked at 13.87 GiB.
The last replay sample showed 29.0 GiB free on the data drive and 53.1 GiB
on the toolchain volume, with no USB resets recorded.

[Regression results](../reviews/F2-1.regressions.log) cover all 42 older
groups. All 39 groups that fit the local limit passed in full, including
140 program runs, 130 negative tests, 5 machine-code checks and 24 timing
ratios. These counts include programs shared by several groups.

For `D1-1`, `D1-2` and `C2-3`, the contract checks, 14 negative tests
and 15 program verdicts passed. Eleven of those programs were also run
successfully. Four require four threads and remain pending on the updated
solver. They are `blocks_teams_plane`, `blocks_run_teams`, `same_bits`
and `blocks_run_second`. Results from before the change do not cover the
shared loop.

To repeat the new checks and timings locally, run these commands in order
at the repository root.

```bash
bash scripts/mount_toolchain.sh --check
~/.local/bin/agent-cpu --two env -u JAVA_HOME -u TR_SIGS JOBS=2 timeout --verbose -k 30 43200 bash scripts/blocks_check.sh F2-1 --warm
~/.local/bin/agent-cpu --two timeout --verbose -k 30 3600 python3 scripts/staged_time.py
```

## Next step

Proceed to phase 2E with real meshes and boundary data. Check the side
ordering, validated connectivity and exterior states on the first imported
cases before extending the free-outflow optimisation to new boundary laws.
