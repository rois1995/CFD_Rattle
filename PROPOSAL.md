# CFD_Rattle — Project Proposal (Revised)

**Version:** 0.3.0 (Incorporating Phase 0A Automatic Lean-to-AnTT Translation)  
**Date:** 2026-12-22  
**Status:** Approved for research and prototype development by the project owner following independent review (see [`docs/REVIEW_LOG.md`](docs/REVIEW_LOG.md); Review 1 closed 2026-12-22)  
**Repository:** `https://github.com/rois1995/CFD_Rattle`

---

## 1. Strategic Objective and Initial Scope

**CFD_Rattle** is a formally verified, high-performance finite-volume Computational Fluid Dynamics (CFD) reference solver written in **Anthropic Rattle** (a Rust-like, dependently-typed systems language) with specifications and proofs in **AnTT** (Anthropic's Cartesian cubical proof assistant), targeting **x86-64 Linux** (scalar `f64`, AVX2 SIMD, and shared-memory multithreading).

**Initial Project Objective:**

> **"Verified Finite-Volume Scheme to Machine Code"**

Stronger *"Physics-to-Binary"* claims are explicitly reserved for future milestones where the corresponding PDE consistency, stability, entropy admissibility, and convergence theorems have actually been machine-checked.

The long-term objective is to connect five distinct layers:
1. Exact-real mathematical finite-volume specifications.
2. Quantitative floating-point error specifications.
3. Executable numerical algorithms.
4. Verified memory-safe and parallel implementations.
5. Verified optimized machine-code compilation.

CFD_Rattle is also intended to serve as an independent numerical reference for validating other CFD implementations (including JuliaCFD and SU2), preserving compatibility with the mathematical architecture of [`CFD_Lean`](https://github.com/rois1995/CFD_Lean) (pinned read-only reference `ae3143357c1dcd554c7ce694e6f582c64d1b3b1d`) while maintaining independent verification boundaries.

---

## 2. Explicit Mathematical Verification Boundaries

CFD_Rattle strictly distinguishes the following ten verification properties and never conflates them:

1. **Mathematical correctness of the discrete scheme** (algebraic identities, conservation, consistency of numerical flux).
2. **Consistency with the governing PDE** (truncation error / weak-form consistency).
3. **Stability** (monotonicity, $L^\infty$ / maximum principle, TVD, CFL conditions).
4. **Invariant-domain preservation** (exact-real and quantitative floating-point admissibility).
5. **Entropy properties** (discrete entropy inequalities / admissibility).
6. **Convergence to an appropriate PDE solution** (e.g., Lax-Wendroff / entropy solution convergence).
7. **Floating-point refinement** (quantitative rounding and propagation bounds relating `f64`/SIMD to `ℝ`).
8. **Implementation correctness** (memory safety, index validity, flux accounting, data-race/deadlock freedom, termination/`#[total]`).
9. **Compiler correctness** (MIR-to-x86-64 semantic refinement via Rattle's backend theorem `IsCompiledFrom`).
10. **Executable correctness** (whole-program verdict on `main` under explicitly documented TCB and OS/hardware assumptions).

Verified compilation alone (`IsCompiledFrom`) **never** establishes PDE convergence, physical correctness, or entropy admissibility.

---

## 3. Lean ↔ AnTT Interoperability Policy

Upstream Rattle includes an automatic Lean-to-AnTT translation infrastructure (`rattle/antt/mathlib/tools/translate/` and `tools/port/`) that has translated 230,852/230,940 Mathlib theorems and an existing Lean GRH proof, together with a complete-ordered-field bridge (`grh/Bridge.lean`, `grh/src/Riemann.antt`) connecting translated Lean mathematics to AnTT's native Dedekind reals (`reals.Dedekind.ℝ`).

- `CFD_Lean` (`ae3143357c1dcd554c7ce694e6f582c64d1b3b1d`, Lean `4.36.0`, Mathlib `fc4f59e577feb1a4956671bc04ac18aaaf8cd842` per its `lake-manifest.json`) is maintained strictly as the **authoritative read-only mathematical development**.
- **Lean / Mathlib version mismatch:** Upstream Rattle's pre-translated Mathlib library (`rattle/antt/mathlib/NOTICE.md`) was built against Lean `4.35.0` + Mathlib `56a005855ea17e0b0958f73ec801ae140b0a1679`, whereas pinned `CFD_Lean` uses Lean `4.36.0` + Mathlib `fc4f59e577feb1a4956671bc04ac18aaaf8cd842`. Because `run.sh client` links against the pre-translated Mathlib `src/`, this mismatch must be tested explicitly before committing to a translation route (see Phase 0A.2).
- Before undertaking extensive manual porting, **Phase 0A** investigates and exploits automatic Lean-to-AnTT translation of `CFD_Lean` proof terms (evaluating both compatibility routes, selective dependency-closure translation, reusable native AnTT correspondence bridges, and axiom propagation into Rattle verdicts).
- Every translated or manually ported result is tracked in [`docs/CORRESPONDENCE.md`](docs/CORRESPONDENCE.md) with: original Lean module, fully qualified declaration, reference Git revision, Lean/Mathlib/translator versions, generated AnTT declaration, translation & kernel checking status, axiom dependencies (`lem`, `ac`, `eps`), and native specification correspondence status.
- Five levels of assurance are strictly distinguished: (1) Lean proof accepted by Lean, (2) translated proof accepted by AnTT, (3) verified correspondence with a native AnTT statement, (4) native Rattle implementation refinement, and (5) verified machine-code compilation.
- Numerical parity tests against `CFD_Lean` (`fv1d`/`fv2d`) are regression/differential checks and **never** establish formal equivalence.

---

## 4. Technical Foundations (Validated Against Upstream Rattle)

### 4.1 Floating-Point Safety
Rattle's default scalar arithmetic (`f32`/`f64` operators and `f64::sqrt`) generates proof obligations ruling out NaN results, **not** automatic finiteness of every floating-point computation. Specifically (validated against `rattle/rattle/docs/GUIDE.md`, `library/core/README.md`, `THREAT_MODEL_DETAILS.md`, and `examples/ray_tracer/lemmas/specs/Near.antt`):
- Methods such as `mul_add`, `hypot`, `f32::sqrt`, `ln`, and `Simd<T, N>` lane operations do **not** have automatic NaN-freedom obligations and can produce NaNs or infinities.
- Floating-point inputs from I/O or external data may contain NaNs, infinities, or subnormals and must be explicitly validated before entering verified kernels.
- FMA and AVX-512 NaN payload selection on AMD CPUs is modeled as Intel's choice in the upstream x86 model.
- CFD_Rattle treats the following six properties as strictly separate obligations:
  1. Absence of NaN.
  2. Absence of infinity.
  3. Finiteness of intermediate values (`IsFinite`).
  4. Validity of arithmetic domains (e.g., nonzero divisors, nonnegative `sqrt` arguments).
  5. Quantitative error bounds (reusing Rattle's `RattleIeee` / `RattleFloats` / `Near size error a x` and `Fits` infrastructure where applicable, without assuming uniform relative error near zero or in the subnormal range).
  6. Physical admissibility.

### 4.2 Physical Admissibility and Positivity (Compressible Euler)
For compressible ideal-gas Euler equations, the exact-real conditions $\rho > 0$, $p > 0$, $\gamma > 1$ are **insufficient** to guarantee floating-point positivity, particularly due to catastrophic cancellation in:
$$p = (\gamma - 1)\left(E - \frac{|\mathbf{m}|^2}{2\rho}\right)$$
and sensitivity of derived quantities ($a = \sqrt{\gamma p / \rho}$, wave speeds, rounded CFL time steps).

CFD_Rattle distinguishes four levels of admissibility:
1. **Exact-real admissibility** ($\rho > 0, p > 0, \gamma > 1$ over $\mathbb{R}$).
2. **Representable floating-point admissibility** (finite `f64` states with positive evaluated $\rho, p$).
3. **Numerically robust admissibility** (quantitative margins on $\rho, p, e_{\text{int}}, \mathbf{m}, E, a, \gamma, V_i, \Delta t$ and intermediate values, each with documented mathematical/IEEE-754 justification).
4. **Preservation under a verified update** (either a conditional theorem under explicit CFL/margin hypotheses or a verified failure path).

**Strict policy:** No density floors, pressure floors, clipping, regularization, or fallback fluxes may ever be introduced silently to make a proof pass. Any such mechanism requires its own specification, conservation analysis, and explicit scientific justification.

### 4.3 Conservation
Conservation is decomposed into three independent verification objectives:
- **A. Exact algebraic conservation over $\mathbb{R}$** (telescoping sum of interface fluxes; volume-weighted for nonuniform meshes; explicit boundary flux balance for nonperiodic domains).
- **B. Correct interface flux accounting** (orientation, adjacency, multiplicity, and exact-once application—where Rattle's linear types may assist accounting but do not by themselves prove numerical conservation).
- **C. Quantitative conservation error bounds** for floating-point updates and reductions (explicitly bounding the floating-point conservation defect).

### 4.4 Trusted Computing Base (TCB) and Whole-Program Verification
See [`docs/TCB.md`](docs/TCB.md) for the full upstream threat model inventory. Key rules:
- Proofs in Rattle are about MIR; the **source-to-MIR frontend is trusted** (not formally verified and has known bugs).
- `IsCompiledFrom` carries MIR guarantees to the x86-64 Linux model only for **whole-program verdicts without foreign code**. A library build alone is never sufficient evidence of whole-program verification.
- Every executable milestone requires a whole-program verdict and inspection of all reported axioms.
- Computational kernels use `#[total]` where applicable; I/O and blocking operations are isolated in dedicated driver boundaries.
- Panic-freedom (`#[never_panics]`) is strictly distinguished from resource-exhaustion abort-freedom (stack overflow `SIGTRAP`, OOM `SIGILL`, thread exhaustion).

### 4.5 Axiom Policy (User Decision, 2026-12-22; Updated 2026-12-23)
- **Allowed axioms (Rattle executables and `--over` / library checks):** A Rattle executable verdict (and any `--over` translation check) may list **only** `Prim.Axiom.lem`, `Prim.Axiom.ac`, and `coded.Choice.eps`.
- **Standalone upstream translation checks (`run.sh` without `--over`):** In isolated translation checks (`run.sh` without `--over`, e.g., `run.sh small`), the choice axiom appears under the name `ml.Base.Choice.eps`. It is the same axiom as `coded.Choice.eps` (`rattle/antt/mathlib/tools/check.py:38-40`) and is permitted **only** in those standalone translation checks—never in Rattle executable verdicts.
- **Gate enforcement:** Any other axiom in a verdict automatically **fails the acceptance gate** (Section 6.3).
- **Per-milestone attribution:** Every milestone record must name every axiom listed by its verdict and state explicitly which theorem(s) bring each axiom in.
- **Consistency cost (plain statement):** No published result gives a model of AnTT with `lem` and `ac` (source: `rattle/antt/mathlib/TRUST.md`). A passing verdict shows that the theorem follows from the listed axioms under AnTT's rules; it does **not** show that those axioms are consistent.
- **Propagation of `eps`:** Translated proofs involving `sqrt`, limits, or infinite sums carry `coded.Choice.eps` (even when `eps` appears only in the proof and not in the statement).

---

## 5. Revised Phased Development Roadmap

Each milestone implements **only the smallest architecture needed**—no speculative upfront crates or premature abstractions. Scalar reference implementations are retained for differential testing.

### Phase 0 — Toolchain and Verification Feasibility
- Bootstrap pinned `rattle` + `antt` (`3237c1496bb7566637d2bacf51c67d8c984d4e56`) on `/media/rausa/4TB`.
- Establish a reproducible external Bazel workspace (`local_path_override` to `./rattle/rattle`).
- Measure and record: bootstrap time, clean/incremental verification times, peak RAM, cache/disk footprint, and clean rebuild procedure.

**Phase 0 Pass/Fail Exit Checklist:**

| Item | Scope | Exact Command (after `source scripts/env.sh`) | Expected Pass Verdict / Output |
|---|---|---|---|
| **(a)** | Minimal scalar arithmetic crate (`#[total]`, `requires`/`ensures`) | `bazel build //phase0/scalar_smoke:scalar_smoke` | Exit code `0`; no proof errors or open goals; no axioms printed (empty axiom set). |
| **(b)** | Minimal `f64` crate with nontrivial `Near`/error contracts | `bazel build //phase0/float_smoke:float_smoke` | Exit code `0`; no proof errors or open goals; printed axioms subset of `{Prim.Axiom.lem, Prim.Axiom.ac, coded.Choice.eps}` (ideally empty). |
| **(c)** | Whole-program verified executable (`main` verdict + axiom inspection) | `bazel build //phase0/scalar_smoke:scalar_smoke && bazel-bin/phase0/scalar_smoke/scalar_smoke` | Build exit code `0` with whole-program verdict (no `proved = False`, no `unproved` modules, zero axioms printed); binary exits with code `0`. |
| **(d)** | Compiled `-O3` (`fallback = False`) execution & clean verdict check | `bazel clean && bazel build //phase0/scalar_smoke:scalar_smoke && test -x bazel-bin/phase0/scalar_smoke/scalar_smoke.verdict && test ! -e bazel-bin/phase0/scalar_smoke/scalar_smoke.verdict.axioms && bazel-bin/phase0/scalar_smoke/scalar_smoke` *(per `rattle/rattle/bazel/rules.bzl:244-246` and `compiler/cli/rattle/src/proofs.rt:603-608`, `.verdict.axioms` is emitted only when `axioms` is non-empty)* | Clean-cache `o3 = True`, `fallback = False` binary builds (`0`) with no axioms printed, `scalar_smoke.verdict` exists, `.verdict.axioms` is absent, and binary exits `0`. |
| **(e)** | Small independent SIMD (`Simd<f64, 4>`) and multithreading smoke tests | `bazel build //phase0/simd_smoke:simd_smoke //phase0/thread_smoke:thread_smoke && bazel-bin/phase0/simd_smoke/simd_smoke && bazel-bin/phase0/thread_smoke/thread_smoke` | Both targets exit `0` with whole-program verdicts, allowed axioms only, and both binaries exit `0`. |

### Phase 0.5 — Verified Burgers 1D Vertical Slice
- **Scope:** 1D periodic uniform mesh, piecewise-constant reconstruction, Rusanov flux, Forward Euler, scalar `f64`.
- **Reference:** `CFD_Lean` Burgers (`B0`, `FV1D`, `Periodic/Rusanov.lean`).
- **Objectives:** Flux consistency, constant-state preservation, conservative flux accounting, exact-real conservation, CFL condition, monotonicity / maximum principle where established, explicit arithmetic safety, quantitative local rounding bounds, bounded FP conservation defect, whole-program verified executable refinement, and performance/proof-cost evaluation.

### Phase 0A — Automatic Lean-to-AnTT Mathematical Translation
Scheduled after Phase 0.5 (Burgers 1D vertical slice) and before extensive manual mathematical porting for Phase 1A (Euler 1D):
- **Phase 0A.1 — Upstream reproduction:** Build `antt` + `antt-core`, reproduce the upstream `small` translation target, inspect verdicts, axioms (`lem`, `ac`, `eps`), and translation/checking cost.
- **Phase 0A.2 — Minimal `CFD_Lean` translation (Lean/Mathlib compatibility test):** Because upstream Rattle targets Lean `4.35.0` + Mathlib `56a005855ea17e0b0958f73ec801ae140b0a1679` while pinned `CFD_Lean` (`ae314335`) targets Lean `4.36.0` + Mathlib `fc4f59e577feb1a4956671bc04ac18aaaf8cd842`, the **first step** of Phase 0A.2 is an explicit experimental comparison of two routes (recording pass/fail, modifications, and resource cost for each):
  - **Route (a):** Build the needed `CFD_Lean` modules on Lean `4.35.0` + Mathlib `56a005855ea17e0b0958f73ec801ae140b0a1679` in an isolated detached worktree, then translate incrementally using `run.sh client`.
  - **Route (b):** Run full-closure translation directly on Lean `4.36.0` + Mathlib `fc4f59e577feb1a4956671bc04ac18aaaf8cd842` using a patched translator (`Dump.lean` / `tr`).
  After recording the outcome of both routes, progressively translate algebraic definitions, real-arithmetic theorems, conservative state, physical flux, numerical flux, discrete conservation, and positivity from `CFDLean/Discrete/Periodic/Rusanov.lean`, `Schemes/Burgers/*`, and `Schemes/Euler/*`.
- **Phase 0A.3 — Reusable mathematical correspondence:** Bridge translated Lean reals/propositions/equality/vectors/sums to native AnTT `reals.Dedekind.ℝ` and native structures (reusing the `grh/Bridge.lean` + `Riemann.antt` methodology or `tools/port` native types).
- **Phase 0A.4 — Native Rattle integration:** Consume a translated `CFD_Lean` theorem inside a native Rattle verification problem (exact-real property → bridged native AnTT spec → Rattle contract + proof + verified executable), inspecting axiom propagation into the Rattle verdict.
- **Phase 0A.5 — Scalability assessment & architecture decision:** Measure closure sizes, translation/checking times, unsupported declarations, RAM/disk usage, and bridge effort across Burgers, Euler 1D, positivity, HLL, SSP, 2D, and higher-order modules; deliver an evidence-driven choice among Architectures A (direct translation), B (automatic translation + reusable native bridge), C (hybrid: translated definitions/selected theorems + native proofs for remaining obligations), and D (fully manual porting).

**Phase 0A.5 Pre-Measurement Decision Thresholds (fixed before any measurement):**

| Criterion | Arch A (Direct) / Arch B (Auto + Native Bridge) — Pass | Arch C (Hybrid) — Fallback | Arch D (Manual Port) — Required if violated |
|---|---|---|---|
| **Closure size (per Burgers/Euler 1D target)** | $\le 25{,}000$ translated declarations (with `reach.py` / selective roots) | $25{,}001$–$80{,}000$ declarations (translate only selected core modules) | $> 80{,}000$ declarations for a single 1D slice |
| **Translate + check time (at 2 threads)** | $\le 30\text{ min}$ cold; $\le 2\text{ min}$ incremental edit | $30$–$90\text{ min}$ cold; $\le 5\text{ min}$ incremental | $> 90\text{ min}$ cold or $> 5\text{ min}$ per incremental edit |
| **Peak RAM (host: 62 GiB)** | $\le 32\text{ GiB}$ ($\le 52\%$ of host RAM) | $32$–$48\text{ GiB}$ (must run isolated, no concurrent jobs) | $> 48\text{ GiB}$ (OOM risk on 62 GiB host) |
| **Disk footprint (host free: 69 GB)** | $\le 25\text{ GB}$ total (work + cache + logic) | $25$–$45\text{ GB}$ (requires pruning intermediates between runs) | $> 45\text{ GB}$ (unsafe headroom on 69 GB free) |
| **Unsupported declarations in target closure** | $0$ in target theorem closure | $1$–$10$ non-critical helpers replaceable by small native proofs | Any core target theorem unsupported, or $> 10$ blocking declarations |
| **Axioms in whole-program verdict** | Subset of `{Prim.Axiom.lem, Prim.Axiom.ac, coded.Choice.eps}` (Section 4.5) | Same (strict hard gate) | Any disallowed axiom automatically **fails** A/B/C |

*Selection rule between A and B:* If both A and B satisfy the Pass column, **Architecture B** is selected whenever Rattle contracts need native `reals.Dedekind.ℝ` interoperability (e.g., `Near` floating-point refinement) without leaking translated Lean encodings into Rattle specs.

### Phase 1A — Scalar Compressible Euler 1D (Rusanov + Forward Euler)
- **Scope:** Conservative/primitive states, ideal-gas thermodynamics, pressure, sound speed, physical flux, characteristic wave-speed estimates, Rusanov flux, piecewise-constant reconstruction, Forward Euler, uniform periodic mesh.
- **Reference:** `CFD_Lean` `M1`, `FV1D`, `FVP` (`cases/euler-density-wave.json`: 80 cells, $\gamma=2$, first-order, FE, adaptive CFL 0.4, $t = 0.125$).
- **Objectives:** Exact-real contracts, memory safety, index validity, finite arithmetic under explicit assumptions, valid arithmetic domains, constant-state preservation, conservative assembly, exact-real invariant-domain preservation under justified CFL.

### Phase 1B — Quantitative Floating-Point Refinement
- Bounded-error specification (`May ℝ` / `Near`) reusing upstream Rattle floating-point proof infrastructure.
- Progressive bounds: elementary ops → thermodynamic conversions → physical flux → wave speeds → numerical flux → one-step update → FP conservation defect → quantitative positivity preservation → multi-step propagation where justified.
- Documented origin for every numerical tolerance; explicit treatment of near-zero and subnormal regimes.

### Phase 1S — Block Structure (added by the owner on 2026-12-25)
- **Question:** can a new flux or a new execution mode be plugged into one solver skeleton without a new loop and new proofs of the loop, and at what cost in speed?
- **Scope:** interfaces for flux and model that follow the block contracts of `CFD_Lean` (`Interfaces.lean` at pin `ae314335`); one generic periodic step with conservation and constant state proved once; Euler 1D and Burgers 1D on the same skeleton; a third simple flux to measure the cost of a new part; a small kernel in scalar and 4-lane form.
- **Limit:** the block program is at most 10% slower than the concrete program of today (same case, same 2 cores), with the way to measure written before the measurement.
- **Rules:** new code in a new folder; `burgers1d/` and `euler1d/` stay as the reference. Plan and full owner text: `docs/STATUS.md`.

### Phase 1E — Physics on the Block Skeleton (scope and order set by the owner on 2026-12-25)
- **Order:** the owner moved this phase before Phase 1C. The order is 1S, 1E, 1C, then (owner, 2026-12-27) 1R, 2A, 1D.
- **Scope:** number of cells chosen at run time; reconstruction (constant, MUSCL with minmod), time method (forward Euler, SSP-RK2, and SSP-RK3 only if cheap), boundary (periodic and one that is not) and mesh (uniform and nonuniform periodic) as real interfaces with two instances each; HLL flux; positivity of the `f64` state closed for Rusanov with forward Euler, first order; rounding bounds as an optional law of the interface; whole programs that combine the new parts.
- **Rules:** code in `blocks1d/`; no closed promise gets weaker; `CFD_Lean` contracts and reference cases at pin `ae314335`. Plan and full owner text: `docs/STATUS.md`.

### Phase 1C — Verified AVX2 SIMD (`Simd<f64, 4>`)
- Measured comparison of SoA vs. AoSoA layouts.
- Lane-wise arithmetic validity and numerical refinement, layout transformations, tail handling, masking, explicit FMA analysis, common quantitative specification (not requiring bitwise equivalence where rounding legitimately differs), machine-code inspection and vectorization benchmarks.
- **Start and exit rule (owner, 2026-12-25):** first a measurement; a gain is a gain only if 4 lanes take at most `0.80` of the scalar time. Milestones `V1-*` and the full rule: `docs/STATUS.md`.

### Phase 1R — Reorder of the Blocks (added by the owner on 2026-12-27)
- **Order:** this phase comes after 1C and before 2A. The order is 1S, 1E, 1C, 1R, 2A, 1D.
- **Scope:** one solver in a new folder, with each model and each flux written once as a library; the safe set `K` in the interface, and one theorem that every combination stays in `K` (as `firstOrder_mem` of `CFD_Lean` at pin `ae314335`); a mesh of cells and faces with area; rounding bounds and positivity proved on the solver that runs; lanes with no second text; whole programs with the same bits as before.
- **Rules:** `blocks1d/`, `euler1d/` and `burgers1d/` do not change; times are measured, with no limit. If the theorem and its `f64` form do not close at least for Rusanov, first order, forward Euler, Phase 2A does not start. Plan and full owner text: `docs/STATUS.md`.

### Phase 2A — Cartesian Euler 2D
- Directional fluxes, face orientations, multidimensional CFL, cell volumes/face measures, geometric conservation, constant-state preservation, physical boundary conditions, 2D invariant-domain preservation.
- **Rule (owner, 2026-12-27):** 2D is a new mesh and a new model on the solver of Phase 1R, not a new solver. Milestones `A2-*`: `docs/STATUS.md`.

### Phase 1D — Verified Shared-Memory Multithreading
- Disjoint ownership and deterministic partitioning (`std::thread`, `chunks`, `Leveled` locks where needed).
- Data-race freedom, complete non-overlapping partition coverage, synchronization, reproducibility under documented execution model, correspondence with scalar specification.
- **Order (owner, 2026-12-27):** after Phase 2A.

### Phase 2B — Unstructured Euler 2D (Fixed Triangular Meshes)
- Verified mesh validator (topology, orientation, positive cell areas).
- Initial reference assembly: **face-flux storage + cell-based gather** (simple ownership and flux accounting).
- Subsequent optimization evaluation: deterministic **graph-colored edge assembly** (proving complete coverage, unique edge membership, conflict-free colors, synchronization, and residual preservation) and thread-local buffers with deterministic reduction.

### Phase 3 — Advanced Research Targets (Individual Milestones)
- MUSCL, limiters, WENO, high-order invariant-domain guards, 3D Roe flux, 3D Euler, median-dual tetrahedral geometry, advanced SIMD layouts, and (only if justified by profiling) verified `asm fn` inline assembly.

---

## 6. Validation, Performance, Integrity, and Acceptance Gates

### 6.1 Numerical Validation Strategy
- First Euler regression: exact reproduction of `CFD_Lean` `cases/euler-density-wave.json` (80 cells, uniform, $\gamma=2$, 1st order, FE, adaptive CFL 0.4, $t_{\text{final}} = 0.125$), checking IC sampling (5-point Gauss quadrature), $\Delta t$ selection, and final-time clamping.
- Additional suite: constant states, smooth periodic density waves, Burgers smooth & shock solutions, Sod shock tube, contact discontinuities, strong shocks, near-vacuum states, high-Mach cancellation-sensitive states, nonuniform meshes, degenerate/invalid input rejection, scalar-vs-SIMD and 1T-vs-MT differential tests.
- Strictly separate regression testing, property testing, convergence studies, differential testing, and formal verification.

### 6.2 Performance Methodology
Measured from the first working kernel: ns/cell/update, flux evaluations/sec, cells updated/sec, scalar vs. SIMD throughput, parallel scaling, memory bandwidth, peak RAM, compile time, clean/incremental proof-checking time. Recorded with CPU model, ISA, compiler flags, thread count, problem size, FP config, and external reference comparisons (C++/Rust/JuliaCFD without modifying external repos).

### 6.3 Scientific Integrity & Milestone Acceptance Gates
No hidden assumptions, undeclared axioms, vacuous preconditions, arbitrary tolerances, silent floors/clipping, or suppressed failures. Every milestone completion requires:
1. Explicit mathematical specification & documented assumptions.
2. Executable implementation & machine-checked proofs.
3. Reproducible build commands, whole-program verdict, and axiom inspection.
4. Numerical regression, negative/adversarial tests, and performance/proof-cost metrics.
5. Known limitations, open obligations, `CFD_Lean` correspondence mapping, and clean rebuild replay.
6. Passing automated proposal and implementation gates via [`scripts/review.sh`](scripts/review.sh) and [`reviews/REVIEWER_PROMPT.md`](reviews/REVIEWER_PROMPT.md) per [`docs/PROCESS.md`](docs/PROCESS.md), moving at least one cell in [`docs/BLOCKS.md`](docs/BLOCKS.md) (except Phase 0 and Phase 0A).

Verification status is always reported using the precise taxonomy:
`Planned` · `Implemented` · `Numerically tested` · `Formally specified` · `Partially proved` · `Fully proved under documented assumptions` · `Whole-program verified` · `Independently replayed`.
