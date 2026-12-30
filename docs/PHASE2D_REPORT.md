# Phase 2D — Guarded gas reconstruction on triangles

A single bad side used to stop the run, even with valid averages in every
cell. On the [18-triangle example](DESIGN_2D.md) the pressure in cell 8
is 1/2, but MUSCL gives −1 on one side and 7/8 on each of the others.
The guarded scheme finishes eight steps where the original stops at time zero.

## What changed

[Guarded](../blocks/guard/src/lib.rt) uses the existing `Traces` interface.
The solver, interfaces, gas model and earlier reconstruction are unchanged.
At each stage a cell keeps all three MUSCL values if they pass the gas test.
Otherwise it uses its current average on all three sides. Changing only the
bad side in the example would change the mean momentum from 1 to 2/3.
Each interior face continues to use one flux with opposite signs in the
two cell balances. A bad average still stops the run. There is no clipping.

## What the proof covers

For a validated mesh and the state-size and length premises of `Traces`,
the code follows the specified IEEE rule. If the average meets `plane_good`,
the returned side has positive density and internal energy. The guard and the
flux must use the same gamma. The example uses free outflow and Rusanov.

For the [whole program](../blocks/programs/guard_run/src/main.rt), exit
code 0 implies that the supplied 32 uneven triangles validate and that
32 SSP-RK2 steps reach time 1/8 from the given cells, with the states in
the safe set. This statement is conditional on success. A time step can
still fail the stage tests. There is no new rounding bound for a full
second-order update and no proof of equality of rounded means.

## What the tests cover

| Case | Result |
|---|---|
| Offending neighbour in each of the three positions | Only the traces of cell 8 change. All three use its average. |
| Initial pressure −1 in a cell average | The guarded scalar solver refuses it at time zero. |
| Affine density at rest | A nonconstant trace survives. Every face value and the final cells match the unguarded calculation bit for bit. |
| Original counterexample, affine field and pressure jump of 2048 to 1 | Eight steps reach 1/8192. Final cells agree bit for bit for scalar, four lanes on one thread and four lanes on two threads. |
| Test the second side twice and omit the third | The build fails only in `choose-returns`, as expected. |

## Evidence and remaining checks

[D2-1](../reviews/D2-1.md) passed the independent
[proposal](../reviews/D2-1.proposal-1.md) and
[implementation](../reviews/D2-1.implementation-1.md) reviews on the first round.
The [cold replay](../reviews/D2-1.final-replay.log) rebuilt `406f596`.
It passed with zero axioms, an exact match between the executable and its
verdict and zero USB resets. The build and run segment took 981 s, with a
combined RSS sample of 9.38 GiB at peak. In the separate warm development
run the whole test executable took a median 6.29 ms over 11 invocations
including startup. That figure does not isolate the cost of the guard.

[Regression summary](../reviews/D2-1.regressions.log) on `8030572`

| Group | Result |
|---|---|
| C2-1, C2-2, all B2, A2 and R1 checks | 20 of 20 passed |
| Earlier S1, P1 and V1 checks | 18 of 18 passed with the original thresholds |
| D1-1, D1-2, C2-3 | Pending in full because four executables require four threads |

For the three pending checks, all 15 executable verdicts were checked separately.
The 11 executables within the two-worker limit exited with code 0. The
contract checks and 14 negative builds also passed separately. The runs of
`blocks_teams_plane`, `blocks_run_teams`, `same_bits` and `blocks_run_second`
are pending. No four-thread case was reduced to two. All builds and tests ran locally.

## Next step

Phase 2F precedes 2E. Start by measuring repeated work in the reconstruction.
The current `side` calls `tilt` three times. Each call recomputes the geometry,
gradient and limiter. The face loop asks for the same cell on all three sides.
The next implementation can compute the triple once per cell and stage, then
compare the selected values and final cells bit for bit with this version.
Measure the extra storage and the time before choosing a layout. Performance
comparisons with other codes come later.
