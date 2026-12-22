# Review Log

This file records external scientific and engineering reviews of `CFD_Rattle`, their findings, resolutions, and associated commits.

---

## Review 0 — 2026-12-22 (Closed)

- **Date:** 2026-12-22
- **Reviewer:** External scientific and engineering reviewer (full original review record not preserved in this repository; only the review resolution mandate was provided to the implementation agent)
- **Scope:** Initial `PROPOSAL.md` (v0.1.0-draft, commit `c47a65f`)
- **Findings:**
  - Overbroad "Physics-to-Binary" claim prior to proving PDE convergence or entropy admissibility.
  - Missing Lean ↔ AnTT correspondence protocol and status taxonomy.
  - Overstated automatic floating-point NaN-freedom and missing quantitative admissibility / cancellation analysis for compressible Euler.
  - Conflation of exact-real conservation, interface flux accounting, and floating-point conservation defect.
  - Incomplete Trusted Computing Base documentation and missing whole-program verdict requirement.
  - Broad Phase 1 needing decomposition into incremental milestones (Phase 0 → 0.5 Burgers → 1A–1E → 2A–2B → 3).
- **Resolution:** Revised `PROPOSAL.md` (v0.2.0), added `docs/TCB.md`, `docs/CORRESPONDENCE.md`, `docs/STATUS.md`, and scaffolded Phase 0 Bazel workspace. Project approved for research and prototype development by the project owner following the independent review recommendation.
- **Commit SHA:** `a71aa68`

---

## Review 1, 2026-12-22, open

- **Date:** 2026-12-22
- **Reviewer:** External reviewer
- **Scope:** `PROPOSAL.md` (v0.3.0, commit `bf2bf23`), `DEPENDENCIES.md`, `docs/TCB.md`, `docs/CORRESPONDENCE.md`, `docs/STATUS.md`, `.bazelrc`
- **Findings:**
  1. Missing `docs/REVIEW_LOG.md` and unattributed approval status in `PROPOSAL.md`.
  2. Unrecorded Mathlib version mismatch between upstream Rattle translation (`Lean 4.35.0` + Mathlib `56a00585`) and pinned `CFD_Lean` (`Lean 4.36.0` + Mathlib `fc4f59e5`), and missing explicit two-route test in Phase 0A.2.
  3. Missing explicit axiom policy and TCB cost statement for `Prim.Axiom.lem`, `Prim.Axiom.ac`, and `coded.Choice.eps`.
  4. Missing measurable pass/fail exit criteria for Phase 0 and pre-measurement decision thresholds for Phase 0A.5, plus missing disk budget table in `docs/STATUS.md`.
  5. Incorrect file path `CFDLean/Core/State.lean` in `docs/CORRESPONDENCE.md` (actual pinned paths: `CFDLean/Physics/Euler/State.lean`, `CFDLean/Physics/Euler/PhysicalFlux.lean`) and non-taxonomy status labels in `docs/STATUS.md`.
  6. Non-reproducible `.bazelrc` referencing git-ignored `rattle/rattle/user.bazelrc` with an absolute path.
- **Decisions recorded:**
  - **Axiom Policy (User decision, 2026-12-22):** A milestone verdict may list only `Prim.Axiom.lem`, `Prim.Axiom.ac`, and `coded.Choice.eps`; any other axiom fails the Section 6.3 acceptance gate. Each milestone record must name every listed axiom and which theorem brings it in. No published result gives a model of AnTT with `lem` and `ac` (`rattle/antt/mathlib/TRUST.md`); verdicts show entailment, not axiom consistency. Translated proofs with `sqrt`, limits, or infinite sums carry `coded.Choice.eps`.
- **Resolution:** In progress (addressed sequentially in individual commits; status remains `open` until external reviewer signs off).
- **Commit SHA:** *Pending (series of commits starting with this commit)*
