# CFD_Rattle — Milestone & Verification Status

## Status Taxonomy
`Planned` · `Implemented` · `Numerically tested` · `Formally specified` · `Partially proved` · `Fully proved under documented assumptions` · `Whole-program verified` · `Independently replayed`

## Milestone Tracker

| Milestone | Scope | Current Status | Notes / Artifacts |
|---|---|---|---|
| **Phase 0** | Toolchain bootstrap (4TB), external Bazel workspace, scalar + `f64` + whole-program + SIMD/thread smoke tests | `In progress (Bootstrap running)` | `rustup` (`nightly-2026-08-15` + `musl`) & `bazel 9.3.1` installed on 4TB; `bootstrap.sh` Stage 1 running cleanly under 2-core cap (`taskset -c 0,1`). |
| **Phase 0A** | Automatic Lean-to-AnTT translation (`antt/mathlib` pipeline, Lean 4.36.0 compat, `CFD_Lean` minimal slice, native `ℝ` bridge, Rattle integration, scalability) | `In progress (Upstream audit done)` | Audited `antt/mathlib/{DETAILS,GUIDE,TRUST}.md`, `tools/{run.sh,translate,port}`, `grh/{Statement,Riemann}.antt`; awaiting bootstrap completion to run 0A.1–0A.5 within 2-thread budget. |
| **Phase 0.5** | Verified Burgers 1D periodic Rusanov + Forward Euler (`f64` scalar) | `Planned` | Waiting for Phase 0 compiler binary (`rattle/rattle/build/rattle`). |
| **Phase 1A** | Scalar Compressible Euler 1D (Rusanov + FE, periodic uniform) | `Planned` | Target parity case: `CFD_Lean` `cases/euler-density-wave.json`. |
| **Phase 1B** | Quantitative FP refinement (`May ℝ` / `Near`) | `Planned` | Will reuse `RattleIeee` / `Near` lemmas from upstream Rattle. |
| **Phase 1C** | Verified AVX2 SIMD (`Simd<f64, 4>`) | `Planned` | SoA vs AoSoA measured benchmark + lane-wise refinement. |
| **Phase 1D** | Verified shared-memory multithreading | `Planned` | Disjoint slice partitioning + deterministic reduction. |
| **Phase 1E** | SSP-RK2/3, HLL, nonuniform periodic meshes, BCs | `Planned` | Composable block extensions. |
| **Phase 2A** | Cartesian Euler 2D | `Planned` | Multidimensional CFL, geometric conservation, BCs. |
| **Phase 2B** | Unstructured Euler 2D (triangles) | `Planned` | Face-flux gather first, then graph coloring optimization. |
| **Phase 3** | MUSCL, limiters, WENO, Roe 3D, median-dual tetrahedra | `Planned` | Individual research milestones. |

## Host Environment & Resource Log

- **CPU:** Intel Core i7-9700 (8 cores, AVX2 + FMA, no AVX-512)
- **RAM:** 62 GiB total (~42 GiB available)
- **Storage:** Toolchain & caches isolated on `/media/rausa/4TB/SU2_Versions/CFD_Rattle/.toolchain/` (70 GiB free before bootstrap; `/` and `/home` untouched)
- **Concurrency policy:** Max 2 CPU threads (`taskset -c 0,1`, `JOBS=2`, `CARGO_BUILD_JOBS=2`, Bazel `--jobs=2`)
- **Bootstrap timing & footprint:** *To be recorded upon completion of `bootstrap.sh`.*
