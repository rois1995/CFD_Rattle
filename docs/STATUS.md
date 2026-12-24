# CFD_Rattle — Milestone & Verification Status

## Status Taxonomy
`Planned` · `Implemented` · `Numerically tested` · `Formally specified` · `Partially proved` · `Fully proved under documented assumptions` · `Whole-program verified` · `Independently replayed`

## Milestone Tracker

| Milestone | Scope | Current Status | Notes / Artifacts |
|---|---|---|---|
| **Phase 0** | Toolchain bootstrap (4TB), external Bazel workspace, scalar + `f64` + whole-program + SIMD/thread smoke tests | `Whole-program verified` | Bootstrap complete (`build/rattle` 107 MB); all items (a)–(e) **ACCEPTED** & cold-replayed with zero axioms: `P0-A` (`scalar_smoke`), `P0-B` (`float_smoke`), `P0-E` (`simd_smoke` + `thread_smoke`, `reviews/P0-E.implementation-2.md`, `reviews/P0-E.final-replay.log`, peak RSS `14.49 GiB`, `101 GiB` free on 4TB). |
| **Phase 0.5** | Verified Burgers 1D periodic Rusanov + Forward Euler (`f64` scalar) | `Whole-program verified` | `B-1` (flux model & consistency), `B-2` (periodic uniform 1D `N=8, K=4` step + whole-program `-O3` executable), `B-3` (exact-real periodic conservation, interface pairing, & constant-state preservation), `B-4` (quantitative `f64` rounding bounds & FP conservation defect), and `B-5` (exact-real incremental form, CFL `1/2`, & discrete maximum principle `step_bounds`) **ACCEPTED** & cold-replayed (all 0 axioms). **Executable & proof limits:** `N = 8` and `K = 4` are hardcoded (no loops, no external input); the discrete maximum principle is proved only over exact reals (no `f64` proof that states remain bounded across arbitrary steps). Open exact-real items (deferred): classical flux monotonicity (`eval_mono_left`/`eval_anti_right`) and TVD (`step_totalVariation_le`). Next: Phase 0A (`0A-1`–`0A-5`). |
| **Phase 0A** | Automatic Lean-to-AnTT translation (`antt/mathlib` pipeline, Lean 4.35/4.36 compat, `CFD_Lean` minimal slice, native `ℝ` bridge, Rattle integration, scalability) | `Whole-program verified` | **COMPLETE.** `0A-1b`, `0A-1c` (SSD loop image), `0A-2b` (Route (a) `over.sh` failed at `tables.sh:51`; Route (b) selective translation on unmodified `CFD_Lean` `ae314335` Lean `4.36.0` passed `9,538/9,538` decls), `0A-3` (`iso_of_bare` native `reals.Dedekind.ℝ` bridge), `0A-4` (whole-program `-O3` Rattle executable `rattle_bridge_smoke` consuming bridged `CFDLean.Burgers.Rusanov.consistent`, axioms `lem` + `coded.Choice.eps`, cold final replay `1090s`, `13.74 GiB` RSS), and `0A-5` (7/7 scalability tiers passing with `0` unsupported decls, filled `PROPOSAL.md` §5 table, **Architecture B** selected in `docs/PHASE0A_REPORT.md`) all **ACCEPTED** & replayed (`USB_RESETS=0`). Next: Phase 1A (Euler 1D under Architecture B). |
| **Phase 1A** | Scalar Compressible Euler 1D (Rusanov + FE, periodic uniform) | `Planned` | Target parity case: `CFD_Lean` `cases/euler-density-wave.json`. |
| **Phase 1B** | Quantitative FP refinement (`May ℝ` / `Near`) | `Planned` | Will reuse `RattleIeee` / `Near` lemmas from upstream Rattle. |
| **Phase 1C** | Verified AVX2 SIMD (`Simd<f64, 4>`) | `Planned` | SoA vs AoSoA measured benchmark + lane-wise refinement. |
| **Phase 1D** | Verified shared-memory multithreading | `Planned` | Disjoint slice partitioning + deterministic reduction. |
| **Phase 1E** | SSP-RK2/3, HLL, nonuniform periodic meshes, BCs | `Planned` | Composable block extensions. |
| **Phase 2A** | Cartesian Euler 2D | `Planned` | Multidimensional CFL, geometric conservation, BCs. |
| **Phase 2B** | Unstructured Euler 2D (triangles) | `Planned` | Face-flux gather first, then graph coloring optimization. |
| **Phase 3** | MUSCL, limiters, WENO, Roe 3D, median-dual tetrahedra | `Planned` | Individual research milestones. |

## Milestone Closing Log

| ID | Closing SHA | Verdict | Axioms | Warm / Cold Time (2 cores) | Peak RAM | Free Disk (4TB) |
|---|---|---|---|---|---|---|
| `P0-A` | `db946dc` | `ACCEPT` (impl r3) | `∅` | n/a / `40m 48s` | ~`17 GiB` delta | `87 GiB` |
| `P0-B` | `ef4d28c` | `ACCEPT` (impl r1) | `∅` | `14.2s` / `24m 06s` | ~`17 GiB` delta | `99 GiB` |
| `P0-E` | `1aa61ba` | `ACCEPT` (impl r2 + final replay) | `∅` | `25.1s`+`69.1s` / `32m 05s`+`30m 21s` | `14.49 GiB` (`bazel`+`rattle` RSS) | `101 GiB` |
| `B-1` | `a3bb4af` | `ACCEPT` (impl r1 + final replay) | `∅` | `13.0s` / `29m 30s` | `12.88 GiB` (`bazel`+`rattle` RSS) | `100 GiB` |
| `B-2` | `dca9aa0` | `ACCEPT` (impl r1 + final replay) | `∅` | `15.2s` / `30m 37s` | `13.40 GiB` (`bazel`+`rattle` RSS) | `90 GiB` |
| `B-3` | `be39c8c` | `ACCEPT` (impl r1 + final replay) | `∅` | `15.2s` / `30m 13s` | `12.72 GiB` (`bazel`+`rattle` RSS) | `95 GiB` |
| `B-4` | `9d4bbd6` | `ACCEPT` (impl r1 + final replay) | `∅` | `15.9s` / `24m 29s` | `14.40 GiB` (`bazel`+`rattle` RSS) | `92 GiB` |
| `B-5` | `be2663f` | `ACCEPT` (impl r1 + final replay) | `∅` | `14.9s` / `16m 59s` | `14.24 GiB` (`bazel`+`rattle` RSS) | `92 GiB` |
| `0A-1b` | `f096963` | `ACCEPT` (impl r2 + final replay) | `ac`, `lem`, `ml.Base.Choice.eps` (standalone) | `1m 41s` (`run_small`) / `41m 52s` (1st `run_small` on 4TB) | `1.55 GiB` (indiv. proc. RSS) | `39.2 GiB` |
| `0A-1c` | `1dea4b4` | `ACCEPT` (impl r1 + final replay) | `ac`, `lem`, `ml.Base.Choice.eps` (`small`); `∅` (`burgers1d`) | `1m 08s`+`3.1s` / `52m 55s` (cold SSD, `0` USB resets) | `13.10 GiB` (`bazel`+`rattle` RSS) | `38.5 GiB` (4TB) / `72.5 GiB` (SSD) |
| `0A-2b` | `d9c9ff0` | `ACCEPT` (impl r3 + final replay) | `Prim.Axiom.ac`, `Prim.Axiom.lem`, `coded.Choice.eps` | `1m 20s` (Route b `--progressive` 9538 decls) / `18m 04s` (full final replay incl. Route a `over.sh`, `0` USB resets) | `6.92 GiB` (`over.sh`) / `2.92 GiB` (Route b `--progressive`) | `38.4 GiB` (4TB) / `56.4 GiB` (SSD) |
| `0A-3` | `b538a5a` | `ACCEPT` (impl r2 + final replay) | `Prim.Axiom.ac`, `Prim.Axiom.lem`, `coded.Choice.eps` | `1m 11s` (full Lean->AnTT->native `ℝ` bridge replay, `0` USB resets) | `3.32 GiB` (Lean compile) / `0.24 GiB` (AnTT check) | `38.4 GiB` (4TB) / `56.2 GiB` (SSD) |
| `0A-4` | `1408a17` | `ACCEPT` (impl r2 + cold final replay) | `Prim.Axiom.lem`, `coded.Choice.eps` | `3s` warm / `18m 10s` (`1090s`) cold (`0` USB resets) | `13.74 GiB` (`bazel`+`rattle` RSS) | `38.3 GiB` (4TB) / `56.0 GiB` (SSD) |
| `0A-5` | `9ae8cc4` | `ACCEPT` (impl r3 + final replay) | `Prim.Axiom.ac`, `Prim.Axiom.lem`, `coded.Choice.eps` | `7m 41s` (7-tier sweep + inc. edit + disk/bridge, `0` USB resets) | `3.63 GiB` (initial `lake build`) / `2.92 GiB` (`final-replay.log`) | `38.3 GiB` (4TB) / `55.8 GiB` (SSD) |

## Host Environment & Resource Log

- **CPU:** Intel Core i7-9700 (8 cores, AVX2 + FMA, no AVX-512)
- **RAM:** 62 GiB total (~42 GiB available)
- **Storage:** Toolchain & caches isolated on `/media/rausa/4TB/SU2_Versions/CFD_Rattle/.toolchain/` (70 GiB free before bootstrap; `/` and `/home` untouched)
- **Concurrency policy:** Max 2 CPU threads (`taskset -c 0,1`, `JOBS=2`, `CARGO_BUILD_JOBS=2`, Bazel `--jobs=2`)
- **Bootstrap timing & footprint:** Complete on 2026-12-22 (`taskset -c 0,1`, `JOBS=2`): Stage 0 (`antt`) 18m 40s + Stages 1–5 ~7h 41m (~8h 00m total). Output `rattle/rattle/build/rattle` (107 MB, SHA-256 `f33002fbf311d44a0c1d4df229dbcbed5bdb06e401a992fb12f615fdc35747e0`, Stages 4 & 5 byte-identical). Footprint: `rattle/rattle/build/` = 7.4 GiB, `.toolchain/` = 1.1 GiB; `/media/rausa/4TB` free space = 93 GiB.
- **Resource guard rule (owner decision 2026-12-23, updated for SSD loop image):**
  - **CPU:** `taskset -c 0,1` around the entire execution, `JOBS=2`, `CARGO_BUILD_JOBS=2`.
  - **Time:** a single `timeout -k 30 43200` (12h) around the entire execution.
  - **Storage roots:** `.toolchain/` may reside in the ext4 loop image mounted at `/media/rausa/cfdrattle_tc` (backed by `/media/rausa/Extreme SSD/cfd_rattle_toolchain.img`). Allowed roots for `phase0a_guard`: `/media/rausa/4TB/` and `/media/rausa/cfdrattle_tc/`. Only recreatable artifacts (toolchains, caches, work directories) live in the loop image; logs and evidence remain in `reviews/` inside the repository. `/` and `/home` remain off-limits.
  - **Disk:** before each heavy step and at the end, available bytes inside the loop image `/media/rausa/cfdrattle_tc` `>= 5368709120` (5 GiB) and available bytes on `/media/rausa/4TB` `>= 10737418240` (10 GiB). This replaces the earlier 30 GiB threshold on `/media/rausa/4TB`. Continuous polling is not required; a dip between two checks is not detected.
  - **Cache location:** environment variables point inside `.toolchain/`. Guards protect against mistakes on a single-user machine, not against a hostile state.

## Disk Budget & Upstream Target Feasibility (`/media/rausa/4TB`)

- **Measured free space (2026-12-23):** `/media/rausa/4TB` has **53.3 GiB** (`57,234,759,680` bytes), `/` has **6.8 GiB** (`7,328,739,328` bytes), and `/home` has **3.6 GiB** (`3,902,689,280` bytes); `/` and `/home` are strictly off-limits for caches and build artifacts. (Initial pre-bootstrap table below used the 69 GB baseline.)
- **Upstream cost reference:** `rattle/antt/mathlib/GUIDE.md` (lines 311–314), `rattle/antt/mathlib/DETAILS.md` (lines 44–56), and `rattle/rattle/README.md` (lines 31, 66).

| Target / Artifact | Upstream Disk | Upstream Peak RAM | Upstream Time (ref. cores) | Fits in 69 GB Free? | Notes |
|---|---|---|---|---|---|
| Rattle compiler bootstrap (`./bootstrap.sh`) | ~10 GB | 32 GiB | 4–6 h (12 cores) | **Yes** | Currently running on 4TB (`rattle/rattle/build/`). |
| `tools/run.sh small` / `base` | < 1 GB | Low | < 1 min (16 cores) | **Yes** | Safe Phase 0A.1 smoke test. |
| `tools/run.sh library` (check `mathlib` + examples) | 9 GB | 13 GiB | 6 min (16 cores) | **Yes** | Fits with ~50 GB headroom after bootstrap. |
| `tools/run.sh grh` (full GRH closure) | 9 GB | 26 GiB | 10 min (16 cores) | **Yes (optional)** | Optional; clean `WORK` afterward. |
| `tools/run.sh mathlib` (full Mathlib translation) | 13 GB | 25 GiB | 12 min (16 cores) | **Yes (alone)** | Must clean `WORK` before running other targets. |
| `tools/run.sh client` (over `mathlib` library) | 19 GB | 25 GiB | 24 min (16 cores) | **Tight (alone)** | Fits alone after bootstrap (~40 GB remaining); must clean afterward. |
| `tools/run.sh held` (body/type diff vs Lean) | 26 GB | 25 GiB | 22 min (16 cores) | **Tight (alone)** | Cannot coexist with `client` or `mathlib` outputs on 69 GB. |
| Bazel `//mathlib:logic` (whole library) | 5 GB (+5 GB per child `rattle_logic`) | 13 GiB (9 GiB per child) | 5–8 min (8+ cores) | **Yes (pruned preferred)** | Prefer `reach.py` (~25% modules, 4 GiB RAM) to keep disk and RAM low. |
| Bazel `//mathlib:mathlib` | ~5+ GB | 11 GiB | 11 min | **Not needed** | Upstream `GUIDE.md` L314 notes no crate needs this target. |
| Full upstream Rattle test suite (`bazel test //...`) | **100 GB** | 32 GiB | 90 + 45 min (12 cores) | **NO — Cannot run** | Exceeds 69 GB free space; do **not** run `bazel test //...` on this disk. |

**Targets that CANNOT run on this 69 GB disk:**
1. **Upstream full Rattle test suite (`bazel test //...`):** requires up to **100 GB** of disk (exceeds 69 GB free).
2. **Concurrent uncleaned `held` (26 GB) + `client` (19 GB) + `mathlib` (13 GB) + bootstrap (~10 GB) + Bazel cache:** combined > 75 GB; heavy `run.sh` targets must be run one at a time and their `WORK` directories cleaned between runs.
3. **Multiple unpruned `rattle_logic` layers stacked on `//mathlib:logic`** without `reach.py` pruning and cache cleanup.
