# CFD_Rattle

Formally verified, high-performance finite-volume Computational Fluid Dynamics (CFD) reference solver targeting x86-64 Linux (scalar `f64`, AVX2 SIMD, shared-memory multithreading), built with [Anthropic Rattle](https://github.com/anthropics/rattle) and mathematically aligned with [CFD_Lean](https://github.com/rois1995/CFD_Lean).

**Initial Objective:** *Verified Finite-Volume Scheme to Machine Code.*

## Documentation

- **[PROPOSAL.md](PROPOSAL.md)** — Revised project proposal, verification boundaries, floating-point & admissibility policy, and phased roadmap.
- **[DEPENDENCIES.md](DEPENDENCIES.md)** — Pinned commit SHAs for `anthropics/rattle` (`3237c149`) and read-only reference `rois1995/CFD_Lean` (`ae314335`).
- **[docs/TCB.md](docs/TCB.md)** — Trusted Computing Base, threat model, and verification composition.
- **[docs/CORRESPONDENCE.md](docs/CORRESPONDENCE.md)** — Lean (`CFD_Lean`) ↔ AnTT (`CFD_Rattle`) mathematical correspondence registry.
- **[docs/STATUS.md](docs/STATUS.md)** — Current milestone verification status and host resource log.
