# CFD_Rattle — Project Proposal

**Version:** 0.1.0-draft  
**Date:** 2026-12-22  
**Status:** Draft for independent scientific & engineering review  
**Repository:** `https://github.com/rois1995/CFD_Rattle`

---

## 1. Vision and Motivation

**CFD_Rattle** is a formally verified, high-performance Computational Fluid Dynamics (CFD) solver written in **Anthropic Rattle** (a Rust-like, dependently-typed systems language) with specifications and proofs in **AnTT** (Anthropic's Cartesian cubical proof assistant).

In [`CFD_Lean`](https://github.com/rois1995/CFD_Lean) (reference revision `ae3143357c1dcd554c7ce694e6f582c64d1b3b1d`), we established an independently reviewed exact-real Lean 4 architecture of composable finite-volume (FV) blocks covering Burgers and compressible ideal-gas Euler equations (1D/2D/3D, Rusanov/HLL/Roe fluxes, MUSCL/WENO reconstructions, Forward Euler / SSP-RK2 / SSP-RK3 time integration, periodic/fixed-mesh/median-dual geometries, and binary64 prefix bounds). However, as explicitly noted in `CFD_Lean`:

> *"`fv1d` runs the kernel with `Float`. The refinement theorems apply to the kernel instantiated with `ℝ`. The driver, compiler and floating-point error are outside that proof boundary."*

**CFD_Rattle exists to close that exact gap.** Using Rattle's verified stack (`rattle/` + `antt/` + `x86-model/`), CFD_Rattle aims to produce **a real, fast, multi-threaded, AVX2-vectorized x86-64 Linux CFD executable** where the formal guarantee extends continuously:

$$\text{PDE / Exact-Real FV Contracts (AnTT)} \;\longrightarrow\; \text{Bounded-Error Specification (}\texttt{May }\mathbb{R}\text{)} \;\longrightarrow\; \text{SIMD + Multi-threaded Rattle Code (}\texttt{f64}\text{)} \;\longrightarrow\; \text{x86-64 Machine Code (O3, }\texttt{IsCompiledFrom}\text{)}$$

---

## 2. Core Distinguishing Features

What makes CFD_Rattle fundamentally different from both traditional CFD solvers (SU2, OpenFOAM, Fluent, PyFR) and decoupled formalization efforts (Lean 4 + C++/Rust):

1. **End-to-End Physics-to-Binary Verification**: Following the 3-layer verification architecture proven feasible in Rattle's [`ray_tracer`](rattle/rattle/examples/ray_tracer/README.md) demo, mathematical contracts over `ℝ` (aligned with `CFD_Lean`), IEEE-754 rounding tolerance specs (`May ℝ`), high-performance `f64`/AVX2/multi-threaded code, and the compiled x86-64 O3 binary are unified under a single machine-checked theorem (`IsCompiledFrom`).
2. **Compile-Time Invariant Domains & NaN-Freedom**: Physical admissibility ($\rho > 0$, $p > 0$, $\gamma > 1$) is encoded in `ghost` type invariants (`ConsState`). Rattle's `f64` arithmetic and `f64::sqrt` require static proofs of NaN-freedom by default—eliminating silent NaN propagation and unphysical negative densities/pressures without runtime overhead.
3. **Zero-Cost Memory Safety on Unstructured & Structured Meshes**: A verified mesh validator produces a `ValidMesh` type whose `ghost` invariants guarantee valid cell/face connectivity (`∀ f, f.left < n_cells ∧ f.right < n_cells`) and positive cell volumes (`∀ i, V_i > 0`). Inner flux and update loops index arrays with **zero runtime bounds checks** and zero unverified `unsafe`.
4. **Discrete Conservation & Stability as Checked Contracts**: Exact (or $\varepsilon$-bounded IEEE-754) conservation of mass, momentum, and energy, CFL admissibility, and invariant-domain / entropy inequalities are verified as `requires`/`ensures` clauses on every build. Rattle's **linear types (default)** can enforce that every interior interface flux is applied exactly once to both adjacent cells ($-F$ and $+F$).
5. **High-Performance CPU Execution (Single-Node Multi-Thread + AVX2 SIMD)**:
   - Data-oriented **AoSoA** (Array-of-Structs-of-Arrays) layouts for `Simd<f64, 4>` (AVX2 + FMA on x86-64-v3).
   - Multi-threading via `std::thread`, disjoint slice partitioning (`chunks`), and `Mutex<T, Leveled>` (compile-time deadlock freedom and data-race freedom).
   - Optional verified inline assembly (`asm fn`) for hot flux/SpMV kernels if needed.
6. **Decoupling Performance Heuristics from Physical Correctness**: Mesh reordering (RCM, Morton/Hilbert curves), graph coloring for parallel edge loops, and domain partitioning can be freely optimized without breaking physical correctness proofs, as long as they preserve the residual/state specification.

---

## 3. Scope, Non-Goals, and Explicitly Acknowledged Limitations

### In Scope
- **Target platform**: x86-64 Linux (x86-64-v3 with AVX2 + FMA).
- **Parallelism**: Single-node shared-memory multi-threading + SIMD (`Simd<f64, 4>`, optional verified `asm fn`).
- **Equations & Numerics**: Compressible ideal-gas Euler equations (1D → 2D → 3D), adopting the composable FV block contracts from `CFD_Lean` (`State`, `Flux`, `Reconstruction`, `Geometry/Mesh`, `Boundary`, `Time`).
- **I/O**: Verified/clean native binary & ASCII I/O (JSON/custom case configs, CSV, VTK legacy/XML for ParaView visualization, numerical parity checks against `CFD_Lean` `fv1d`/`fv2d` fixtures).

### Explicit Non-Goals (Phase 1–3)
- **No MPI** in the verified core (calling OpenMPI/MPICH via `extern "C"` FFI introduces unverified axioms and drops Rattle's backend theorem `IsCompiledFrom`). A thin, opt-in MPI wrapper may be considered only as a separate unverified/axiomatic layer in a distant future phase.
- **No GPU backends** (CUDA/HIP/SYCL): Rattle targets x86-64 Linux exclusively.
- **No production / safety-critical deployment claims**: Rattle and AnTT are unmaintained research previews (not security-audited), the source-to-MIR frontend is trusted, and stack/heap overflows can still abort (`SIGTRAP`/`SIGILL`).

---

## 4. Reference Architecture

CFD_Rattle mirrors the composable block architecture of `CFD_Lean` while organizing every crate into Rattle's standard triad (`specs/`, `src/`, `proofs/`):

```text
CFD_Rattle/
├── PROPOSAL.md                 # This proposal
├── DEPENDENCIES.md             # Exact pinned commits of Rattle & CFD_Lean
├── MODULE.bazel / BUILD.bazel  # Bazel workspace referencing local Rattle
├── crates/
│   ├── cfd_core/               # Ideal-gas Euler state (ghost ρ>0, p>0), thermo, physical flux
│   ├── cfd_flux/               # Numerical fluxes: Rusanov, HLL (positivity-preserving), Roe 3D
│   ├── cfd_mesh/               # ValidMesh (1D periodic/nonuniform, 2D Cartesian & triangles, 3D median-dual)
│   ├── cfd_recon/              # Piecewise-constant, MUSCL (minmod/van Leer), WENO
│   ├── cfd_time/               # Forward Euler, SSP-RK2, SSP-RK3 (convex tableaus)
│   ├── cfd_parallel/           # Disjoint partition / graph-coloring multi-thread & AVX2 AoSoA drivers
│   ├── cfd_io/                 # Case loader, VTK/CSV writer, parity dump format
│   └── cfd_cli/                # End-to-end verified executable binary (o3 = True, whole_program = True)
└── cases/                      # Parity test cases aligned with CFD_Lean (fv1d / fv2d)
```

### Three-Layer Verification Strategy (per Milestone)

```mermaid
flowchart TD
    S1["Layer 1: Exact-Real Physics & FV Contracts (AnTT)\nPorted from CFD_Lean blocks over ℝ"]
    S2["Layer 2: Non-Deterministic Tolerance Spec (May ℝ)\nAllows IEEE-754 rounding error ≤ ε per operation/step"]
    S3["Layer 3: High-Performance Rattle Code\nf64 + Simd<f64, 4> (AVX2) + Multi-Threading (chunks/Leveled)"]
    S4["Layer 4: Verified x86-64 O3 Executable\nGuaranteed by Rattle backend theorem (IsCompiledFrom)"]

    S1 -->|"Consistency / Conservation / Invariant Domain"| S2
    S2 -->|"Refinement Contract (requires / ensures)"| S3
    S3 -->|"Verified O3 Backend Compilation"| S4
```

---

## 5. Phased Roadmap

Each milestone follows a **disciplined acceptance gate** inspired by `CFD_Lean`, while enabling fast iteration via Rattle's `--unproved` / incremental checking (`bazel run //pkg:target.dev`) before closing all AnTT proofs.

### Phase 0 — Environment, Toolchain & Smoke Test
- Install `rustup` and `bazelisk` with caches redirected to high-capacity storage (`/media/rausa/Elements` or `/media/rausa/4TB`, keeping `/` and `/home` clean).
- Bootstrap `rattle` + `antt` from pinned commit `3237c1496bb7566637d2bacf51c67d8c984d4e56`.
- Verify an external Bazel module (`tests/outside` pattern) compiling and proving a minimal floating-point + `Simd<f64, 4>` + multithreaded crate.

### Phase 1 — Vertical Slice: 1D Compressible Euler (Rusanov / HLL + Forward Euler & SSP-RK3)
- **Port from `CFD_Lean`**: `M1` (ideal-gas state & admissibility), `FV1D` / `FVP` (Rusanov & HLL positivity under CFL), `BLK-TIME` (SSP-RK3 convex tableau).
- **Rattle implementation**:
  - `ConsState` with `ghost` invariants ($\rho > 0$, $p > 0$).
  - `#[total]`, NaN-free scalar and `Simd<f64, 4>` (AVX2) flux & update kernels.
  - Multi-threaded domain sweep via disjoint slice partitioning.
- **Verification target**:
  - Zero bounds checks, zero panics, termination (`#[total]`), NaN-freedom.
  - Discrete conservation and invariant-domain preservation ($\rho > 0, p > 0$) under explicit CFL precondition with IEEE-754 rounding bound $\varepsilon$.
- **Numerical validation**: Parity against `CFD_Lean` `fv1d` cases (e.g., `euler-density-wave.json`, Sod shock tube).

### Phase 2 — 2D Compressible Euler (Cartesian & Fixed Unstructured Triangles)
- **Port from `CFD_Lean`**: `MD-MESH`, `E2` (`fixed-euler-triangles.json`), `F8` physical boundaries (wall/symmetry, prescribed exterior).
- **Rattle implementation**:
  - Verified `ValidMesh2D` checker (topology validity, positive cell areas, closed boundary loops).
  - AoSoA cell storage + edge/face coloring for lock-free multi-threaded residual assembly + AVX2 flux batches.
  - VTK output for ParaView visualization.
- **Verification target**:
  - Zero bounds-check face traversal, global boundary balance, data-race/deadlock freedom.
- **Numerical validation**: Parity against `CFD_Lean` `fv2d` (`fixed-euler-triangles.json`) + performance benchmark vs. C++/Rust baseline.

### Phase 3 — High-Order Reconstruction (MUSCL / WENO) & 3D Median-Dual Roe
- **Port from `CFD_Lean`**: `BLK-HO` (MUSCL minmod/van Leer, WENO with invariant-domain guards), `M2`–`M5` (3D Roe flux on conforming tetrahedral median-dual meshes).
- **Rattle implementation**:
  - Vectorized AVX2 reconstruction + limiter kernels.
  - 3D edge-based median-dual Roe solver with optional verified `asm fn` AVX2/FMA hot kernel.
- **Verification target**:
  - Composable block refinement matching `CFD_Lean` `BLK-HO` and `M2`–`M5` specifications.

---

## 6. Dependencies and Provenance

All upstream dependencies and reference mathematical specifications are pinned in [`DEPENDENCIES.md`](DEPENDENCIES.md):
- **Compiler & Proof Assistant**: `anthropics/rattle` @ `3237c1496bb7566637d2bacf51c67d8c984d4e56` (Apache-2.0)
- **Mathematical Reference Specifications**: `rois1995/CFD_Lean` (`main`) @ `ae3143357c1dcd554c7ce694e6f582c64d1b3b1d` (Apache-2.0, read-only reference)

---

## 7. Open Review Questions

Before freezing Phase 0/1 implementation, reviewers should weigh in on:
1. **Rounding specification strictness**: Should Phase 1 prove full `May ℝ` refinement against exact-real `CFD_Lean` equations (stronger, higher proof cost, like `ray_tracer`) or start with IEEE-754 safety + algebraic conservation/positivity bounds and tighten to `May ℝ` in Phase 1b?
2. **Initial flux choice**: Start Phase 1 with **Rusanov** (simplest positivity proof, already in `CFD_Lean` `FVP`), **HLL** (sharper contacts, in `BLK-HLLX`), or both?
3. **Parallelism model for unstructured 2D/3D meshes**: Graph-colored edge batches (lock-free, deterministic reduction order, easier floating-point reproducibility) vs. thread-local residual buffers with final deterministic reduction?
