# Finite-Volume Block Map

Logical blocks mirror the `CFD_Lean` block contracts at pin `ae314335` (`CFDLean/Exec/FV/Contracts/Blocks/Interfaces.lean`): **Model**, **Flux**, **Mesh**, **Boundary**, **Reconstruction**, **Time**, plus **Execution** (`scalar-f64`, AVX2 SIMD, threads).

**Interface rule:** A block becomes an interface (trait/abstraction) in code **only when two real instances exist**. Before that, code stays concrete.

## Composition of One Time Step

```mermaid
flowchart LR
    U["U^n (State / Model)"] --> R["Reconstruction"]
    M["Mesh"] --> R
    B["Boundary"] --> R
    R --> F["Flux"]
    M --> F
    F --> T["Time (Update)"]
    U --> T
    E["Execution (f64 / SIMD / Threads)"] -.->|"executes"| R
    E -.->|"executes"| F
    E -.->|"executes"| T
    T --> U1["U^{n+1}"]
```

## Active Block Instances (Phases 0.5 and 1A)

Status taxonomy (`docs/STATUS.md`): `Planned` · `Implemented` · `Numerically tested` · `Formally specified` · `Partially proved` · `Fully proved under documented assumptions` · `Whole-program verified` · `Independently replayed`.

| Block | Instance | Phase | Exact-Real Spec | Exact-Real Stability | FP Error | Implementation | Whole-Program Exec | Lean Correspondence | Evidence |
|---|---|---|---|---|---|---|---|---|---|
| **Model** | `Burgers` | 0.5 | `Fully proved under documented assumptions` | `Fully proved under documented assumptions`\* | `Fully proved under documented assumptions` | `Implemented` | `Whole-program verified` | `B0-FLUX` (`Whole-program verified` for `consistent`; `face_self` `Planned`), `B0-STAB` (`Planned`) | [`B-1`](../reviews/B-1.md), [`B-2`](../reviews/B-2.md), [`B-3`](../reviews/B-3.md), [`B-4`](../reviews/B-4.md), [`B-5`](../reviews/B-5.md), [`0A-4`](../reviews/0A-4.md) |
| **Model** | `Euler-ideal-gas-1D` | 1A | `Fully proved under documented assumptions` (conserved values from primitive values, and back for `m` and `E`; flux definitions in primitive form; `|u| + c` bounds the three speeds. Not proved: that `(rho, m, E)` fix `(u, p, c)`; that the speeds are the Jacobian eigenvalues) | `Fully proved under documented assumptions` (invariant domain only: density and pressure stay positive for one step if `lam * s ≤ 1`. Not proved: `L∞`, entropy or TVD bounds; the sound speed of the new state; for `gamma = 2` the `f64` time step meets the rule with `lam s ≤ 1/2`, and the new `f64` cell has positive density and positive exact pressure (not the `f64` pressure formula) if the exact step has a margin (both for one step on 80 cells, all in the domain before the step, and only when `step_f64` returns `ok`; exit code `0` does not state it). Not proved: that the margin holds; that the exact step from the `f64` cells is positive (`E1-5` is not applied to them by the checker; the match of the definitions is by reading); that the run-time check always passes) | `Fully proved under documented assumptions` (absolute bounds, one step from the same cells and the same `lam`, `gamma = 2`, all cells in the domain, and only when `step_f64` returns `ok`: density `lam 2^-19 + 2^-35`, momentum `lam 2^-16 + 2^-32`, energy `lam 2^-13 + 2^-29`; parts: `F1-1` to `F1-4`. The totals are in the Mesh row (`F1-6`), positivity in the `Exact-Real Stability` cell of this row (`F1-7`). Not proved: any bound on the distance from the exact run over more steps) | `Implemented` | `Whole-program verified` (contract `GoodRun` for exit code `0`; that the tables come from CFD_Lean is `Numerically tested`) | `E1-STATE` (`Fully proved under documented assumptions` for `pressure_toConservative` and `face_consistent`, `d = 1`) | [`E1-R2`](../reviews/E1-R2.md), [`E1-R3`](../reviews/E1-R3.md), [`E1-1`](../reviews/E1-1.md), [`E1-2`](../reviews/E1-2.md), [`E1-3`](../reviews/E1-3.md), [`E1-5`](../reviews/E1-5.md), [`E1-6`](../reviews/E1-6.md), [`F1-1`](../reviews/F1-1.md), [`F1-2`](../reviews/F1-2.md), [`F1-3`](../reviews/F1-3.md), [`F1-4`](../reviews/F1-4.md), [`F1-5`](../reviews/F1-5.md), [`F1-7`](../reviews/F1-7.md) |
| **Flux** | `Rusanov` | 0.5 / 1A | `Fully proved under documented assumptions` | `Fully proved under documented assumptions`\* | `Fully proved under documented assumptions` | `Implemented` | `Whole-program verified` | `B0-FLUX` (`Whole-program verified` for `consistent`; `face_self` `Planned`), `B0-STAB`, `E1-FVP` (`Fully proved under documented assumptions`, exact-real `step_admissible`) | [`B-1`](../reviews/B-1.md), [`B-2`](../reviews/B-2.md), [`B-3`](../reviews/B-3.md), [`B-4`](../reviews/B-4.md), [`B-5`](../reviews/B-5.md), [`0A-4`](../reviews/0A-4.md), [`E1-R3`](../reviews/E1-R3.md) |
| **Mesh** | `periodic-uniform-1D` | 0.5 / 1A | `Fully proved under documented assumptions` | `Fully proved under documented assumptions`\* | `Fully proved under documented assumptions` | `Implemented` | `Whole-program verified` | `B0-STEP`, `B0-STAB`, `E1-FVP` (`Planned`) | [`B-2`](../reviews/B-2.md), [`B-3`](../reviews/B-3.md), [`B-4`](../reviews/B-4.md), [`B-5`](../reviews/B-5.md) |
| **Mesh** | `periodic-uniform-1D-80-loop` | 1A | `Fully proved under documented assumptions` (neighbours `right`, `left` on `0 .. n`; the step on them keeps the totals and every constant state, for any `lam`) | `Planned` | `Fully proved under documented assumptions` (change of the totals over the 80 cells in one `f64` step, `gamma = 2`, all cells in the domain, and only when `step_f64` returns `ok`: density `2^-40`, momentum `2^-36`, energy `2^-31`. After any number `N` of steps, if the domain check passes before each one: at most `N` times these bounds. In the contract only when `run_f64` returns `ok`; exit code `0` does not state it. Only runs of this case (end time `1/8`, CFL `0.4`, `dx = 1/80`); other end times are not covered. Not proved: the distance from the exact run; that the check always passes. Sums without the factor `dx`) | `Implemented` | `Whole-program verified` | — (`Planned`) | [`E1-R1`](../reviews/E1-R1.md), [`E1-4`](../reviews/E1-4.md), [`F1-6`](../reviews/F1-6.md), [`F1-8`](../reviews/F1-8.md) |
| **Boundary** | `periodic` | 0.5 / 1A | `Fully proved under documented assumptions` | `Fully proved under documented assumptions`\* | `Fully proved under documented assumptions` | `Implemented` | `Whole-program verified` | `B0-STEP`, `B0-STAB`, `E1-FVP` (`Planned`) | [`B-2`](../reviews/B-2.md), [`B-3`](../reviews/B-3.md), [`B-4`](../reviews/B-4.md), [`B-5`](../reviews/B-5.md), [`E1-4`](../reviews/E1-4.md) (Euler 1D, 80 cells) |
| **Reconstruction** | `piecewise-constant` | 0.5 / 1A | `Fully proved under documented assumptions` | `Fully proved under documented assumptions`\* | `Fully proved under documented assumptions` | `Implemented` | `Whole-program verified` | `B0-STEP`, `B0-STAB`, `E1-FVP` (`Planned`) | [`B-2`](../reviews/B-2.md), [`B-3`](../reviews/B-3.md), [`B-4`](../reviews/B-4.md), [`B-5`](../reviews/B-5.md) |
| **Time** | `ForwardEuler` | 0.5 / 1A | `Fully proved under documented assumptions` | `Fully proved under documented assumptions`\* | `Fully proved under documented assumptions` | `Implemented` | `Whole-program verified` | `B0-STEP`, `B0-STAB`, `E1-FVP` (`Planned`) | [`B-2`](../reviews/B-2.md), [`B-3`](../reviews/B-3.md), [`B-4`](../reviews/B-4.md), [`B-5`](../reviews/B-5.md), [`E1-4`](../reviews/E1-4.md) (Euler 1D, 80 cells) |
| **Execution** | `scalar-f64` | 0.5 / 1A | `Planned` | `Planned` | `Fully proved under documented assumptions` | `Implemented` | `Whole-program verified` | — (`Planned`) | [`B-2`](../reviews/B-2.md), [`B-4`](../reviews/B-4.md) |

*\*`Exact-Real Stability` (`B-5`) covers the 8-cell periodic Burgers incremental form, CFL `1/2`, and discrete maximum principle (`step_bounds`, zero axioms); classical flux monotonicity (`eval_mono_left`/`eval_anti_right`) and TVD (`step_totalVariation_le`) remain open exact-real obligations, and for Phase 1A Euler only the invariant domain is proved (`E1-5`: density and pressure stay positive for one exact-real step, axioms `lem` and `eps`).*

**Later phases (all `Planned`):** Phase 1B (`May ℝ` / `Near` FP refinement), Phase 1C (`AVX2-SIMD` Execution), Phase 1D (`multithread` Execution), Phase 1E (`SSP-RK2/3`, `HLL`, nonuniform 1D, BCs), Phase 2A–2B (2D Cartesian & unstructured triangles), Phase 3 (`MUSCL`, `WENO`, `Roe-3D`, median-dual tetrahedra).
