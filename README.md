# CFD_Rattle

Formally verified, high-performance finite-volume Computational Fluid Dynamics (CFD) reference solver targeting x86-64 Linux (scalar `f64`, AVX2 SIMD, shared-memory multithreading), built with [Anthropic Rattle](https://github.com/anthropics/rattle) and mathematically aligned with [CFD_Lean](https://github.com/rois1995/CFD_Lean).

**Initial Objective:** *Verified Finite-Volume Scheme to Machine Code.*

## Documentation

- **[PROPOSAL.md](PROPOSAL.md)** — Revised project proposal, verification boundaries, floating-point & admissibility policy, and phased roadmap.
- **[DEPENDENCIES.md](DEPENDENCIES.md)** — Pinned commit SHAs for `anthropics/rattle` (`3237c149`) and read-only reference `rois1995/CFD_Lean` (`ae314335`).
- **[docs/TCB.md](docs/TCB.md)** — Trusted Computing Base, threat model, and verification composition.
- **[docs/CORRESPONDENCE.md](docs/CORRESPONDENCE.md)** — Lean (`CFD_Lean`) ↔ AnTT (`CFD_Rattle`) mathematical correspondence registry.
- **[docs/BLOCKS.md](docs/BLOCKS.md)** — Finite-volume block map and verification status matrix.
- **[docs/PROCESS.md](docs/PROCESS.md)** — Milestone gate workflow, independence rule, and owner-only decisions ([`scripts/review.sh`](scripts/review.sh), [`reviews/REVIEWER_PROMPT.md`](reviews/REVIEWER_PROMPT.md)).
- **[docs/STATUS.md](docs/STATUS.md)** — Current milestone verification status and host resource log.
- **[docs/REVIEW_LOG.md](docs/REVIEW_LOG.md)** — External review log, findings, and resolutions.

## Reproducible Local Environment Setup

All local toolchains and caches (`rustup`, `cargo`, `bazelisk`, Bazel `output_user_root`, `TMPDIR`, Lean/Elan/Mathlib caches) are isolated inside the git-ignored `.toolchain` directory (which may be a symlink to `/media/rausa/cfdrattle_tc/toolchain` inside the ext4 loop image mounted at `/media/rausa/cfdrattle_tc`; after a reboot, run `scripts/mount_toolchain.sh`). Before running any build or verification command, initialize the environment:

```bash
source scripts/env.sh       # Bazel / Rattle builds
source scripts/env_lean.sh  # Phase 0A Lean / Elan / Mathlib isolation
```

This sets `PATH` and cache variables and generates `.toolchain/local.bazelrc` (imported automatically by the tracked [`.bazelrc`](.bazelrc), which pins `build --jobs=2` and `test --jobs=2`).
