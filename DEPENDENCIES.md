# Dependencies & Reference Versions

This file records the exact upstream revisions that `CFD_Rattle` depends on or references.

## 1. Compiler, Proof Assistant & Machine Model (Build Dependency)

- **Project:** Anthropic Rattle (`rattle/`, `antt/`, `x86-model/`)
- **Repository:** https://github.com/anthropics/rattle
- **License:** Apache-2.0 (see upstream `NOTICE` for third-party components)
- **Pinned Commit SHA:** `3237c1496bb7566637d2bacf51c67d8c984d4e56`
- **Commit Date:** `2026-12-17 10:59:25 -0800`
- **Commit Message:** `Initial release`
- **Upstream Lean / Mathlib Pin (in `rattle/antt/mathlib/NOTICE.md`):**
  - Lean: `v4.35.0`
  - Mathlib: `56a005855ea17e0b0958f73ec801ae140b0a1679`
- **Local Path (git-ignored):** `./rattle`
- **Clone command to reproduce:**
  ```bash
  git clone --depth 1 https://github.com/anthropics/rattle.git rattle
  git -C rattle rev-parse HEAD # must equal 3237c1496bb7566637d2bacf51c67d8c984d4e56
  ```

## 2. Mathematical & CFD Specification Reference (Read-Only)

- **Project:** `CFD_Lean` (exact-real Lean 4 contracts and proofs for finite-volume CFD)
- **Repository:** https://github.com/rois1995/CFD_Lean
- **License:** Apache-2.0
- **Reference Branch:** `main`
- **Pinned Reference Commit SHA:** `ae3143357c1dcd554c7ce694e6f582c64d1b3b1d`
- **Commit Date:** `2026-12-18 23:07:04 +0100`
- **Commit Message:** `Merge pull request #418 from rois1995/develop`
- **Pinned Lean / Mathlib Versions (in `CFD_Lean` `lean-toolchain` and `lake-manifest.json`):**
  - Lean: `v4.36.0`
  - Mathlib: `fc4f59e577feb1a4956671bc04ac18aaaf8cd842`
- **Usage:** Read-only mathematical reference for finite-volume block contracts (`State`, `Flux`, `Reconstruction`, `Geometry`, `Boundary`, `Time`), exact-real theorem statements, and numerical parity test cases (`fv1d`, `fv2d`). `CFD_Rattle` never modifies `CFD_Lean`.

## 3. Host Toolchain Requirements (for Rattle Bootstrap)

- **OS / Arch:** x86-64 Linux with AVX2 (x86-64-v3)
- **Memory:** ≥ 32 GiB RAM (for compiler bootstrap), ≥ 16 GiB RAM (for daily verification)
- **Disk:** ≥ 40–60 GiB free on the cache/build volume (redirect `RUSTUP_HOME`, `CARGO_HOME`, `BAZELISK_HOME`, Bazel `--output_user_root`, `ANTT_CACHE_DIR` if `/` or `/home` has limited space)
- **Tools:** `gcc`, `rustup` (Rust toolchain pinned by `rattle/antt/rust-toolchain.toml` + `x86_64-unknown-linux-musl` target), `bazelisk` (as `bazel`), GNU `bash` ≥ 4.4, GNU `coreutils` ≥ 8.31.
