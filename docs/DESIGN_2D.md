# Phase 2D — One decision for all sides of a triangle

## Why the gas can fail

The componentwise bounds of the Barth and Jespersen limiter leave a gap.
Pressure depends on several components together. With gamma 2 and density 1,
pressure is `E - (mx² + my²)/2`. A reconstructed momentum and energy can each
lie between their own bounds and give negative pressure together.

Use `cut(3,3)` with free outflow. Set `[density, mx, my, E]` to `[1,0,0,1]`
except for cells 8 and 3. Their states are `[1,1,0,1]` and `[1,3,0,7]`.
All averages pass the gas test. In cell 8 the neighbours, in side order, are
3, 11 and 9. In units of one square the reaches and arms of C2-2 are both
`(-1,-2), (2,1), (-1,1)`. The change in momentum at the three midpoints is
`1, -1/2, -1/2`. The energy limiter gives zero slope since 1 is the minimum.

| Side | Old trace | Pressure | Selected trace | Pressure |
|---|---|---|---|---|
| 24 | [1,2,0,1] | −1 | [1,1,0,1] | 1/2 |
| 25 | [1,1/2,0,1] | 7/8 | [1,1,0,1] | 1/2 |
| 26 | [1,1/2,0,1] | 7/8 | [1,1,0,1] | 1/2 |

Replacing just the first trace would make the mean momentum 2/3.
Replacing all three gives the original mean of 1.

## The decision in the code

`Guarded { gamma }` implements the existing `Traces` for triangles and free
outflow. Supply the same gamma to the gas and the reconstruction. For a side
of cell `c`, compute its three C2-2 candidates from the current stage's
averages. Each candidate passes exactly when the following IEEE tests succeed.

- Gamma is in (1, 16], density in [1/16, 16], each momentum in [−64, 64]
  and energy in [0, 1024].
- After those checks, the scalar gas pressure is in [1/1024, 65536].

A failed comparison rejects the candidate. A single failure selects the cell
average on all three sides. Otherwise the three candidates are used unchanged.
The two cells sharing a face decide independently. Free outflow still uses the
cell average outside. The solver computes a single shared flux as before.
It still checks the averages, flux inputs and stage results. No value is clipped.

In exact arithmetic an interior face contributes the same flux with opposite
signs to the two volume-weighted cell balances. Those terms still cancel even
if only one cell drops to first order. The total changes by the boundary flux
at each Euler stage. SSP-RK2 combines the two stage balances with equal weights.
There is no new bound on the floating-point conservation error.

The gas trait promises an implication on success. A `Traces` instance also
needs the exact IEEE decision. The guard spells out the scalar comparisons,
calls the existing `pressure` function and uses the same gas lemmas. Every
call sees the stage passed by the solver. The three calls for a cell repeat
work. A later milestone can address that cost against this bitwise specification.

## What is proved

- `box_safe`, `passes-returns` and `accepted` connect the comparisons to
  `plane_good`. For arbitrary candidates, `choose-returns` proves both the
  bitwise rule and preservation of `plane_good` from the average.
- For a validated mesh, the size and length premises of `Traces` and an in-range
  side, `side-returns` proves the IEEE expression and, given a good average of
  this cell, positive density and internal energy of the returned state
  (`Gas2` via `plane_safe`). The `pair` proof relates both face values to the
  indexed formulas.
- In exact arithmetic a kept triple has the required mean by
  [`tilt_mean`](../blocks/splits/specs/Exact/Tilt.antt). A rejected triple has
  mean `(v + v + v)/3 = v`. This argument uses a common decision within a cell.
  It gives no equality of rounded means and no error bound on an update.
- Exit code 0 implies `UnevenGuarded`. The mesh of 32 uneven triangles
  validates and `Reaches` connects the given initial cells to some last cells
  at time 1/8 by 32 SSP-RK2 steps of size 1/256 with gamma 1.4 and Rusanov.
  The conclusion includes the stage checks. It is conditional on success.

## What is tested

`guard_run` checks the table above, rotates the offending neighbour to cell 11
and then 9, and compares all other face values with C2-2. The old scheme must
reject the original data before the first completed step. A negative-pressure
average must still stop the guarded scheme.

The counterexample, an affine density at rest and a pressure jump of 2048 to 1
at rest each run eight steps of size 1/65536. The test compares final bits with
one scalar lane, four lanes on one thread and four lanes on two threads.
The affine case also checks a nonconstant trace and the original scheme's
face and end values. The negative build tests the second candidate twice,
omitting the third. The expected proof failure is in `choose-returns`.

The correspondence in [DESIGN_2C.md](DESIGN_2C.md) still applies to the
candidates. The guard is local to this implementation. The pin of CFD_Lean
has no matching second-order triangle case. These cases measure neither
convergence nor speed. A step that violates the gas test can still fail.
